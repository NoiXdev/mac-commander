import Foundation

/// Finds what Archive Utility just unpacked. Archive Utility is sandboxed and can't hand the unpacked items to a
/// file browser other than the Finder: it only sends a reopen event, with no path. The unpacked item is the one
/// its folder received last: its date added (`addedToDirectoryDate`) is when the extraction finished, also for
/// a file whose own dates come from the archive. Archive Utility unpacks next to the archive, so only items
/// whose folder holds an archive count (a document saved a moment ago elsewhere doesn't).
public enum ExtractedItemFinder {
    /// How far back an item still counts as just unpacked.
    public static let recentWindow: TimeInterval = 60
    /// Items added this close to the newest one belong to the same extraction.
    static let batchSpread: TimeInterval = 2
    /// Spotlight indexes a new item after a moment: the search is tried this many times, a second apart.
    static let spotlightAttempts = 3

    /// The newest unpacked items: looked for in `folders` first (cheap), then with Spotlight in the home folder.
    /// Empty when nothing was added since `since`.
    public static func find(
        in folders: [URL], since: Date,
        spotlight: @Sendable (Date) async -> [URL] = spotlightAdded(since:)
    ) async -> [URL] {
        let found = newestAdded(in: folders, since: since)
        if !found.isEmpty { return found }
        for attempt in 0..<spotlightAttempts {
            if attempt > 0 { try? await Task.sleep(for: .seconds(1)) }
            let found = newestBatch(dated(topLevel(await spotlight(since)), since: since))
            if !found.isEmpty { return found }
        }
        return []
    }

    /// The newest batch among the visible top-level items of `folders` added at or after `since`.
    public static func newestAdded(in folders: [URL], since: Date) -> [URL] {
        var items: [URL] = []
        for folder in Set(folders.map(\.standardizedFileURL)) {
            items += (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.addedToDirectoryDateKey], options: [.skipsHiddenFiles])) ?? []
        }
        return newestBatch(dated(items, since: since))
    }

    /// Items with their date added, when that is at or after `since` and their folder holds an archive. Hidden
    /// items and archives themselves (a fresh download) are left out.
    static func dated(_ urls: [URL], since: Date) -> [(url: URL, added: Date)] {
        var holdsArchive: [URL: Bool] = [:]
        return urls.compactMap { url in
            guard !url.lastPathComponent.hasPrefix("."), !ArchiveFormats.isArchive(url),
                let added = try? url.resourceValues(forKeys: [.addedToDirectoryDateKey]).addedToDirectoryDate,
                added >= since
            else { return nil }
            let folder = url.standardizedFileURL.deletingLastPathComponent()
            if holdsArchive[folder] == nil {
                let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
                holdsArchive[folder] = names.contains { ArchiveFormats.isArchive(URL(fileURLWithPath: $0)) }
            }
            return holdsArchive[folder] == true ? (url, added) : nil
        }
    }

    /// Leaves out the items inside another of `urls` (an unpacked folder's contents are new too).
    static func topLevel(_ urls: [URL]) -> [URL] {
        let paths = Set(urls.map { $0.standardizedFileURL.path })
        return urls.filter { url in
            var parent = url.standardizedFileURL.deletingLastPathComponent()
            while parent.path != "/" {
                if paths.contains(parent.path) { return false }
                parent = parent.deletingLastPathComponent()
            }
            return true
        }
    }

    /// The newest item and the items its folder received with it (within `batchSpread`), sorted by path.
    static func newestBatch(_ candidates: [(url: URL, added: Date)]) -> [URL] {
        guard let newest = candidates.max(by: { $0.added < $1.added }) else { return [] }
        let folder = newest.url.standardizedFileURL.deletingLastPathComponent()
        return candidates
            .filter {
                $0.url.standardizedFileURL.deletingLastPathComponent() == folder
                    && newest.added.timeIntervalSince($0.added) <= batchSpread
            }
            .map(\.url)
            .sorted { $0.path < $1.path }
    }

    /// Items Spotlight knows were added to their folder at or after `since`, in the home folder.
    @Sendable public static func spotlightAdded(since: Date) async -> [URL] {
        await MainActor.run { SpotlightSearchOnce() }.run(
            NSPredicate(format: "%K >= %@", "kMDItemDateAdded", since as NSDate))
    }
}
