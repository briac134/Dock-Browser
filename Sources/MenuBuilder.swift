import Cocoa

/// Construit le menu contextuel (clic droit sur l'icône du Dock).
/// Le menu est recalculé à chaque ouverture via NSMenuDelegate pour afficher le titre courant.
final class MenuBuilder: NSObject, NSMenuDelegate {

    static let shared = MenuBuilder()
    weak var browser: BrowserController?

    /// Menu principal (barre de menu de l'app, masquée car pas de fenêtre)
    static func makeMainMenu() -> NSMenu {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        return main
    }

    /// Construit le menu du Dock (appelé par applicationDockMenu, à brancher dans AppDelegate)
    func buildDockMenu(browser: BrowserController) -> NSMenu {
        self.browser = browser
        let menu = NSMenu()
        menu.delegate = self

        // Titre (non cliquable, grisé)
        let title = NSMenuItem(title: browser.currentTitle, action: nil, keyEquivalent: "")
        title.isEnabled = false
        menu.addItem(title)
        menu.addItem(.separator())

        // Search the Web (adresse ou recherche)
        let search = NSMenuItem(title: "Search the Web…",
                                action: #selector(AppDelegate.goToAddressOrSearch),
                                keyEquivalent: "")
        search.target = NSApp.delegate
        menu.addItem(search)
        menu.addItem(.separator())

        // Navigate
        let navItem = NSMenuItem(title: "Navigate", action: nil, keyEquivalent: "")
        let navMenu = NSMenu()
        navMenu.addItem(actionItem("Reload", #selector(reloadAction)))
        navMenu.addItem(actionItem("Go to Top", #selector(goToTopAction)))
        navMenu.addItem(actionItem("Back", #selector(backAction)))
        navMenu.addItem(actionItem("Forward", #selector(forwardAction)))
        navMenu.addItem(actionItem("Scroll Up", #selector(scrollUpAction)))
        navMenu.addItem(actionItem("Scroll Down", #selector(scrollDownAction)))
        navItem.submenu = navMenu
        menu.addItem(navItem)

        // Links (rempli dynamiquement à l'ouverture)
        let linksItem = NSMenuItem(title: "Links", action: nil, keyEquivalent: "")
        linksItem.submenu = NSMenu(title: "Links")
        linksItem.submenu?.delegate = self
        linksItem.submenu?.identifier = NSUserInterfaceItemIdentifier("links")
        menu.addItem(linksItem)
        menu.addItem(.separator())

        // Options (même esprit que les applis normales)
        let optItem = NSMenuItem(title: "Options", action: nil, keyEquivalent: "")
        let optMenu = NSMenu()
        optMenu.addItem(actionItem("Garder dans le Dock", #selector(keepInDockAction)))
        optMenu.addItem(actionItem("Ouvrir avec la session", #selector(openAtLoginAction)))
        optMenu.addItem(.separator())
        optMenu.addItem(actionItem("Afficher dans le Finder", #selector(showInFinderAction)))
        optItem.submenu = optMenu
        menu.addItem(optItem)
        menu.addItem(.separator())

        // Standard
        menu.addItem(withTitle: "Show All Windows", action: nil, keyEquivalent: "")
        menu.addItem(withTitle: "Hide", action: nil, keyEquivalent: "")
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")

        return menu
    }

    private func actionItem(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    // MARK: - Actions

    @objc private func reloadAction() { browser?.reload() }
    @objc private func goToTopAction() { browser?.goToTop() }
    @objc private func backAction() { browser?.goBack() }
    @objc private func forwardAction() { browser?.goForward() }
    @objc private func scrollUpAction() { browser?.scrollUp() }
    @objc private func scrollDownAction() { browser?.scrollDown() }

    @objc private func keepInDockAction() { OptionsHelper.toggleKeepInDock() }
    @objc private func openAtLoginAction() { OptionsHelper.toggleOpenAtLogin() }
    @objc private func showInFinderAction() { OptionsHelper.showInFinder() }

    // MARK: - NSMenuDelegate : liens visibles

    func menuWillOpen(_ menu: NSMenu) {
        guard menu.identifier?.rawValue == "links", let browser else { return }
        MenuBuilder.populateLinks(menu, browser: browser)
    }

    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {}
}

// MARK: - Fabrique du sous-menu Links à l'ouverture

extension MenuBuilder {
    /// À appeler depuis le menu parent quand "Links" est survolé.
    static func populateLinks(_ submenu: NSMenu, browser: BrowserController) {
        submenu.removeAllItems()
        browser.visibleLinks { links in
            if links.isEmpty {
                let empty = NSMenuItem(title: "Aucun lien visible", action: nil, keyEquivalent: "")
                empty.isEnabled = false
                submenu.addItem(empty)
                return
            }
            for link in links {
                let item = NSMenuItem(title: link.title,
                                      action: #selector(LinkTarget.openLink(_:)),
                                      keyEquivalent: "")
                item.representedObject = link.href
                item.target = LinkTarget.shared
                submenu.addItem(item)
            }
        }
    }
}

/// Petit relais pour les clics sur les liens (évite d'exposer BrowserController au menu)
final class LinkTarget: NSObject {
    static let shared = LinkTarget()
    weak var browser: BrowserController?

    @objc func openLink(_ sender: NSMenuItem) {
        guard let href = sender.representedObject as? String else { return }
        browser?.open(href: href)
    }
}
