import Cocoa

/// Options du menu : Dock, démarrage à la session, Finder.
enum OptionsHelper {

    private static var bundlePath: String { Bundle.main.bundlePath }
    private static var bundleID: String { Bundle.main.bundleIdentifier ?? "com.example.dockbrowser" }

    private static var launchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/\(bundleID).plist")
    }

    // MARK: - Keep in Dock

    /// Ajoute ou retire l'app des éléments persistants du Dock (via defaults).
    static func toggleKeepInDock() {
        let isPersistent = isInDockPersistent()
        if isPersistent {
            runShell("/usr/bin/defaults", ["write", "com.apple.dock", "persistent-apps", "-array-del", "{'tile-data'={'file-data'={'_CFURLString'='file://\(bundlePath)/';'_CFURLStringType'=15;};};}"])
        }
        // Méthode robuste : on réécrit la liste sans cette app
        rewriteDockPersistentApps(addingApp: !isPersistent)
        runShell("/usr/bin/killall", ["Dock"])
    }

    private static func isInDockPersistent() -> Bool {
        let plist = NSDictionary(contentsOfFile: NSHomeDirectory() + "/Library/Preferences/com.apple.dock.plist")
        let apps = plist?["persistent-apps"] as? [[String: Any]] ?? []
        return apps.contains { item in
            let tile = item["tile-data"] as? [String: Any]
            let file = tile?["file-data"] as? [String: Any]
            return (file?["_CFURLString"] as? String)?.contains(bundlePath) ?? false
        }
    }

    private static func rewriteDockPersistentApps(addingApp: Bool) {
        let prefsPath = NSHomeDirectory() + "/Library/Preferences/com.apple.dock.plist"
        guard let dict = NSMutableDictionary(contentsOfFile: prefsPath) else { return }
        var apps = dict["persistent-apps"] as? [[String: Any]] ?? []

        apps.removeAll { item in
            let tile = item["tile-data"] as? [String: Any]
            let file = tile?["file-data"] as? [String: Any]
            return (file?["_CFURLString"] as? String)?.contains(bundlePath) ?? false
        }

        if addingApp {
            apps.append([
                "tile-data": [
                    "file-data": [
                        "_CFURLString": "file://\(bundlePath)/",
                        "_CFURLStringType": 15
                    ]
                ]
            ])
        }

        dict["persistent-apps"] = apps
        dict.write(toFile: prefsPath, atomically: true)
    }

    // MARK: - Ouvrir avec la session (LaunchAgent)

    static func toggleOpenAtLogin() {
        let fm = FileManager.default
        if fm.fileExists(atPath: launchAgentURL.path) {
            try? fm.removeItem(at: launchAgentURL)
            runShell("/bin/launchctl", ["unload", launchAgentURL.path])
        } else {
            let plist: [String: Any] = [
                "Label": bundleID,
                "ProgramArguments": ["/usr/bin/open", "-g", bundlePath],
                "RunAtLoad": true
            ]
            let dir = launchAgentURL.deletingLastPathComponent()
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            (plist as NSDictionary).write(to: launchAgentURL, atomically: true)
            runShell("/bin/launchctl", ["load", launchAgentURL.path])
        }
    }

    // MARK: - Finder

    static func showInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: bundlePath)])
    }

    // MARK: - Shell

    @discardableResult
    private static func runShell(_ path: String, _ args: [String]) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try? p.run()
        p.waitUntilExit()
        return p.terminationStatus
    }
}
