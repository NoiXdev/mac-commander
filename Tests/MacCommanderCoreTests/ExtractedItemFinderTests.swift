import Foundation
import Testing

@testable import MacCommanderCore

struct ExtractedItemFinderTests {
    private let now = Date(timeIntervalSince1970: 1_000_000)

    /// The newest item, with whatever its folder received within two seconds of it; other folders don't count.
    @Test func newestBatchIsTheNewestItemAndItsCompanions() {
        let dir = URL(fileURLWithPath: "/tmp/x")
        let other = URL(fileURLWithPath: "/tmp/y")
        let batch = ExtractedItemFinder.newestBatch([
            (dir.appendingPathComponent("old.txt"), now.addingTimeInterval(-30)),
            (dir.appendingPathComponent("b"), now.addingTimeInterval(-1)),
            (dir.appendingPathComponent("a"), now),
            (other.appendingPathComponent("c"), now.addingTimeInterval(-0.5)),
        ])
        #expect(batch.map(\.lastPathComponent) == ["a", "b"])
        #expect(ExtractedItemFinder.newestBatch([]).isEmpty)
    }

    @Test func itemsInsideAnotherResultAreLeftOut() {
        let urls = ["/d/archive", "/d/archive/inner.txt", "/d/archive/sub/deep.txt", "/d/archivex"]
            .map { URL(fileURLWithPath: $0) }
        #expect(ExtractedItemFinder.topLevel(urls).map(\.path) == ["/d/archive", "/d/archivex"])
    }

    /// A just-unpacked item is found by its date added; hidden files (.DS_Store) and the archive never are.
    @Test func findsItemsAddedSinceTheGivenTime() throws {
        let tmp = try TemporaryDirectory()
        _ = try tmp.folder("unpacked")
        _ = try tmp.file(".DS_Store")
        _ = try tmp.file("unpacked.zip")
        let start = Date().addingTimeInterval(-60)

        #expect(ExtractedItemFinder.newestAdded(in: [tmp.url], since: start).map(\.lastPathComponent) == ["unpacked"])
        #expect(ExtractedItemFinder.newestAdded(in: [tmp.url], since: Date().addingTimeInterval(60)).isEmpty)
        #expect(ExtractedItemFinder.newestAdded(in: [tmp.url.appendingPathComponent("missing")], since: start).isEmpty)
    }

    /// Archive Utility unpacks next to the archive: a new item in a folder without one (a document just saved)
    /// isn't taken for an unpacked one.
    @Test func itemsWithoutAnArchiveBesideThemAreIgnored() throws {
        let tmp = try TemporaryDirectory()
        _ = try tmp.file("notes.txt")
        #expect(ExtractedItemFinder.newestAdded(in: [tmp.url], since: Date().addingTimeInterval(-60)).isEmpty)
    }

    /// Spotlight is only asked when the folders have nothing new, and asked again while it has nothing yet.
    @Test func fallsBackToSpotlightAndRetries() async throws {
        let tmp = try TemporaryDirectory()
        let found = try tmp.folder("found")
        _ = try tmp.file("found.zip")
        let calls = Counter()
        let since = Date().addingTimeInterval(-60)

        let result = await ExtractedItemFinder.find(in: [], since: since) { _ in
            await calls.increment() < 2 ? [] : [found, found.appendingPathComponent("inner")]
        }
        #expect(result.map(\.lastPathComponent) == ["found"])
        #expect(await calls.value == 2)

        let none = await ExtractedItemFinder.find(in: [tmp.url], since: since) { _ in
            await calls.increment()
            return []
        }
        #expect(none.map(\.lastPathComponent) == ["found"])
        #expect(await calls.value == 2)
    }

    @Test func emptyWhenNothingIsNew() async throws {
        let calls = Counter()
        let result = await ExtractedItemFinder.find(in: [], since: Date()) { _ in
            await calls.increment()
            return []
        }
        #expect(result.isEmpty)
        #expect(await calls.value == ExtractedItemFinder.spotlightAttempts)
    }
}

private actor Counter {
    private(set) var value = 0

    @discardableResult
    func increment() -> Int {
        value += 1
        return value
    }
}
