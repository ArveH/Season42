import Foundation
import SwiftData

/// The user's own collection of Tracked Series and Tracked Movies, and the single
/// owner of every rule about them. SwiftData lives entirely behind this facade —
/// views read the listings it publishes and call methods, and never touch a `ModelContext`.
@MainActor
@Observable
final class Library {
    private let container: ModelContainer
    /// Where the Library reads and writes. Replaced by a fresh one whenever iCloud brings in
    /// a change, so every view is handed new objects and draws again (ADR-0024); a sheet
    /// opened before that holds objects from the one before, which is why every method looks
    /// up what it is handed (`current(_:)`).
    @ObservationIgnored
    private var context: ModelContext
    /// Where every timestamp the Library stamps comes from; tests hand it a clock they move.
    private let now: @MainActor () -> Date
    /// The calendar the Waiting order works a Release Slot's next occurrence out in.
    /// Injected beside `now` because that order turns on a weekday and a local midnight,
    /// and a test asserting the rollover cannot hang off the machine's own time zone.
    private let calendar: Calendar

    /// Every series the user tracks, most recently added first.
    private(set) var trackedSeries: [TrackedSeries] = []

    /// Every movie the user tracks, most recently added first.
    private(set) var trackedMovies: [TrackedMovie] = []

    /// Every Streaming Service the user has registered, alphabetically — a list read by
    /// name rather than scanned like a feed, so unlike the two above it is not by date.
    private(set) var streamingServices: [StreamingService] = []

    /// Where the store this Library replaced was moved to, when the one on disk couldn't be
    /// opened and had to be kept aside (ADR-0023); nil when the store opened as it was. The
    /// app says so to the user — a Library that comes up empty must not look like one that
    /// was always empty.
    let keptAsideStore: URL?

    /// The registration that re-reads the store when CloudKit has written to it.
    @ObservationIgnored
    nonisolated(unsafe) private var remoteChanges: (any NSObjectProtocol)?

    /// What the Library tab lists: everything the user tracks, series and movies
    /// interleaved, most recently added first.
    var entries: [LibraryEntry] {
        (trackedSeries.map(LibraryEntry.series) + trackedMovies.map(LibraryEntry.movie))
            .sorted { $0.addedAt > $1.addedAt }
    }

    /// The same listing, narrowed to the entries the user's Library Filter keeps.
    func entries(matching filter: LibraryFilter) -> [LibraryEntry] {
        entries.filter(filter.matches)
    }

    init(
        container: ModelContainer,
        now: @escaping @MainActor () -> Date = Date.init,
        calendar: Calendar = .current,
        keptAsideStore: URL? = nil
    ) {
        self.container = container
        self.context = container.mainContext
        self.keptAsideStore = keptAsideStore
        self.now = now
        self.calendar = calendar
        reload()
        observeRemoteChanges()
    }

    deinit {
        if let remoteChanges {
            NotificationCenter.default.removeObserver(remoteChanges)
        }
    }

    /// Re-reads the store whenever something other than this Library has written to it —
    /// CloudKit, bringing in a change made on another device (ADR-0022). The listings are
    /// otherwise re-taken only on this Library's own writes, and an imported change would
    /// show only after a relaunch.
    ///
    /// The re-read is from a fresh context: a merged change never went through the objects
    /// the rows already hold, so nothing would tell them, and a new object is a change every
    /// view notices (ADR-0024).
    ///
    /// Any store's notification will do: re-reading this one when another changed costs a
    /// fetch and a redraw, and nothing more.
    private func observeRemoteChanges() {
        remoteChanges = NotificationCenter.default.addObserver(
            forName: .NSPersistentStoreRemoteChange,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            // CloudKit posts from a queue of its own; a post on the main thread is re-read
            // there and then, so whoever posted it sees the result straight away.
            if Thread.isMainThread {
                MainActor.assumeIsolated { self?.syncLanded() }
            } else {
                Task { @MainActor in self?.syncLanded() }
            }
        }
    }

