import Cocoa

/// Gère l'affichage de l'icône dans le Dock : miniature de la page courante,
/// ou icône de l'app quand elle est fermée (restaurée à la sortie).
final class DockTileManager {

    private let appIcon: NSImage?
    private let imageView: NSImageView

    init() {
        appIcon = NSApp.applicationIconImage
        imageView = NSImageView(frame: NSRect(x: 0, y: 0, width: 128, height: 128))
        imageView.imageScaling = .scaleProportionallyUpOrDown
        imageView.wantsLayer = true
        imageView.layer?.cornerRadius = 22
        imageView.layer?.masksToBounds = true
        imageView.layer?.borderWidth = 1
        imageView.layer?.borderColor = NSColor.white.withAlphaComponent(0.15).cgColor
    }

    func update(snapshot: NSImage, title: String) {
        imageView.image = snapshot
        NSApp.dockTile.contentView = imageView
        NSApp.dockTile.display()
    }

    func updateTitle(_ title: String) {
        // Le Dock n'affiche pas de titre, on garde l'info pour le menu
    }

    func restoreAppIcon() {
        NSApp.dockTile.contentView = nil
        NSApp.dockTile.display()
    }
}
