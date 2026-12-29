import Foundation
import Testing

@testable import MacSleep

struct MenuBarPlacementTests {
    private let laptop: MenuBarPlacement.Display = (
        CGRect(x: 0, y: 0, width: 1512, height: 982),
        CGRect(x: 0, y: 72, width: 1512, height: 877)
    )
    private let external = CGRect(x: -167, y: 982, width: 1920, height: 1080)
    private var screens: [MenuBarPlacement.Display] { [laptop, (external, external)] }

    @Test func hiddenFullScreenProxyMatchesVisiblePosition() {
        // Same status item, before and after the menu bar parked above the screen.
        let visible = CGRect(x: 845, y: 2032, width: 38, height: 30)
        let parked = visible.offsetBy(dx: 0, dy: 62)
        for bounds in [visible, parked] {
            let point = MenuBarPlacement.point(for: bounds, screens: screens)
            #expect(point == CGPoint(x: 864, y: 2032))
        }
    }

    @Test func clickOnAnotherDisplayOverridesStaleProxy() {
        let stale = CGRect(x: 654, y: 949, width: 38, height: 33)
        let point = MenuBarPlacement.point(for: stale, click: CGPoint(x: 972, y: 2042), screens: screens)
        #expect(point == CGPoint(x: 972, y: 2029))
    }

    @Test func useIconCenterAndStayBelowVisibleMenuBar() {
        let button = CGRect(x: 654, y: 952, width: 38, height: 30)
        let point = MenuBarPlacement.point(for: button, click: CGPoint(x: 660, y: 961), screens: screens)
        #expect(point == CGPoint(x: 673, y: 949))
    }

    @Test func unrelatedPointerDoesNotStealThePresentation() {
        let button = CGRect(x: 654, y: 949, width: 38, height: 33)
        let point = MenuBarPlacement.point(for: button, click: CGPoint(x: 902, y: 1400), screens: screens)
        #expect(point == CGPoint(x: 673, y: 949))
    }

    @Test func leftDisplayKeepsNegativeCoordinates() {
        let left = CGRect(x: -1920, y: -160, width: 1920, height: 1080)
        let button = CGRect(x: -450, y: 890, width: 38, height: 30)
        let point = MenuBarPlacement.point(for: button, screens: [laptop, (left, left)])
        #expect(point == CGPoint(x: -431, y: 890))
    }

    @Test func invalidFramesUseFallback() {
        #expect(MenuBarPlacement.point(for: .zero, screens: screens) == nil)
        let temporary = CGRect(x: 0, y: -30, width: 38, height: 30)
        #expect(MenuBarPlacement.point(for: temporary, screens: screens) == nil)
        let disconnected = CGRect(x: 845, y: 2094, width: 38, height: 30)
        #expect(MenuBarPlacement.point(for: disconnected, screens: [laptop]) == nil)
    }
}