    // MARK: - Tracking a series by hand

    /// Adds a hand-entered Tracked Series from what the user typed.
    ///
    /// - Returns: the series as stored, saying so if the Streaming Service picked for it had
    ///   been deleted on another device and it was saved without one.
    /// - Throws: `LibraryError` if any field is unusable; nothing is stored in that case.
    @discardableResult
    func addTrackedSeries(_ draft: TrackedSeriesDraft) throws -> SavedEntry<TrackedSeries> {
        let title = try validatedTitle(draft.title, blankTitleIs: .seriesTitleIsBlank)
        try checkSeasons(draft.seasons, hold: draft.position)
        let service = picked(draft.streamingService, for: title)

        let series = TrackedSeries(
            title: title,
            summary: draft.summary.trimmed,
            poster: draft.poster,
            seasons: draft.seasons,
            status: draft.status,
            position: draft.position,
            streamingService: service.stillThere,
            nextEpisodeDate: draft.nextEpisodeDate,
            releaseSlot: draft.releaseSlot,
            addedAt: now()
        )
        stampIfItBecameWatching(series, from: nil)
        context.insert(series)
        try context.save()
        reload()
        return SavedEntry(entry: series, serviceDeletedElsewhere: service.deletedElsewhere)
    }

    /// The title as it should be stored — nothing an entry of either kind may be without.
    ///
    /// - Parameter blankTitleIs: what a title of nothing but whitespace means for the kind
    ///   of entry being stored, since the user is told about a series and a movie apart.
    private func validatedTitle(_ title: String, blankTitleIs error: LibraryError) throws -> String {
        let title = title.trimmed
        guard !title.isEmpty else { throw error }
        return title
    }

    /// Checks that these seasons are ones a Tracked Series can have, and that they hold
    /// the Position the user is at — whether the series is being added or edited.
    ///
    /// - Throws: `LibraryError` describing the first thing wrong.
    private func checkSeasons(_ seasons: Seasons, hold position: Position?) throws {
        guard !seasons.isEmpty else { throw LibraryError.seriesHasNoSeasons }
        if let season = seasons.firstSeasonWithoutEpisodes {
            throw LibraryError.seasonHasNoEpisodes(season: season)
        }
        if let position, !seasons.contains(position) {
            throw LibraryError.positionOutOfRange(position)
        }
    }

    // MARK: - Tracking a movie

    /// Adds a Tracked Movie, unwatched — which is to say, a watchlist entry.
    ///
    /// - Parameter poster: the Poster bytes copied off a search, or nil for a movie entered by
    ///   hand — which is every movie until a copy brings one.
    /// - Returns: the movie as stored, saying so if the Streaming Service picked for it had
    ///   been deleted on another device and it was saved without one.
    /// - Throws: `LibraryError.movieTitleIsBlank` if there is no title; nothing is stored then.
    @discardableResult
    func addTrackedMovie(
        title: String,
        summary: String = "",
        poster: Data? = nil,
        streamingService: StreamingService? = nil
    ) throws -> SavedEntry<TrackedMovie> {
        let title = try validatedTitle(title, blankTitleIs: .movieTitleIsBlank)
        let service = picked(streamingService, for: title)

        let movie = TrackedMovie(
            title: title,
            summary: summary.trimmed,
            poster: poster,
            streamingService: service.stillThere,
            addedAt: now()
        )
        context.insert(movie)
        try context.save()
        reload()
        return SavedEntry(entry: movie, serviceDeletedElsewhere: service.deletedElsewhere)
    }

    /// Marks a movie watched, stamping when, or puts it back on the watchlist. As with a
    /// series un-watch, un-marking leaves the stamp alone: it records when the user last
    /// saw the movie, not whether they have — that is what `isWatched` is for.
    func setWatched(_ watched: Bool, on movie: TrackedMovie) {
        guard let movie = current(movie) else { return }
        movie.isWatched = watched
        if watched {
            movie.watchedAt = now()
        }
        save()
    }

