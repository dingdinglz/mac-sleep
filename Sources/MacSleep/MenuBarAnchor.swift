import AppKit

/// Snapshot the menu item in global AppKit points, before activating the app.
/// A full-screen Space may park the status item's proxy *above* its display.
/// Its horizontal center is still useful, but that offscreen Y is not.
enum MenuBarPlacement {
    typealias Display = (frame: CGRect, visibleFrame: CGRect)

    static func point(for button: CGRect, click: CGPoint? = nil, screens: [Display]) -> CGPoint? {
        guard !button.isEmpty else { return nil }
        func top(_ screen: Display) -> CGFloat {
            min(screen.visibleFrame.maxY, screen.frame.maxY - button.height)
        }

        // A click on another display can arrive before the proxy switches to it.
        // Only use the pointer for an actual click in that display's menu strip.
        if let click,
            let screen = screens.first(where: {
                $0.frame.contains(click) && click.y >= top($0)
            })
        {
            let x = abs(button.midX - click.x) <= button.width / 2 ? button.midX : click.x
            return CGPoint(x: x, y: top(screen))
        }

        // On launch or Finder reopen there may be no mouse event. Reject
        // provisional layout frames instead of opening at the desktop origin.
        guard
            let screen = screens.first(where: {
                $0.frame.minX <= button.midX && button.midX < $0.frame.maxX
                    && abs(button.maxY - $0.frame.maxY) <= max(96, 3 * button.height)
            })
        else { return nil }
        return CGPoint(x: button.midX, y: top(screen))
    }
}

/// NSPopover tracks its positioning view on every resize. Anchor it to a
/// stationary, click-through point for this presentation. AppKit continues
/// to manage focus, dismissal and placement near screen edges.
@MainActor
final class MenuBarAnchor: NSObject, NSPopoverDelegate {
    private let window = NSPanel(
        contentRect: NSRect(x: 0, y: 0, width: 2, height: 1),
        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)

    override init() {
        super.init()
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.animationBehavior = .none
        window.level = .statusBar
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        window.setAccessibilityElement(false)
    }

    func show(_ popover: NSPopover, at point: NSPoint) {
        guard let anchor = window.contentView, !popover.isShown else { return }
        window.setFrameOrigin(NSPoint(x: point.x - window.frame.width / 2, y: point.y - window.frame.height))
        window.orderFront(nil)
        popover.delegate = self
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
        if !popover.isShown { window.orderOut(nil) }
    }

    func popoverDidClose(_ notification: Notification) {
        window.orderOut(nil)
    }
}
