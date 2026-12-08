import Cocoa

/// Petite fenêtre "Search the Web…" : un champ, Entrée pour valider.
final class AddressPanel: NSObject, NSTextFieldDelegate {

    static let shared = AddressPanel()

    private var panel: NSPanel?
    private var field: NSTextField?
    private var completion: ((String) -> Void)?

    func present(completion: @escaping (String) -> Void) {
        self.completion = completion

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 64),
            styleMask: [.titled, .closable, .hudWindow, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        panel.title = "Search the Web"
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.center()

        let field = NSTextField(frame: NSRect(x: 16, y: 18, width: 388, height: 28))
        field.placeholderString = "Adresse ou recherche…"
        field.delegate = self
        field.target = self
        field.action = #selector(submit)
        field.bezelStyle = .roundedBezel
        panel.contentView?.addSubview(field)

        self.panel = panel
        self.field = field

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(field)
    }

    @objc private func submit() {
        let text = field?.stringValue ?? ""
        close()
        completion?(text)
    }

    private func close() {
        panel?.orderOut(nil)
        panel = nil
        field = nil
    }
}