    // MARK: - Registering the services the user watches on

    /// Registers a Streaming Service the user can then name on their entries.
    ///
    /// - Parameter logo: the Logo to adopt onto it, or nil to register it with none.
    /// - Throws: `LibraryError` if the name is blank or already registered; nothing is
    ///   stored in that case.
    @discardableResult
    func addStreamingService(name: String, logo: Data? = nil) throws -> StreamingService {
        let name = try validatedServiceName(name, keeping: nil)

        let service = StreamingService(name: name, logo: logo)
        context.insert(service)
        try context.save()
        reload()
        return service
    }

    /// Renames a Streaming Service. Because entries name the service itself rather than a
    /// copy of its name, every entry on it reads the new name at once.
    ///
    /// - Throws: `LibraryError` if the name is blank or belongs to another service; the
    ///   service is untouched then. Restyling a service's own name — "netflix" to
    ///   "Netflix" — is not a clash with itself.
    func renameStreamingService(_ service: StreamingService, to name: String) throws {
        guard let service = current(service) else { return }
        service.name = try validatedServiceName(name, keeping: service)
        save()
    }

    /// Adopts a Logo onto a Streaming Service, or clears the one it has when handed nil.
    /// The name is untouched either way: the two are the user's to set apart, and nothing
    /// ever revisits an adopted Logo of its own accord (ADR-0007).
    func setLogo(_ logo: Data?, on service: StreamingService) {
        guard let service = current(service) else { return }
        service.logo = logo
        save()
    }

    /// Removes a Streaming Service. Entries that named it are left naming none rather
    /// than deleted: cancelling a subscription says nothing about what the user tracks
    /// (ADR-0006). The UI is what tells them how many first — `entryCount(of:)` counts them.
    func deleteStreamingService(_ service: StreamingService) {
        guard let onScreen = current(service) else { return }
        _ = onScreen.logo
        startFreshContext()
        guard let service = current(onScreen) else { return }
        context.delete(service)
        save()
    }

    /// Merges one Streaming Service into another, which is how the user fixes the duplicates
    /// an iCloud sync can bring in: nothing merges them on its own (ADR-0025).
    ///
    /// In one save, every Tracked Series and Tracked Movie naming `service` names `target`
    /// instead, `target` takes the Logo `service` has stored if it has none of its own, and
    /// `service` is deleted. `target` keeps its own name. Here rather than in the UI because
    /// it spans services and entries in one transaction, as deleting does (ADR-0006).
    ///
    /// Merging a service into itself does nothing, as does merging when either was deleted
    /// on another device while the sheet was open (ADR-0024).
    func mergeStreamingService(_ service: StreamingService, into target: StreamingService) {
        let id = service.persistentModelID
        guard id != target.persistentModelID,
              let onScreen = current(service), current(target) != nil
        else { return }
        _ = onScreen.logo
        startFreshContext()
        // Re-taken from the fresh context, like the two services: the listings still hold
        // objects from the one before.
        guard let service = current(onScreen), let target = current(target),
              let allSeries = try? context.fetch(FetchDescriptor<TrackedSeries>()),
              let allMovies = try? context.fetch(FetchDescriptor<TrackedMovie>())
        else { return }
        for series in allSeries where series.streamingService?.persistentModelID == id {
            series.streamingService = target
        }
        for movie in allMovies where movie.streamingService?.persistentModelID == id {
            movie.streamingService = target
        }
        if target.logo == nil {
            target.logo = service.logo
        }
        context.delete(service)
        save()
    }

    /// The Streaming Service with this persistent ID as `streamingServices` lists it, or nil
    /// once it is gone: for a view holding an ID, or a service from before a sync, that
    /// needs the one in the listing now (ADR-0024).
    func listedStreamingService(withID id: PersistentIdentifier) -> StreamingService? {
        streamingServices.first { $0.persistentModelID == id }
    }

