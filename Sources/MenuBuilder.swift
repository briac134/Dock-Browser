import Cocoa

/// Construit le menu contextuel (clic droit sur l'icône du Dock).
/// Le contenu du menu du Dock est construit à la demande depuis l’état courant du navigateur.
final class MenuBuilder: NSObject {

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

        // Links (construit immédiatement à partir du cache de liens visibles)
        let linksItem = NSMenuItem(title: "Links", action: nil, keyEquivalent: "")
        let linksMenu = NSMenu(title: "Links")
        Self.populateLinks(linksMenu, links: browser.cachedVisibleLinks)
        linksItem.submenu = linksMenu
        menu.addItem(linksItem)

        // Buttons (construit immédiatement à partir du cache des contrôles visibles)
        let buttonsItem = NSMenuItem(title: "Buttons", action: nil, keyEquivalent: "")
        let buttonsMenu = NSMenu(title: "Buttons")
        Self.populateButtons(buttonsMenu, buttons: browser.cachedVisibleButtons)
        buttonsItem.submenu = buttonsMenu
        menu.addItem(buttonsItem)

        // Text Fields (cached visible inputs and editable regions)
        let textFieldsItem = NSMenuItem(title: "Text Fields", action: nil, keyEquivalent: "")
        let textFieldsMenu = NSMenu(title: "Text Fields")
        Self.populateTextFields(textFieldsMenu, fields: browser.cachedVisibleTextFields)
        textFieldsItem.submenu = textFieldsMenu
        menu.addItem(textFieldsItem)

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

    /// Populate synchronously; Dock menus cannot wait for WebKit's JS callback.
    private static func populateLinks(_ submenu: NSMenu,
                                      links: [(title: String, href: String)]) {
        if links.isEmpty {
            let empty = NSMenuItem(title: "No links", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            submenu.addItem(empty)
            return
        }
        for link in links {
            guard let url = URL(string: link.href) else { continue }
            let item = NSMenuItem(title: link.title,
                                  action: #selector(LinkTarget.openLink(_:)),
                                  keyEquivalent: "")
            item.representedObject = url
            item.target = LinkTarget.shared
            submenu.addItem(item)
        }
    }

    private static func populateButtons(_ submenu: NSMenu,
                                        buttons: [(title: String, index: Int)]) {
        if buttons.isEmpty {
            let empty = NSMenuItem(title: "No buttons", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            submenu.addItem(empty)
            return
        }
        for button in buttons {
            let item = NSMenuItem(title: button.title,
                                  action: #selector(ButtonTarget.clickButton(_:)),
                                  keyEquivalent: "")
            item.representedObject = button.index
            item.target = ButtonTarget.shared
            submenu.addItem(item)
        }
    }

    private static func populateTextFields(_ submenu: NSMenu,
                                           fields: [(title: String, index: Int)]) {
        if fields.isEmpty {
            let empty = NSMenuItem(title: "No text fields", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            submenu.addItem(empty)
            return
        }
        for field in fields {
            let item = NSMenuItem(title: field.title,
                                  action: #selector(TextFieldTarget.enterText(_:)),
                                  keyEquivalent: "")
            item.representedObject = field.index
            item.target = TextFieldTarget.shared
            submenu.addItem(item)
        }
    }
}

/// Petit relais pour les clics sur les liens (évite d'exposer BrowserController au menu)
final class LinkTarget: NSObject {
    static let shared = LinkTarget()
    weak var browser: BrowserController?

    @objc func openLink(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        browser?.open(url: url)
    }
}

/// Relays cached Dock-menu button selections back to the current WKWebView.
final class ButtonTarget: NSObject {
    static let shared = ButtonTarget()
    weak var browser: BrowserController?

    @objc func clickButton(_ sender: NSMenuItem) {
        guard let index = sender.representedObject as? Int else { return }
        browser?.clickVisibleButton(index: index)
    }
}


/// Opens the compact text-entry panel for a selected cached DOM field.
final class TextFieldTarget: NSObject {
    static let shared = TextFieldTarget()
    weak var browser: BrowserController?

    @objc func enterText(_ sender: NSMenuItem) {
        guard let index = sender.representedObject as? Int else { return }
        TextEntryPanel.shared.present { [weak self] text in
            self?.browser?.setVisibleTextField(index: index, value: text)
        }
    }
}
