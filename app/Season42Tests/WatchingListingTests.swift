import Foundation
import Testing
@testable import Season42

/// The Watching listing's rules, tested at the seam that owns them: which of the two
/// Watching Orders is in force, how each one orders the Tracked Series the Library hands
/// over, where the choice is kept between launches, and how the tab's own Library Filter
/// narrows both listings without moving anything. The view itself stays thin and untested.
@MainActor
struct WatchingListingTests {
    // MARK: - Which order is in force

    @Test func lastWatchedIsTheOrderUntilTheUserPicksAnother() throws {
        let orderStore = TestOrderStore()
        let listing = WatchingListing(library: try Library.inMemory(), orderStore: orderStore)

        #expect(listing.order == .lastWatched)
    }

    @Test func onlySeriesWithStatusWatchingAreListed() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        for status in WatchStatus.allCases {
            try library.addTrackedSeries(title: status.title, seasons: [10], status: status)
        }
        let listing = WatchingListing(library: library, orderStore: orderStore)

        #expect(listing.series.map(\.title) == ["Watching"])
    }

    // MARK: - Recent

    @Test func lastWatchedListsTheMostRecentlyWatchedSeriesFirst() throws {
        let orderStore = TestOrderStore()
        let clock = TestClock()
        let library = try Library.inMemory(now: clock.now)
        let severance = try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        clock.advance()
        library.markNextEpisodeWatched(severance)
        clock.advance()
        library.markNextEpisodeWatched(andor)
        listing.retake()

        #expect(listing.series.map(\.title) == ["Andor", "Severance"])

        clock.advance()
        library.markNextEpisodeWatched(severance)
        listing.retake()

        #expect(listing.series.map(\.title) == ["Severance", "Andor"])
    }

    @Test func lastWatchedListsSeriesNeverWatchedMostRecentlyAddedFirst() throws {
        let orderStore = TestOrderStore()
        let clock = TestClock()
        let library = try Library.inMemory(now: clock.now)
        let severance = try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        try library.addTrackedSeries(title: "Older", seasons: [12], status: .watching)
        clock.advance()
        try library.addTrackedSeries(title: "Newer", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        clock.advance()
        library.markNextEpisodeWatched(severance)
        listing.retake()

        #expect(listing.series.map(\.title) == ["Severance", "Newer", "Older"])
    }

    // MARK: - Becoming Watching is activity

    @Test func aSeriesAddedAsWatchingTopsTheListingUntilAnotherHasActivity() throws {
        let clock = TestClock()
        let library = try Library.inMemory(now: clock.now)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        clock.advance()
        library.markNextEpisodeWatched(andor)
        let listing = WatchingListing(library: library, orderStore: TestOrderStore())

        clock.advance()
        try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        listing.retake()

        #expect(listing.series.map(\.title) == ["Severance", "Andor"])

        clock.advance()
        library.markNextEpisodeWatched(andor)
        listing.retake()

        #expect(listing.series.map(\.title) == ["Andor", "Severance"])
    }

    @Test(arguments: WatchStatus.allCases.filter { $0 != .watching })
    func aSeriesSetToWatchingLaterTopsTheListingAtTheNextRetake(from status: WatchStatus) throws {
        let clock = TestClock()
        let library = try Library.inMemory(now: clock.now)
        let fargo = try library.addTrackedSeries(title: "Fargo", seasons: [10], status: status)
        let dark = try library.addTrackedSeries(title: "Dark", seasons: [10], status: status)
        clock.advance()
        try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: TestOrderStore())

        clock.advance()
        library.setStatus(.watching, on: fargo)
        #expect(listing.series.map(\.title) == ["Andor", "Fargo"])
        listing.retake()
        #expect(listing.series.map(\.title) == ["Fargo", "Andor"])

        clock.advance()
        try library.edit(dark, title: "Dark", seasons: [10], status: .watching)
        #expect(listing.series.map(\.title) == ["Fargo", "Andor", "Dark"])
        listing.retake()
        #expect(listing.series.map(\.title) == ["Dark", "Fargo", "Andor"])
    }

    /// Series already Watching before becoming Watching was activity have no stamp, and are
    /// not given one: they wait below the rest until they are touched (ADR-0014).
    @Test func aWatchingSeriesWithNoActivityIsListedBelowTheOnesWithSomeUntilTouched() throws {
        let clock = TestClock()
        let library = try Library.inMemory(now: clock.now)
        try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        clock.advance()
        let fargo = try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        fargo.lastWatchedAt = nil
        let listing = WatchingListing(library: library, orderStore: TestOrderStore())
        #expect(listing.series.map(\.title) == ["Andor", "Fargo"])

        clock.advance()
        library.markNextEpisodeWatched(fargo)
        listing.retake()

        #expect(listing.series.map(\.title) == ["Fargo", "Andor"])
    }

    @Test func undoingAMisTappedFinishedTopsTheListingOnlyAtTheNextRetake() throws {
        let clock = TestClock()
        let library = try Library.inMemory(now: clock.now)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        clock.advance()
        try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        let listing = WatchingListing(library: library, orderStore: TestOrderStore())

        clock.advance()
        listing.setStatus(.finished, on: andor)
        listing.setStatus(.watching, on: andor)
        #expect(listing.series.map(\.title) == ["Severance", "Andor"])
        listing.retake()

        #expect(listing.series.map(\.title) == ["Andor", "Severance"])
    }

    @Test func savingASeriesThatWasAlreadyWatchingIsNotActivity() throws {
        let clock = TestClock()
        let library = try Library.inMemory(now: clock.now)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        clock.advance()
        try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        let listing = WatchingListing(library: library, orderStore: TestOrderStore())

        clock.advance()
        try library.edit(
            andor,
            title: "Andor!",
            seasons: [12],
            status: .watching,
            position: Position(season: 1, episode: 3)
        )
        library.setStatus(.watching, on: andor)
        listing.retake()

        #expect(listing.series.map(\.title) == ["Severance", "Andor!"])
    }

    // MARK: - Title

    @Test func titleListsASeriesJustAddedInItsAlphabeticalPlace() throws {
        let clock = TestClock()
        let library = try Library.inMemory(now: clock.now)
        try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        let listing = WatchingListing(library: library, orderStore: TestOrderStore())
        listing.order = .title

        clock.advance()
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        listing.retake()

        #expect(listing.series.map(\.title) == ["Andor", "Fargo", "Severance"])
    }

    @Test func titleListsSeriesAlphabeticallyWhateverTheirStamps() throws {
        let orderStore = TestOrderStore()
        let clock = TestClock()
        let library = try Library.inMemory(now: clock.now)
        let severance = try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        clock.advance()
        library.markNextEpisodeWatched(severance)

        listing.order = .title

        #expect(listing.series.map(\.title) == ["Andor", "Fargo", "Severance"])
    }

    @Test func titleOrdersWithoutRegardToCase() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Zoo", seasons: [10], status: .watching)
        try library.addTrackedSeries(title: "the office", seasons: [10], status: .watching)
        try library.addTrackedSeries(title: "Andor", seasons: [10], status: .watching)
        try library.addTrackedSeries(title: "The Office", seasons: [10], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        listing.order = .title

        let titles = listing.series.map(\.title)
        #expect(titles.first == "Andor")
        #expect(Set(titles[1...2]) == ["the office", "The Office"])
        #expect(titles.last == "Zoo")
    }

    @Test func titleOrdersWithoutRegardToDiacritics() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        try library.addTrackedSeries(title: "Élite", seasons: [10], status: .watching)
        try library.addTrackedSeries(title: "Dark", seasons: [10], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        listing.order = .title

        #expect(listing.series.map(\.title) == ["Dark", "Élite", "Fargo"])
    }

    @Test func titleDoesNotStripALeadingThe() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "The Bear", seasons: [10], status: .watching)
        try library.addTrackedSeries(title: "Severance", seasons: [10], status: .watching)
        try library.addTrackedSeries(title: "Bear", seasons: [10], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        listing.order = .title

        #expect(listing.series.map(\.title) == ["Bear", "Severance", "The Bear"])
    }

    // MARK: - Held still

    @Test func markingAnEpisodeWatchedLeavesEveryRowInPlace() throws {
        let orderStore = TestOrderStore()
        let clock = TestClock()
        let library = try Library.inMemory(now: clock.now)
        let severance = try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        clock.advance()
        library.markNextEpisodeWatched(andor)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        #expect(listing.series.map(\.title) == ["Andor", "Severance"])

        clock.advance()
        library.markNextEpisodeWatched(severance)

        #expect(listing.series.map(\.title) == ["Andor", "Severance"])
    }

    @Test func takingAWatchBackLeavesEveryRowInPlace() throws {
        let orderStore = TestOrderStore()
        let clock = TestClock()
        let library = try Library.inMemory(now: clock.now)
        let severance = try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        clock.advance()
        library.markNextEpisodeWatched(severance)
        clock.advance()
        library.markNextEpisodeWatched(andor)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        #expect(listing.series.map(\.title) == ["Andor", "Severance"])

        clock.advance()
        library.unwatchLastEpisode(severance)

        #expect(listing.series.map(\.title) == ["Andor", "Severance"])
    }

    @Test func editingASeriesLeavesEveryRowInPlace() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let fargo = try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        listing.order = .title
        #expect(listing.series.map(\.title) == ["Andor", "Fargo"])

        try library.edit(fargo, title: "Aargo", seasons: [10], status: .watching)

        #expect(listing.series.map(\.title) == ["Andor", "Aargo"])
    }

    @Test func pickingAnOrderRetakesTheSnapshot() throws {
        let orderStore = TestOrderStore()
        let clock = TestClock()
        let library = try Library.inMemory(now: clock.now)
        let severance = try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        clock.advance()
        library.markNextEpisodeWatched(andor)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        clock.advance()
        library.markNextEpisodeWatched(severance)
        #expect(listing.series.map(\.title) == ["Andor", "Severance"])

        listing.order = .title
        #expect(listing.series.map(\.title) == ["Andor", "Severance"])

        listing.order = .lastWatched
        #expect(listing.series.map(\.title) == ["Severance", "Andor"])
    }

    @Test func arrivingOnTheTabRetakesTheSnapshot() throws {
        let orderStore = TestOrderStore()
        let clock = TestClock()
        let library = try Library.inMemory(now: clock.now)
        let severance = try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        clock.advance()
        library.markNextEpisodeWatched(andor)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        clock.advance()
        library.markNextEpisodeWatched(severance)
        #expect(listing.series.map(\.title) == ["Andor", "Severance"])

        listing.retake()

        #expect(listing.series.map(\.title) == ["Severance", "Andor"])
    }

    @Test func aSeriesDeletedWhileHeldStillDropsOutAndTheRestKeepTheirPlaces() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        #expect(listing.series.map(\.title) == ["Severance", "Andor", "Fargo"])

        library.delete(.series(andor))

        #expect(listing.series.map(\.title) == ["Severance", "Fargo"])
    }

    // MARK: - Lapsed Rows

    @Test func answeringFinishedLeavesTheRowInPlaceLapsed() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        library.setStatus(.finished, on: andor)

        #expect(listing.series.map(\.title) == ["Severance", "Andor", "Fargo"])
        #expect(listing.isLapsed(andor))
        #expect(listing.series.filter(listing.isLapsed).map(\.title) == ["Andor"])
    }

    @Test func answeringWaitingLapsesTheRowAndKeepsItOutOfTheWaitingListing() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .waiting)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        #expect(listing.waiting.map(\.title) == ["Fargo"])

        library.setStatus(.waiting, on: andor)

        #expect(listing.series.map(\.title) == ["Andor"])
        #expect(listing.isLapsed(andor))
        #expect(listing.waiting.map(\.title) == ["Fargo"])
    }

    @Test func changingTheStatusInTheEditFormLapsesTheRowTheSameWay() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        try library.edit(andor, title: "Andor", seasons: [12], status: .dropped)

        #expect(listing.series.map(\.title) == ["Andor"])
        #expect(listing.isLapsed(andor))
    }

    @Test func settingTheStatusBackToWatchingUnLapsesTheRowWhereItStands() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        library.setStatus(.finished, on: andor)

        library.setStatus(.watching, on: andor)

        #expect(listing.series.map(\.title) == ["Severance", "Andor", "Fargo"])
        #expect(!listing.isLapsed(andor))
    }

    @Test func retakingTheSnapshotSweepsLapsedRowsOut() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        library.setStatus(.waiting, on: andor)
        #expect(listing.series.map(\.title) == ["Andor", "Fargo"])

        listing.retake()

        #expect(listing.series.map(\.title) == ["Fargo"])
        #expect(listing.waiting.map(\.title) == ["Andor"])
    }

    @Test func aLapsedRowThatIsDeletedDropsOutAtOnce() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        library.setStatus(.finished, on: andor)

        library.delete(.series(andor))

        #expect(listing.series.map(\.title) == ["Fargo"])
    }

    @Test func lapsingWritesNothingToTheLibrary() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        library.setStatus(.finished, on: andor)
        #expect(listing.isLapsed(andor))

        // A second listing over the same Library knows nothing of the lapse: the row is
        // derived from this listing's snapshot, and nothing about it was stored.
        let another = WatchingListing(library: library, orderStore: orderStore)
        #expect(another.series.isEmpty)
        #expect(library.watching.isEmpty)
    }

    @Test func aSeriesTheSnapshotNeverHeldIsNotALapsedRow() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        let fargo = try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .waiting)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        #expect(!listing.isLapsed(fargo))
        #expect(listing.waiting.map(\.title) == ["Fargo"])
    }

    // MARK: - Lapsed by this listing (the Watch App)

    @Test func answeringThroughTheListingLapsesTheRowWhereItStands() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        listing.setStatus(.finished, on: andor)

        #expect(andor.status == .finished)
        #expect(listing.watchAppSeries.map(\.title) == ["Severance", "Andor", "Fargo"])
        #expect(listing.isLapsed(andor))
    }

    @Test func answeringWaitingThroughTheListingKeepsTheRowOutOfTheWaitingListing() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        listing.setStatus(.waiting, on: andor)

        #expect(listing.watchAppSeries.map(\.title) == ["Andor"])
        #expect(listing.waiting.isEmpty)
    }

    @Test func backToWatchingThroughTheListingUnLapsesTheRowWhereItStands() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        listing.setStatus(.finished, on: andor)

        listing.setStatus(.watching, on: andor)

        #expect(andor.status == .watching)
        #expect(listing.watchAppSeries.map(\.title) == ["Severance", "Andor", "Fargo"])
        #expect(!listing.isLapsed(andor))
    }

    @Test func aSeriesLapsedDirectlyOnTheLibraryIsLeftOut() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        library.setStatus(.finished, on: andor)

        #expect(listing.watchAppSeries.map(\.title) == ["Fargo"])
        // The iPhone's listing still holds it as a Lapsed Row.
        #expect(listing.series.map(\.title) == ["Andor", "Fargo"])
    }

    @Test func aSeriesTakenBackToWatchingHereThenLapsedElsewhereIsLeftOut() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        listing.setStatus(.finished, on: andor)
        listing.setStatus(.watching, on: andor)

        library.setStatus(.dropped, on: andor)

        #expect(listing.watchAppSeries.isEmpty)
    }

    @Test func aSeriesLapsedHereThenChangedElsewhereIsLeftOut() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        listing.setStatus(.finished, on: andor)

        library.setStatus(.dropped, on: andor)

        #expect(listing.watchAppSeries.isEmpty)
    }

    @Test func aRetakeForgetsWhatTheListingLapsed() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        listing.setStatus(.finished, on: andor)
        // Set back to Watching on the phone, then re-taken: Andor is held again.
        library.setStatus(.watching, on: andor)
        listing.retakeInStoredOrder()

        // Lapsed on the phone after the re-take, it is left out: the earlier answer given
        // here, to the same Status, is not remembered.
        library.setStatus(.finished, on: andor)

        #expect(listing.watchAppSeries.isEmpty)
    }

    @Test func theWatchAppIsEmptyWhenEveryRowLeftWasLapsedOnThePhone() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        #expect(!listing.isWatchAppEmpty)

        library.setStatus(.finished, on: andor)

        #expect(listing.isWatchAppEmpty)
        #expect(!listing.isEmpty)
    }

    @Test func theWatchAppIsNotEmptyWhileItHoldsARowLapsedHereOrAWaitingSeries() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        listing.setStatus(.finished, on: andor)
        #expect(!listing.isWatchAppEmpty)

        listing.retakeInStoredOrder()
        #expect(listing.isWatchAppEmpty)

        library.setStatus(.waiting, on: andor)
        #expect(!listing.isWatchAppEmpty)
    }

    @Test func theWatchAppSeriesAreNarrowedByTheFilter() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        listing.filter.searchText = "far"

        #expect(listing.watchAppSeries.map(\.title) == ["Fargo"])
    }

    // MARK: - Joined rows

    @Test func aWaitingSeriesSetToWatchingJoinsTheListingAtTheBottom() throws {
        let orderStore = TestOrderStore()
        let clock = TestClock()
        let library = try Library.inMemory(now: clock.now)
        try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let fargo = try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .waiting)
        let severance = try library.addTrackedSeries(
            title: "Severance", seasons: [9], status: .watching
        )
        clock.advance()
        library.markNextEpisodeWatched(severance)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        #expect(listing.series.map(\.title) == ["Severance", "Andor"])

        library.setStatus(.watching, on: fargo)

        #expect(listing.series.map(\.title) == ["Severance", "Andor", "Fargo"])
        #expect(!listing.isLapsed(fargo))
        #expect(listing.waiting.isEmpty)
    }

    @Test func twoJoinersAreAppendedInTheOrderInForce() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let severance = try library.addTrackedSeries(
            title: "Severance", seasons: [9], status: .waiting
        )
        let fargo = try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .waiting)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        listing.order = .title

        library.setStatus(.watching, on: severance)
        library.setStatus(.watching, on: fargo)

        #expect(listing.series.map(\.title) == ["Andor", "Fargo", "Severance"])
    }

    @Test func aJoinedRowSetBackToWaitingReturnsToTheWaitingListingAtOnce() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let fargo = try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .waiting)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        library.setStatus(.watching, on: fargo)
        #expect(listing.series.map(\.title) == ["Andor", "Fargo"])

        library.setStatus(.waiting, on: fargo)

        #expect(listing.series.map(\.title) == ["Andor"])
        #expect(!listing.isLapsed(fargo))
        #expect(listing.waiting.map(\.title) == ["Fargo"])
    }

    @Test func retakingTheSnapshotSortsJoinersIn() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .waiting)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        listing.order = .title
        library.setStatus(.watching, on: andor)
        #expect(listing.series.map(\.title) == ["Severance", "Andor"])

        listing.retake()

        #expect(listing.series.map(\.title) == ["Andor", "Severance"])
    }

    @Test func joiningWritesNothingToTheLibrary() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        let fargo = try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .waiting)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        library.setStatus(.watching, on: fargo)
        #expect(listing.series.map(\.title) == ["Fargo"])

        // A fresh listing lists it too, but only because the Library says it is Watching:
        // the join itself left nothing behind but the Status change the user asked for.
        let another = WatchingListing(library: library, orderStore: orderStore)
        #expect(another.series.map(\.title) == ["Fargo"])
        #expect(!another.isLapsed(fargo))
    }

    // MARK: - Where the choice is kept

    @Test func theChosenOrderSurvivesAnAppRelaunch() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        let listing = WatchingListing(library: library, orderStore: orderStore)

        listing.order = .title

        let relaunched = WatchingListing(library: library, orderStore: orderStore)
        #expect(relaunched.order == .title)
    }

    @Test func theChosenOrderIsNotKeptInTheLibrary() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        let listing = WatchingListing(library: library, orderStore: orderStore)

        listing.order = .title

        let otherOrderStore = TestOrderStore()
        let overTheSameLibrary = WatchingListing(library: library, orderStore: otherOrderStore)
        #expect(overTheSameLibrary.order == .lastWatched)
    }

    @Test func aChoiceThatCannotBeReadFallsBackToLastWatched() throws {
        let orderStore = TestOrderStore()
        orderStore.write("by-hunch")

        let listing = WatchingListing(library: try Library.inMemory(), orderStore: orderStore)

        #expect(listing.order == .lastWatched)
    }

    // The Watch App has no picker: the order in force there is whichever was last picked
    // on the phone, which reaches it through the order store while it is running.

    @Test func aRetakeInTheStoredOrderTakesUpAChoiceMadeOnAnotherDevice() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let onTheWatch = WatchingListing(library: library, orderStore: orderStore)
        #expect(onTheWatch.series.map(\.title) == ["Andor", "Severance"])

        let onThePhone = WatchingListing(library: library, orderStore: orderStore)
        onThePhone.order = .title
        try library.addTrackedSeries(title: "Bluey", seasons: [52], status: .watching)
        onTheWatch.retakeInStoredOrder()

        #expect(onTheWatch.order == .title)
        #expect(onTheWatch.series.map(\.title) == ["Andor", "Bluey", "Severance"])
    }

    @Test func aRetakeInTheStoredOrderWritesNothingBack() throws {
        let orderStore = TestOrderStore()
        orderStore.write("by-hunch")
        let listing = WatchingListing(library: try Library.inMemory(), orderStore: orderStore)

        listing.retakeInStoredOrder()

        #expect(listing.order == .lastWatched)
        #expect(orderStore.read() == "by-hunch")
    }

    // MARK: - Narrowing by title

    // The Watching tab's Library Filter: its own, offering the search text alone, and a
    // view over the held-still snapshot — it hides rows and moves nothing (ADR-0014). The
    // matching rule is `LibraryFilter`'s and is tested there, not again here.

    @Test func theSearchTextNarrowsTheWatchingListingToTitlesContainingIt() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        listing.filter.searchText = "an"

        #expect(listing.series.map(\.title) == ["Severance", "Andor"])
    }

    @Test func theSameTextNarrowsTheWaitingListing() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .waiting)
        try library.addTrackedSeries(title: "The Bear", seasons: [8], status: .waiting)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        listing.filter.searchText = "bear"

        #expect(listing.series.isEmpty)
        #expect(listing.waiting.map(\.title) == ["The Bear"])
    }

    @Test func rowsThatRemainKeepTheSnapshotsOrderAndClearingRestoresEveryRowInItsPlace() throws {
        let orderStore = TestOrderStore()
        let clock = TestClock()
        let library = try Library.inMemory(now: clock.now)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let fargo = try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        let severance = try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        clock.advance()
        library.markNextEpisodeWatched(severance)
        clock.advance()
        library.markNextEpisodeWatched(andor)
        clock.advance()
        library.markNextEpisodeWatched(fargo)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        #expect(listing.series.map(\.title) == ["Fargo", "Andor", "Severance"])

        listing.filter.searchText = "an"
        #expect(listing.series.map(\.title) == ["Andor", "Severance"])

        listing.filter.searchText = ""
        #expect(listing.series.map(\.title) == ["Fargo", "Andor", "Severance"])
    }

    @Test func narrowingNeverRetakesTheSnapshot() throws {
        let orderStore = TestOrderStore()
        let clock = TestClock()
        let library = try Library.inMemory(now: clock.now)
        let severance = try library.addTrackedSeries(title: "Severance", seasons: [9], status: .watching)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        clock.advance()
        library.markNextEpisodeWatched(andor)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        clock.advance()
        library.markNextEpisodeWatched(severance)
        #expect(listing.series.map(\.title) == ["Andor", "Severance"])

        listing.filter.searchText = "n"
        #expect(listing.series.map(\.title) == ["Andor", "Severance"])

        listing.filter.searchText = ""
        #expect(listing.series.map(\.title) == ["Andor", "Severance"])
    }

    @Test func narrowingWritesNothing() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)

        listing.filter.searchText = "andor"

        #expect(library.watching.count == 2)
        let another = WatchingListing(library: library, orderStore: orderStore)
        #expect(another.series.count == 2)
    }

    @Test func aLapsedRowMatchesLikeAnyOtherRow() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        let andor = try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        library.setStatus(.waiting, on: andor)

        listing.filter.searchText = "andor"

        #expect(listing.series.map(\.title) == ["Andor"])
        #expect(listing.isLapsed(andor))
        #expect(listing.waiting.isEmpty)
    }

    @Test func aJoinedRowMatchesLikeAnyOtherRow() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let fargo = try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .waiting)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        library.setStatus(.watching, on: fargo)

        listing.filter.searchText = "fargo"

        #expect(listing.series.map(\.title) == ["Fargo"])
        #expect(!listing.isLapsed(fargo))
    }

    @Test func retakingTheSnapshotKeepsTheFilter() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        try library.addTrackedSeries(title: "Fargo", seasons: [10], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        listing.filter.searchText = "fargo"

        listing.retake()
        #expect(listing.filter.searchText == "fargo")
        #expect(listing.series.map(\.title) == ["Fargo"])

        listing.order = .title
        #expect(listing.filter.searchText == "fargo")
        #expect(listing.series.map(\.title) == ["Fargo"])
    }

    @Test func aNewListingStartsWithNoFilter() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        try library.addTrackedSeries(title: "Andor", seasons: [12], status: .watching)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        listing.filter.searchText = "nothing like this"

        let relaunched = WatchingListing(library: library, orderStore: orderStore)

        #expect(relaunched.filter == LibraryFilter())
        #expect(relaunched.series.map(\.title) == ["Andor"])
    }

    @Test func theListingIsEmptyOnlyWhenItHoldsNothingToListWhateverTheFilterSays() throws {
        let orderStore = TestOrderStore()
        let library = try Library.inMemory()
        let empty = WatchingListing(library: library, orderStore: orderStore)
        #expect(empty.isEmpty)

        try library.addTrackedSeries(title: "Andor", seasons: [12], status: .waiting)
        let listing = WatchingListing(library: library, orderStore: orderStore)
        listing.filter.searchText = "nothing like this"

        #expect(!listing.isEmpty)
        #expect(listing.series.isEmpty)
        #expect(listing.waiting.isEmpty)
    }
}