    /// How many Library Entries name this Streaming Service: what the Streaming Services
    /// tab shows beside it, and what the delete confirmation counts before it un-sets them.
    ///
    /// Counted off the Library's own listings rather than read back through the service's
    /// `series` and `movies`. Both hold the same number, but naming a service is written on
    /// the entry, and a view reading it from the service's side is never told that anything
    /// changed — so the tab went on drawing `0 entries` until the app was relaunched. These
    /// listings are re-taken on every write, so a count read through the Library is a count
    /// the reader is told about (ADR-0018).
    ///
    /// An entry names the service when their persistent IDs match, not when they are the
    /// same object: a view can hold a service from before an iCloud sync (ADR-0024).
    func entryCount(of service: StreamingService) -> Int {
        let id = service.persistentModelID
        return trackedSeries.filter { $0.streamingService?.persistentModelID == id }.count
            + trackedMovies.filter { $0.streamingService?.persistentModelID == id }.count
    }

    /// The name as it should be stored.
    ///
    /// - Parameter keeping: the service being renamed, which is not a clash with itself,
    ///   or nil when a new one is being registered.
    /// - Throws: `LibraryError` describing what is wrong with the name.
    private func validatedServiceName(
        _ name: String,
        keeping service: StreamingService?
    ) throws -> String {
        let name = name.trimmed
        guard !name.isEmpty else { throw LibraryError.streamingServiceNameIsBlank }
        let clash = streamingServices.contains {
            $0.persistentModelID != service?.persistentModelID
                && $0.name.caseInsensitiveCompare(name) == .orderedSame
        }
        guard !clash else { throw LibraryError.streamingServiceAlreadyExists(name: name) }
        return name
    }

    // MARK: - Editing and deleting what is already tracked

    /// Rewrites a Tracked Series with what the user edited it to. An edit answers to every
    /// rule a new series does — including a season the original entry didn't have, which
    /// is the only way a returning series grows one — and a refused edit changes nothing.
    /// What the app stamps rather than the user types, `addedAt` and `lastWatchedAt`, is
    /// left alone: renaming a series is not activity on it, and nor is correcting its
    /// Position here. The one edit that stamps is the Status becoming Watching.
    ///
    /// The draft is the series whole: what it does not carry is cleared, not kept — and that
    /// holds when the series was changed on another device while the sheet was open, too:
    /// the last writer wins (ADR-0024).
    ///
    /// - Returns: the series as stored, saying so if the Streaming Service picked for it had
    ///   been deleted on another device and it was saved without one; nil when the series
    ///   itself was deleted there, in which case nothing is written.
    /// - Throws: `LibraryError` if any field is unusable; the series is untouched then.
    @discardableResult
    func updateTrackedSeries(
        _ series: TrackedSeries,
        to draft: TrackedSeriesDraft
    ) throws -> SavedEntry<TrackedSeries>? {
        // Looked up before anything is checked: a series that has gone is not a mistake the
        // user can fix, and the form closes over it rather than refusing (ADR-0024).
        guard let series = current(series) else { return nil }
        let title = try validatedTitle(draft.title, blankTitleIs: .seriesTitleIsBlank)
        try checkSeasons(draft.seasons, hold: draft.position)
        let service = picked(draft.streamingService, for: title)

        series.title = title
        series.summary = draft.summary.trimmed
        series.poster = draft.poster
        series.seasons = draft.seasons
        let previousStatus = series.status
        series.status = draft.status
        stampIfItBecameWatching(series, from: previousStatus)
        series.position = draft.position
        series.streamingService = service.stillThere
        series.nextEpisodeDate = draft.nextEpisodeDate
        series.releaseSlot = draft.releaseSlot
        save()
        return SavedEntry(entry: series, serviceDeletedElsewhere: service.deletedElsewhere)
    }

