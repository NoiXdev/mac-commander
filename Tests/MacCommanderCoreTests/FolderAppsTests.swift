import Foundation
import Testing

@testable import MacCommanderCore

struct FolderAppsTests {
    private let storm = OpenWithRule(bundleIdentifier: "com.jetbrains.PhpStorm", appPath: "/Applications/PhpStorm.app", appName: "PhpStorm")
    private let code = OpenWithRule(bundleIdentifier: nil, appPath: "/Applications/Code.app", appName: "Code")
    private let gone = OpenWithRule(bundleIdentifier: "com.example.Gone", appPath: "/Applications/Gone.app", appName: "Gone")

    private var locator: FolderAppsLocator {
        FolderAppsLocator(
            bundles: ["com.jetbrains.PhpStorm": URL(fileURLWithPath: "/Applications/PhpStorm.app")],
            existing: ["/Applications/Code.app"])
    }

    /// Adding an app that's already listed (same bundle id, else same path) replaces it instead of listing it twice.
    @Test func addingKeepsEachAppOnce() {
        var apps = FolderApps.adding(storm, to: [])
        apps = FolderApps.adding(code, to: apps)
        let moved = OpenWithRule(bundleIdentifier: "com.jetbrains.PhpStorm", appPath: "/Users/me/Applications/PhpStorm.app", appName: "PhpStorm")
        apps = FolderApps.adding(moved, to: apps)
        apps = FolderApps.adding(OpenWithRule(appPath: "/Applications/Code.app/", appName: "Code"), to: apps)
        #expect(apps.map(\.appName) == ["PhpStorm", "Code"])
        #expect(apps[0].appPath == "/Users/me/Applications/PhpStorm.app")
    }

    /// Installed apps, in order and once each, only when every item is a folder.
    @Test func offeredOnlyForFolders() {
        let folders = [URL(fileURLWithPath: "/p/site"), URL(fileURLWithPath: "/p/api")]
        let isFolder: (URL) -> Bool = { $0.pathExtension.isEmpty }
        let apps = FolderApps.applications([storm, gone, code, storm], for: folders, locator: locator, isFolder: isFolder)
        #expect(apps.map(\.lastPathComponent) == ["PhpStorm.app", "Code.app"])

        let mixed = folders + [URL(fileURLWithPath: "/p/readme.md")]
        #expect(FolderApps.applications([storm], for: mixed, locator: locator, isFolder: isFolder).isEmpty)
        #expect(FolderApps.applications([storm], for: [], locator: locator, isFolder: isFolder).isEmpty)
        #expect(FolderApps.applications([], for: folders, locator: locator, isFolder: isFolder).isEmpty)
    }

    /// A package (an app bundle) opens like a file: it isn't a folder here.
    @Test func packagesAreNotFolders() throws {
        let tmp = try TemporaryDirectory()
        let folder = try tmp.folder("site")
        let package = try tmp.folder("Thing.app")
        let file = try tmp.file("notes.txt")
        #expect(FolderApps.isFolder(folder))
        #expect(!FolderApps.isFolder(package))
        #expect(!FolderApps.isFolder(file))
    }

    @Test func folderAppsRoundTripAndSkipBadEntries() throws {
        var prefs = Preferences()
        prefs.folderApps = [storm, code]
        let again = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(prefs))
        #expect(again.folderApps == [storm, code])

        let json = #"{"folderApps": [{"appPath": "/Applications/Code.app", "appName": "Code"}, 7, {"appName": "x"}]}"#
        let decoded = try JSONDecoder().decode(Preferences.self, from: Data(json.utf8))
        #expect(decoded.folderApps.map(\.appName) == ["Code"])
        #expect(try JSONDecoder().decode(Preferences.self, from: Data("{}".utf8)).folderApps.isEmpty)
    }
}

private struct FolderAppsLocator: ApplicationLocating {
    var bundles: [String: URL] = [:]
    var existing: Set<String> = []

    func applicationURL(bundleIdentifier: String) -> URL? { bundles[bundleIdentifier] }
    func applicationExists(at url: URL) -> Bool { existing.contains(url.standardizedFileURL.path) }
    func systemDefaultApplication(for url: URL) -> URL? { nil }
    func isDirectory(_ url: URL) -> Bool { false }
}
