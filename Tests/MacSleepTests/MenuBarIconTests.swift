import AppKit
import Testing

@testable import MacSleep

@MainActor
struct MenuBarIconTests {
    @Test(arguments: MenuBarIcon.allCases)
    func statusItemUsesTheEntireCanvas(_ icon: MenuBarIcon) throws {
        let image = try #require(icon.image(label: "长明"))
        #expect(image.isTemplate)
        #expect(image.accessibilityDescription == "长明")
        #expect(image.size == NSSize(width: 20, height: 20))
        #expect(image.alignmentRect == NSRect(origin: .zero, size: image.size))
    }

    @Test(arguments: MenuBarIcon.allCases, [1, 2])
    func inkFitsInsideTemplate(_ icon: MenuBarIcon, scale: Int) throws {
        let image = try #require(icon.image(label: "长明"))
        let side = Int(image.size.width) * scale
        let bitmap = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.size = image.size
        let context = try #require(NSGraphicsContext(bitmapImageRep: bitmap))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.cgContext.clear(image.alignmentRect)
        image.draw(in: image.alignmentRect)
        NSGraphicsContext.restoreGraphicsState()

        var ink = CGRect.null
        for y in 0..<side {
            for x in 0..<side where (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.04 {
                ink = ink.union(CGRect(x: x, y: y, width: 1, height: 1))
            }
        }
        // At least one transparent point around the ink, with both the moon
        // and sun still extending past the old 10.5 pt typographic line.
        let inset = CGFloat(scale)
        let canvas = CGRect(x: 0, y: 0, width: side, height: side)
        #expect(!ink.isNull && canvas.insetBy(dx: inset, dy: inset).contains(ink))
        #expect(ink.height >= 12 * inset && ink.width >= 12 * inset)
    }
}