    /// Rewrites a Tracked Movie with what the user edited it to. As with a series, every
    /// field is spelled out: what is left out is cleared, not kept.
    ///
    /// - Parameter isWatched: the watched state to leave the movie in. Only a change of it
    ///   stamps the date, exactly as `setWatched(_:on:)` does, so an edit that renames the
    ///   movie never counts as watching it again.
    /// - Returns: the movie as stored, saying so if the Streaming Service picked for it had
    ///   been deleted on another device and it was saved without one; nil when the movie
    ///   itself was deleted there, in which case nothing is written.
    /// - Throws: `LibraryError.movieTitleIsBlank` if there is no title; nothing changes then.
    @discardableResult
    func updateTrackedMovie(
        _ movie: TrackedMovie,
        title: String,
        summary: String,
        poster: Data?,
        streamingService: StreamingService?,
        isWatched: Bool
    ) throws -> SavedEntry<TrackedMovie>? {
        // Looked up first, for the same reason as a series is.
        guard let movie = current(movie) else { return nil }
        let title = try validatedTitle(title, blankTitleIs: .movieTitleIsBlank)
        let service = picked(streamingService, for: title)

        movie.title = title
        movie.summary = summary.trimmed
        movie.poster = poster
        movie.streamingService = service.stillThere
        if isWatched != movie.isWatched {
            setWatched(isWatched, on: movie)
        }
        save()
        return SavedEntry(entry: movie, serviceDeletedElsewhere: service.deletedElsewhere)
    }

    /// Removes a Library Entry for good. There is no undo and nothing is kept: the user
    /// asked for it to be gone.
    func delete(_ entry: LibraryEntry) {
        switch entry {
        case .series(let series):
            guard let onScreen = current(series) else { return }
            _ = onScreen.poster
            startFreshContext()
            guard let series = current(onScreen) else { return }
            context.delete(series)
        case .movie(let movie):
            guard let onScreen = current(movie) else { return }
            _ = onScreen.poster
            startFreshContext()
            guard let movie = current(onScreen) else { return }
            context.delete(movie)
        }
        save()
    }

    // MARK: - Watching

    /// The Tracked Series whose Status is Watching, most recently added first as
    /// `trackedSeries` is and sorted no further: how the Watching tab lists them is
    /// `WatchingListing`'s to decide, not the Library's.
    var watching: [TrackedSeries] {
        trackedSeries.filter { $0.status == .watching }
    }

    /// Advances the Position by one episode and stamps Last Activity, rolling over into the
    /// next season at a season boundary. Does nothing once the Position is at the last
    /// episode the series knows about — that is the app's cue to ask Finished or Waiting.
    func markNextEpisodeWatched(_ series: TrackedSeries) {
        guard let series = current(series), let next = series.nextEpisode else { return }
        series.position = next
        series.lastWatchedAt = now()
        save()
    }

    /// Steps the Position back one episode, across a season boundary where needed, and
    /// back to nothing-watched at the very first episode, and stamps Last Activity as an
    /// advance does: the stamp says when the user last did something with the series, and
    /// this is doing something with it. The stamp used to be left alone so a mistap would
    /// not move the series down the Watching list; the held-still Watching Order made that
    /// impossible, and the old rule was leaving a series stamped with a watch the user had
    /// taken back (ADR-0014).
    func unwatchLastEpisode(_ series: TrackedSeries) {
        guard let series = current(series), series.position != nil else { return }
        series.position = series.previousEpisode
        series.lastWatchedAt = now()
        save()
    }

    /// Stamps Last Activity on a series whose Status has just become Watching, so that one
    /// the user has only now started tops the Watching listing at its next re-take with no
    /// episode watched (ADR-0014). Only the change counts: a series that was Watching
    /// already keeps the stamp it had, and no other Status stamps.
    ///
    /// - Parameter previous: the Status it had before, or nil for a series being added.
    private func stampIfItBecameWatching(_ series: TrackedSeries, from previous: WatchStatus?) {
        guard series.status == .watching, previous != .watching else { return }
        series.lastWatchedAt = now()
    }

