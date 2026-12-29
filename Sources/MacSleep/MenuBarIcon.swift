import AppKit

enum MenuBarIcon: String, CaseIterable {
    case normal = "moon.stars"
    case awake = "sun.max.fill"
    case partial = "sun.haze.fill"
    case warning = "exclamationmark.triangle"

    /// The status item may clip SF Symbols to their typographic alignment
    /// rect, losing stars and rays above or below the text line. Give every
    /// state a full, square template image with a transparent safety margin.
    func image(label: String) -> NSImage? {
        guard
            let symbol = NSImage(systemSymbolName: rawValue, accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 15, weight: .medium))
        else { return nil }
        let image = NSImage(size: NSSize(width: 20, height: 20), flipped: false) { bounds in
            let inner = bounds.insetBy(dx: 1, dy: 1)
            let scale = min(inner.width / symbol.size.width, inner.height / symbol.size.height, 1)
            let width = symbol.size.width * scale
            let height = symbol.size.height * scale
            let rect = NSRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
            symbol.draw(in: rect)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = label
        return image
    }
}
