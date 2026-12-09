import Foundation

/// Apps offered first in the Open With menu for folders, such as an editor or IDE that opens a folder as a
/// project. Set in Settings ▸ Open With. A double-click still opens the folder in MacCommander.
public enum FolderApps {
    /// `apps` with `rule` added at the end. An app already listed (same bundle identifier, else same path) is
    /// replaced in place instead, so it is never listed twice.
    public static func adding(_ rule: OpenWithRule, to apps: [OpenWithRule]) -> [OpenWithRule] {
        var apps = apps
        if let index = apps.firstIndex(where: { isSameApp($0, rule) }) {
            apps[index] = rule
        } else {
            apps.append(rule)
        }
        return apps
    }

    /// The installed apps of `apps` to offer for `urls`, in order and each once. Empty unless every item is a
    /// folder (`isFolder`: a directory that isn't a package). Missing apps are skipped. Off the main actor.
    public static func applications(
        _ apps: [OpenWithRule], for urls: [URL], locator: some ApplicationLocating,
        isFolder: (URL) -> Bool = FolderApps.isFolder
    ) -> [URL] {
        guard !apps.isEmpty, !urls.isEmpty, urls.allSatisfy(isFolder) else { return [] }
        var seen = Set<String>()
        return apps
            .compactMap { OpenWithRules.application(for: $0, locator: locator) }
            .filter { seen.insert($0.standardizedFileURL.path).inserted }
    }

    /// A directory on disk that isn't a package (an `.app` or `.rtfd` opens like a file).
    @Sendable public static func isFolder(_ url: URL) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        return values?.isDirectory == true && values?.isPackage != true
    }

    private static func isSameApp(_ lhs: OpenWithRule, _ rhs: OpenWithRule) -> Bool {
        if let a = lhs.bundleIdentifier, let b = rhs.bundleIdentifier { return a == b }
        return URL(fileURLWithPath: lhs.appPath).standardizedFileURL.path
            == URL(fileURLWithPath: rhs.appPath).standardizedFileURL.path
    }
}
