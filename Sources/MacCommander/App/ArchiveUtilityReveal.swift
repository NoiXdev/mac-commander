import AppKit

/// What MacCommander knows about Archive Utility's reveals: whether a reopen came from it, and where its
/// unpacked items most likely are (`ExtractedItemFinder` looks there before asking Spotlight).
@MainActor
enum ArchiveUtilityReveal {
    static let bundleID = "com.apple.archiveutility"
    /// The folders of the latest archives handed to Archive Utility from MacCommander, newest first.
    private static var handedOffFolders: [URL] = []

    /// The current Apple Event was sent by Archive Utility, or Archive Utility is still running (it quits right
    /// after unpacking; the sender isn't always known).
    static func isFromArchiveUtility() -> Bool {
        if let pid = NSAppleEventManager.shared().currentAppleEvent?
            .attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr))?.int32Value,
            NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == bundleID {
            return true
        }
        return !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    /// Notes that `archive` was opened with Archive Utility, which unpacks it next to itself.
    static func noteHandOff(_ archive: URL) {
        let folder = archive.deletingLastPathComponent().standardizedFileURL
        handedOffFolders.removeAll { $0 == folder }
        handedOffFolders.insert(folder, at: 0)
        handedOffFolders = Array(handedOffFolders.prefix(5))
    }

    /// The handed-off folders, then Downloads and the Desktop, where archives from the web and mail land.
    static func likelyFolders() -> [URL] {
        let fm = FileManager.default
        return handedOffFolders
            + [.downloadsDirectory, .desktopDirectory].compactMap { fm.urls(for: $0, in: .userDomainMask).first }
    }
}
