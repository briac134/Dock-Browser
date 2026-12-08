import Cocoa

/// Draws the current page snapshot edge-to-edge in the Dock tile.
private final class DockSnapshotView: NSView {
    var image: NSImage? {
        didSet { needsDisplay = true }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let image = image else { return }
        let bounds = self.bounds
        guard bounds.width > 0, bounds.height > 0, image.size.width > 0, image.size.height > 0 else { return }

        // Keep the tile transparent outside a macOS-style rounded icon silhouette.
        // A radius near 22% of the side follows the familiar app-icon profile.
        NSGraphicsContext.current?.cgContext.clear(bounds)
        let cornerRadius = min(bounds.width, bounds.height) * 0.22
        NSBezierPath(roundedRect: bounds, xRadius: cornerRadius, yRadius: cornerRadius).addClip()

        // Crop the source to the tile's aspect ratio, then fill every point of the tile.
        let tileAspect = bounds.width / bounds.height
        let imageAspect = image.size.width / image.size.height
        var sourceRect = NSRect(origin: .zero, size: image.size)
        if imageAspect > tileAspect {
            let cropWidth = image.size.height * tileAspect
            sourceRect.origin.x = (image.size.width - cropWidth) / 2
            sourceRect.size.width = cropWidth
        } else if imageAspect < tileAspect {
            let cropHeight = image.size.width / tileAspect
            sourceRect.origin.y = (image.size.height - cropHeight) / 2
            sourceRect.size.height = cropHeight
        }
        image.draw(in: bounds,
                   from: sourceRect,
                   operation: .copy,
                   fraction: 1.0,
                   respectFlipped: true,
                   hints: nil)
    }
}

/// Gère l'affichage de l'icône dans le Dock : miniature de la page courante,
/// ou icône de l'app quand elle est fermée (restaurée à la sortie).
final class DockTileManager {

    private let imageView = DockSnapshotView(frame: .zero)

    func update(snapshot: NSImage, title: String) {
        let apply = { [weak self] in
            guard let self = self else { return }
            let size = NSApp.dockTile.size
            self.imageView.frame = NSRect(origin: .zero, size: size)
            self.imageView.image = snapshot
            NSApp.dockTile.contentView = self.imageView
            NSApp.dockTile.display()
        }
        if Thread.isMainThread {
            apply()
        } else {
            DispatchQueue.main.async(execute: apply)
        }
    }

    func updateTitle(_ title: String) {
        // Le Dock n'affiche pas de titre, on garde l'info pour le menu
    }

    func restoreAppIcon() {
        NSApp.dockTile.contentView = nil
        NSApp.dockTile.display()
    }
}