    /// Sets the status the user picked — including the answer to Finished-or-Waiting. That
    /// takes a series out of `watching`, and not off the Watching tab: the row lapses where
    /// it stands until the listing is re-taken, which is `WatchingListing`'s to decide.
    func setStatus(_ status: WatchStatus, on series: TrackedSeries) {
        guard let series = current(series) else { return }
        let previousStatus = series.status
        series.status = status
        stampIfItBecameWatching(series, from: previousStatus)
        save()
    }

    // MARK: - Waiting

    /// What the Watching tab lists below `watching`: series with status Waiting, soonest
    /// back first. Ones that say nothing about when they are back come last rather than
    /// disappearing, and series that fall on the same day come most recently added first.
    ///
    /// A Release Slot ranks by the day it next lands on, among the dated ones, so a series
    /// airing tomorrow is not buried under one dated in March — even though its row says
    /// the recurrence and never that day (ADR-0016). Which means this listing is not a
    /// pure function of what is stored: two runs minutes apart can order differently, and
    /// the order turns over at local midnight, while nobody is looking.
    var waiting: [TrackedSeries] {
        let today = now()
        return trackedSeries
            .filter { $0.status == .waiting }
            .sorted { series, other in
                let day = series.dayNextBack(on: today, in: calendar)
                let otherDay = other.dayNextBack(on: today, in: calendar)
                return switch (day, otherDay) {
                case let (day?, otherDay?) where day != otherDay:
                    day < otherDay
                case (.some, nil):
                    true
                case (nil, .some):
                    false
                default:
                    series.addedAt > other.addedAt
                }
            }
    }

    // MARK: - Loading

    /// Persists an edit to something already in the store. Unlike a rejected new entry,
    /// there is nothing here for the user to fix and no useful degraded mode, so a failing
    /// save leaves the in-memory Library as the user sees it and is not surfaced.
    private func save() {
        try? context.save()
        reload()
    }

