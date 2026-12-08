import Cocoa

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var browser: BrowserController?
    private var dockTile: DockTileManager?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Instance unique
        let bundleID = Bundle.main.bundleIdentifier ?? ""
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        if running.count > 1 {
            NSApp.terminate(nil)
            return
        }

        NSApp.mainMenu = MenuBuilder.makeMainMenu()

        browser = BrowserController()
        dockTile = DockTileManager()

        browser?.onSnapshotUpdated = { [weak self] image, title in
            self?.dockTile?.update(snapshot: image, title: title)
        }
        browser?.onTitleUpdated = { [weak self] title in
            self?.dockTile?.updateTitle(title)
        }

        // Ouvre la page d'accueil en silence
        browser?.load(urlString: "https://duckduckgo.com")
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        guard let browser else { return nil }
        LinkTarget.shared.browser = browser
        ButtonTarget.shared.browser = browser
        TextFieldTarget.shared.browser = browser
        return MenuBuilder.shared.buildDockMenu(browser: browser)
    }

    // Clic sur l'icône du Dock : ne rien faire, pas de fenêtre
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        return false
    }

    // Pas de fenêtre visible, on ne quitte pas quand la dernière ferme
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        dockTile?.restoreAppIcon()
    }

    // Accessible depuis le menu
    @objc func goToAddressOrSearch() {
        AddressPanel.shared.present { [weak self] input in
            self?.browser?.navigate(input: input)
        }
    }
}
