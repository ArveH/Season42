import Foundation
import Testing
@testable import Season42

/// A row still on screen when what it draws is deleted. A list animates the row away, and
/// SwiftUI can draw it again while it goes, off the object it was handed before the delete —
/// so everything a row reads has to stay readable on that object. SwiftData ends the app on
/// a read it can't answer, so what fails here is the test host, not an expectation.
///
/// A sync comes first in each, because that is how a row comes to hold an object nothing has
/// read yet: a Poster or a Logo is only fetched from the store when it is first drawn.
@MainActor
struct DeletedRowTests {
    /// Large enough that the store keeps it in a file of its own, as it does a real Poster.
    private let picture = PreviewPoster.bytes(.systemIndigo) + Data(count: 300_000)

    private func library() throws -> Library {
        let url = try temporaryStoreDirectory().appending(path: "Library.store")
        return try Library.onDiskOnAnUnlockedDevice(at: url)
    }

    private func syncLands() {
        NotificationCenter.default.post(name: .NSPersistentStoreRemoteChange, object: nil)
    }

    @Test func aMovieRowCanStillBeDrawnAfterItsMovieIsDeleted() throws {
        let library = try library()
        let service = try library.addStreamingService(name: "Netflix", logo: picture)
        let added = try library.addTrackedMovie(
            title: "Arrival", poster: picture, streamingService: service
        ).entry
        library.setWatched(true, on: added)
        syncLands()
        let heldByRow = try #require(library.trackedMovies.first)

        library.delete(.movie(heldByRow))

        #expect(library.trackedMovies.isEmpty)
        #expect(heldByRow.poster == picture)
        #expect(heldByRow.title == "Arrival")
        #expect(heldByRow.isWatched)
        #expect(heldByRow.streamingService?.logo == picture)
    }

    @Test func aSeriesRowCanStillBeDrawnAfterItsSeriesIsDeleted() throws {
        let library = try library()
        try library.addTrackedSeries(TrackedSeriesDraft(
            title: "Severance", poster: picture, seasons: [9], status: .watching
        ))
        syncLands()
        let heldByRow = try #require(library.trackedSeries.first)

        library.delete(.series(heldByRow))

        #expect(library.trackedSeries.isEmpty)
        #expect(heldByRow.poster == picture)
        #expect(heldByRow.title == "Severance")
        #expect(heldByRow.status == .watching)
        #expect(heldByRow.nextEpisodeLine == nil)
    }

    @Test func aServiceRowCanStillBeDrawnAfterItsServiceIsDeleted() throws {
        let library = try library()
        try library.addStreamingService(name: "Netflix", logo: picture)
        syncLands()
        let heldByRow = try #require(library.streamingServices.first)

        library.deleteStreamingService(heldByRow)

        #expect(library.streamingServices.isEmpty)
        #expect(heldByRow.name == "Netflix")
        #expect(heldByRow.logo == picture)
    }

    @Test func aServiceRowCanStillBeDrawnAfterItsServiceIsMergedAway() throws {
        let library = try library()
        let added = try library.addStreamingService(name: "Netflix", logo: picture)
        try library.addStreamingService(name: "Netflix Norge", logo: picture)
        try library.addTrackedMovie(title: "Arrival", streamingService: added)
        syncLands()
        let heldByRow = try #require(library.streamingServices.first { $0.name == "Netflix" })
        let target = try #require(library.streamingServices.first { $0.name == "Netflix Norge" })

        library.mergeStreamingService(heldByRow, into: target)

        #expect(library.streamingServices.map(\.name) == ["Netflix Norge"])
        #expect(library.trackedMovies.first?.streamingService?.name == "Netflix Norge")
        #expect(heldByRow.name == "Netflix")
        #expect(heldByRow.logo == picture)
    }
}