    /// The object in the current context for one a view handed in — which, for a sheet or
    /// dialog opened before an iCloud sync, is from an earlier context (ADR-0024). Nil when
    /// it is no longer in the store: deleted on another device, so whatever the user asked of
    /// it does nothing rather than writing it back.
    ///
    /// A fetch rather than `model(for:)`, which hands back an object for an ID the store no
    /// longer has.
    private func current<Model: PersistentModel>(_ model: Model) -> Model? {
        let id = model.persistentModelID
        var byID = FetchDescriptor<Model>(predicate: #Predicate { $0.persistentModelID == id })
        byID.fetchLimit = 1
        return (try? context.fetch(byID))?.first
    }

    /// The Streaming Service a sheet picked, as it is in the current context — or, when it
    /// was deleted on another device while the sheet was open, none, and what to tell the
    /// user about the entry titled `title` being saved without it (ADR-0024).
    private func picked(
        _ service: StreamingService?,
        for title: String
    ) -> (stillThere: StreamingService?, deletedElsewhere: ServiceDeletedElsewhere?) {
        guard let service else { return (nil, nil) }
        if let stillThere = current(service) { return (stillThere, nil) }
        return (nil, ServiceDeletedElsewhere(serviceName: service.name, entryTitle: title))
    }

    /// Swaps in a fresh context and re-reads from it, when iCloud has brought in a change.
    private func syncLanded() {
        startFreshContext()
        reload()
    }

    /// Leaves the objects the views hold behind in the context they came from.
    ///
    /// Every delete starts with this, so that the object it deletes is one no view was ever
    /// handed. A row can be drawn again while it animates away, and SwiftData ends the app
    /// when a deleted object is read for something it has let go of (ADR-0024). The caller
    /// reads the row's Poster or Logo first: its bytes are fetched only when asked for, and
    /// after the delete there is nothing left to fetch.
    private func startFreshContext() {
        context = ModelContext(container)
    }

    private func reload() {
        let newestSeriesFirst = FetchDescriptor<TrackedSeries>(
            sortBy: [SortDescriptor(\.addedAt, order: .reverse)]
        )
        let newestMoviesFirst = FetchDescriptor<TrackedMovie>(
            sortBy: [SortDescriptor(\.addedAt, order: .reverse)]
        )
        trackedSeries = (try? context.fetch(newestSeriesFirst)) ?? []
        trackedMovies = (try? context.fetch(newestMoviesFirst)) ?? []
        // Sorted here rather than by the fetch: a name is ordered the way the reader's
        // language orders it, which is what `localizedStandardCompare` knows and a
        // `SortDescriptor` on the store does not.
        streamingServices = ((try? context.fetch(FetchDescriptor<StreamingService>())) ?? [])
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

// MARK: - Containers

extension Library {
    /// The schema of everything the user owns — which, since ADR-0005, is everything
    /// the app stores — at its current version in `LibraryMigrationPlan`.
    static let schema = Schema(versionedSchema: LibrarySchemaV2.self)

    /// The iCloud container the Library syncs through, in the user's private database
    /// (ADR-0022). Named after the app rather than the iPhone, because the Watch App syncs
    /// through the same one. Never renamed: a new container is a Library left behind.
    static let iCloudContainer = "iCloud.com.season42.app"

    /// How the store at `url` is opened. Nil is the app's own store, at SwiftData's default
    /// location, and the only one that syncs. A store at an explicit location is a test's,
    /// and must never push its throwaway data into the user's iCloud.
    ///
    /// Where no iCloud account is available to the app, the app's own store still opens and
    /// works on the device alone; it starts syncing once there is one.
    static func storeConfiguration(at url: URL?) -> ModelConfiguration {
        guard let url else {
            return ModelConfiguration(schema: schema, cloudKitDatabase: .private(iCloudContainer))
        }
        return ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
    }

    /// The on-device store, opened there and then when protected data can already be read —
    /// every launch but a background one before the first unlock since boot — so the app
    /// has its Library before its first frame. Nil when protected data can't be read yet:
    /// the store is unreadable then, not broken, and is left as it is for `onDisk` to open
    /// once it can be (ADR-0023).
    ///
    /// `url` is where the store is; nil is the app's own, at SwiftData's default location.
    static func onDiskIfReadable(
        at url: URL? = nil,
        protectedData: some ProtectedData,
        now: @escaping @MainActor () -> Date = Date.init
    ) throws -> Library? {
        guard protectedData.isAvailable else { return nil }
        return try opened(at: url, now: now)
    }

    /// The on-device store, opened once protected data can be read — at once, when it
    /// already can. A store that won't open is kept aside and the Library says where.
    static func onDisk(
        at url: URL? = nil,
        protectedData: some ProtectedData,
        now: @escaping @MainActor () -> Date = Date.init
    ) async throws -> Library {
        await protectedData.waitUntilAvailable()
        return try opened(at: url, now: now)
    }

    private static func opened(
        at url: URL?,
        now: @escaping @MainActor () -> Date
    ) throws -> Library {
        let opened = try open(configuration: storeConfiguration(at: url), now: now())
        return Library(
            container: opened.container,
            now: now,
            keptAsideStore: opened.keptAsideStore
        )
    }

    /// A throwaway store for tests and previews. It has no file to keep aside, so a
    /// failure to open it is a real one and is thrown.
    static func inMemoryContainer() throws -> ModelContainer {
        try migratedContainer(
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }

    static func inMemory(
        now: @escaping @MainActor () -> Date = Date.init,
        calendar: Calendar = .current
    ) throws -> Library {
        Library(container: try inMemoryContainer(), now: now, calendar: calendar)
    }

    /// A container on the store at an explicit location, for tests that reopen the same
    /// file the way a relaunch does. It never keeps a store aside — only a Library from
    /// `onDisk` can tell the user it did — so a store it can't open is thrown on and left
    /// where it is.
    static func container(at url: URL) throws -> ModelContainer {
        try migratedContainer(storeConfiguration(at: url))
    }

    /// Opens the store on disk, and where the schema in the app can't open it, moves it
    /// aside — kept, never deleted (ADR-0023) — and writes a fresh one in its place, so the
    /// app still opens. Every Library the app opens comes through here.
    private static func open(
        configuration: ModelConfiguration,
        now: Date
    ) throws -> (container: ModelContainer, keptAsideStore: URL?) {
        do {
            return (try migratedContainer(configuration), nil)
        } catch {
            do {
                let keptAside = try keepStoreAside(at: configuration.url, on: now)
                return (try migratedContainer(configuration), keptAside)
            } catch let secondError {
                // Both errors, because the first one says why the store had to go and is
                // the only one worth reading — the second says only that a fresh store
                // couldn't take its place.
                throw LibraryStoreError(opening: error, andAfterKeepingAside: secondError)
            }
        }
    }

    /// A container on the store, brought up to the current schema through
    /// `LibraryMigrationPlan` — the one way the Library's store is ever opened.
    private static func migratedContainer(
        _ configuration: ModelConfiguration
    ) throws -> ModelContainer {
        try ModelContainer(
            for: schema,
            migrationPlan: LibraryMigrationPlan.self,
            configurations: configuration
        )
    }

    /// Moves everything the store is kept in — the SQLite file, the write-ahead log,
    /// shared-memory and journal files SQLite keeps beside it, and the support directory
    /// SwiftData puts large values in — into a dated directory beside it, under the names
    /// they had, so they still belong together for a recovery by hand. Leaving any of them
    /// behind is leaving the store half there, which is what the fresh open would then fail
    /// on. Returns where the store file itself now is.
    private static func keepStoreAside(at url: URL, on now: Date) throws -> URL {
        let fileManager = FileManager.default
        let directory = url.deletingLastPathComponent()
        let store = url.lastPathComponent
        // `default.store` is kept company by `default.store-wal` and `.default_SUPPORT`,
        // so both the file's own name and its name without the extension are prefixes to
        // look for — and a leading dot is not part of either.
        let base = url.deletingPathExtension().lastPathComponent
        let beside = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        ).filter { file in
            let name = file.lastPathComponent
            return name == store
                || name.hasPrefix(store + "-")
                || name.drop(while: { $0 == "." }).hasPrefix(base + "_")
        }

        let keptAside = try uniqueKeptAsideDirectory(for: store, in: directory, keptOn: now)
        try fileManager.createDirectory(at: keptAside, withIntermediateDirectories: false)
        for file in beside {
            try fileManager.moveItem(
                at: file,
                to: keptAside.appending(path: file.lastPathComponent)
            )
        }
        return keptAside.appending(path: store)
    }

    /// `default.store kept aside 2026-10-23T120000Z`, with a number after it where a store
    /// was already kept aside under that name — an earlier one is never overwritten.
    private static func uniqueKeptAsideDirectory(
        for store: String,
        in directory: URL,
        keptOn now: Date
    ) throws -> URL {
        let stamp = now.formatted(
            .iso8601.year().month().day().dateSeparator(.dash)
                .time(includingFractionalSeconds: false).timeSeparator(.omitted)
        )
        let name = "\(store) kept aside \(stamp)Z"
        var candidate = directory.appending(path: name)
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path(percentEncoded: false)) {
            candidate = directory.appending(path: "\(name) \(number)")
            number += 1
        }
        return candidate
    }
}

/// What a Library can fail to open with once its store wouldn't open: the failure that
/// condemned the store, and the one that stopped it being kept aside or a fresh one
/// taking its place.
struct LibraryStoreError: Error, CustomStringConvertible {
    let opening: any Error
    let andAfterKeepingAside: any Error

    var description: String {
        "opening the store failed (\(opening)), and so did keeping it aside and writing "
            + "a fresh one in its place (\(andAfterKeepingAside))"
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
