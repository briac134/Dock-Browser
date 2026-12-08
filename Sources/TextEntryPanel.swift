import Cocoa

/// Small value-entry panel styled consistently with the Search the Web panel.
final class TextEntryPanel: NSObject, NSTextFieldDelegate {

    static let shared = TextEntryPanel()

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
        panel.title = "Enter Text"
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.center()

        let field = NSTextField(frame: NSRect(x: 16, y: 18, width: 388, height: 28))
        field.placeholderString = "Text to enter…"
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

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard commandSelector == #selector(NSResponder.insertNewline(_:)) else { return false }
        submit()
        return true
    }

    private func close() {
        panel?.orderOut(nil)
        panel = nil
        field = nil
    }
}
