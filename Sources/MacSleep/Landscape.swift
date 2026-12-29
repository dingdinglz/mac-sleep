import SwiftUI

extension Color {
    init(rgb value: UInt32) {
        self.init(
            .sRGB, red: Double(value >> 16 & 255) / 255,
            green: Double(value >> 8 & 255) / 255,
            blue: Double(value & 255) / 255, opacity: 1)
    }
}

/// Original artwork drawn in points. All details stay sharp on Retina displays.
struct Landscape: View {
    let daylight: Bool

    var body: some View {
        Canvas { canvas, size in
            canvas.scaleBy(x: size.width / 360, y: size.height / 164)
            let painting = AlpineLake(daylight: daylight)
            painting.draw(in: &canvas)
        }
        .accessibilityHidden(true)
    }
}

private struct AlpineLake {
    let daylight: Bool

    private func color(_ night: UInt32, _ day: UInt32) -> Color {
        Color(rgb: daylight ? day : night)
    }

    func draw(in ctx: inout GraphicsContext) {
        let bounds = Path(CGRect(x: 0, y: 0, width: 360, height: 164))
        let sky = [
            color(0x172449, 0xffbe92), color(0x344d8e, 0xffdaa2),
            color(0x938bc5, 0xffecb1), color(0xefbbd3, 0xffc5a0),
        ]
        ctx.fill(
            bounds,
            with: .linearGradient(
                Gradient(colors: sky), startPoint: .zero,
                endPoint: CGPoint(x: 0, y: 147)))
        let center = CGPoint(x: 263, y: 62)
        let glow = color(0x9edcff, 0xfffdd8)
        ctx.fill(
            bounds,
            with: .radialGradient(
                Gradient(colors: [glow.opacity(0.67), glow.opacity(0.16), .clear]),
                center: center, startRadius: 1, endRadius: 118))
        if daylight {
            sun(in: &ctx, center: center)
        } else {
            moon(in: &ctx, center: center)
        }

        // Distant mountains, thin snow caps, and the lake horizon.
        ctx.fill(
            polygon([
                (-1, 112), (33, 106), (51, 111), (78, 101), (113, 110), (149, 99),
                (176, 104), (213, 80), (244, 103), (265, 99), (279, 102), (312, 76),
                (322, 84), (334, 80), (362, 94), (362, 129), (-1, 129),
            ]),
            with: .color(color(0x767cb6, 0xf2a281)))
        ctx.fill(
            polygon([(192, 94), (213, 80), (233, 95), (216, 89), (213, 92), (208, 87)]),
            with: .color(color(0xc4c7ea, 0xffedc8).opacity(0.78)))
        ctx.fill(
            polygon([
                (290, 94), (312, 76), (322, 84), (334, 80), (343, 85),
                (331, 84), (321, 89), (310, 82), (306, 88), (302, 87),
            ]),
            with: .color(color(0xccceeb, 0xffefc4).opacity(0.8)))
        ctx.fill(
            polygon([
                (0, 102), (26, 105), (54, 101), (89, 111), (130, 106), (149, 113),
                (191, 105), (208, 108), (234, 98), (262, 110), (303, 94), (326, 97),
                (360, 88), (360, 128), (0, 128),
            ]),
            with: .color(color(0x525c9f, 0xd47a72)))

        let lake = Path(CGRect(x: 0, y: 122, width: 360, height: 42))
        ctx.fill(
            lake,
            with: .linearGradient(
                Gradient(colors: [
                    color(0xada5df, 0xffd393),
                    color(0x4a69a8, 0xf19778),
                    color(0x324782, 0xc76d6a),
                ]),
                startPoint: CGPoint(x: 0, y: 122), endPoint: CGPoint(x: 0, y: 164)))
        for i in 0..<58 {
            let x = CGFloat((i * 79 + 33) % 361)
            let y = CGFloat((i * 37 + 13) % 42) + 122
            let width = CGFloat((i * 23) % 34) + 3
            let ink = i.isMultiple(of: 3) ? Color.white : color(0x202c6a, 0xab5256)
            ctx.fill(Path(CGRect(x: x, y: y, width: width, height: 0.6)), with: .color(ink.opacity(0.25)))
        }
        for i in 0..<17 {
            let width = CGFloat((i * 11 + 4) % 21) + 4
            let drift = CGFloat((i * 19) % 13) - 6
            let position = CGRect(
                x: center.x - width / 2 + drift, y: 122.5 + CGFloat(i) * 2.35,
                width: width, height: i % 3 == 2 ? 1.1 : 0.65)
            ctx.fill(
                Path(roundedRect: position, cornerRadius: 1),
                with: .color(color(0xe4f3ff, 0xffffd8).opacity(0.87 - Double(i) * 0.033)))
        }
        let farBank = color(0x353f81, 0xa45362)
        ctx.fill(
            polygon([
                (0, 102), (36, 99), (76, 112), (100, 110), (151, 121),
                (216, 124), (160, 127), (0, 128),
            ]), with: .color(farBank))
        ctx.fill(
            polygon([(241, 123), (285, 117), (320, 104), (360, 94), (360, 128), (275, 125)]),
            with: .color(farBank))
        for index in 0..<55 {
            let x = CGFloat(index * 3)
            let h = CGFloat((index * 7) % 9 + 3)
            pine(&ctx, x: x, y: 109 + x * 0.105, height: h, ink: farBank)
            if index < 25 { pine(&ctx, x: 360 - x, y: 104 + x * 0.218, height: h + 3, ink: farBank) }
        }

        let shore = color(0x1b2a59, 0x693d57)
        ctx.fill(
            polygon([
                (0, 115), (37, 119), (63, 117), (100, 123), (133, 135),
                (168, 139), (112, 141), (0, 151),
            ]), with: .color(shore))
        ctx.fill(polygon([(305, 132), (325, 126), (360, 116), (360, 135)]), with: .color(shore))
        for i in 0..<29 {
            let x = CGFloat(i * 4)
            pine(&ctx, x: x, y: 123 + x * 0.08, height: CGFloat((i * 13) % 14 + 5), ink: shore)
        }
        cabin(&ctx, x: 98, y: 130, ink: shore)
        let front = color(0x0e1c40, 0x392c47)
        ctx.fill(polygon([(0, 130), (48, 135), (83, 147), (125, 152), (162, 166), (0, 166)]), with: .color(front))
        ctx.fill(polygon([(247, 165), (304, 152), (331, 139), (360, 131), (360, 165)]), with: .color(front))
        for (x, y, h) in [
            (4, 143, 59), (21, 138, 34), (35, 140, 49), (51, 142, 26),
            (64, 148, 31), (84, 154, 26), (119, 157, 14), (134, 162, 12),
            (291, 160, 13), (307, 156, 26), (318, 151, 17),
            (332, 147, 41), (347, 143, 60), (356, 141, 38),
        ] {
            pine(&ctx, x: CGFloat(x), y: CGFloat(y), height: CGFloat(h), ink: front)
        }
    }

    private func moon(in ctx: inout GraphicsContext, center: CGPoint) {
        for i in 0..<57 {
            let x = CGFloat((i * 97 + 21) % 356)
            let y = CGFloat((i * 43 + 7) % 102)
            if x < 172 && y > 9 { continue }
            if hypot(x - center.x, y - center.y) < 32 || (x > 307 && y < 40) { continue }
            let r = i % 5 == 0 ? 1.0 : 0.62
            ctx.fill(
                Path(ellipseIn: CGRect(x: x, y: y, width: 2 * r, height: 2 * r)),
                with: .color(.white.opacity(0.38 + Double(i % 4) * 0.16)))
        }
        for (x, y, r) in [(195.0, 35.0, 3.6), (231, 18, 2.3), (300, 48, 2.7), (174, 83, 2.0)] {
            ctx.fill(
                polygon([
                    (x - r, y), (x - r * 0.22, y - r * 0.22), (x, y - r * 1.4), (x + r * 0.22, y - r * 0.22),
                    (x + r, y), (x + r * 0.22, y + r * 0.22), (x, y + r * 1.4), (x - r * 0.22, y + r * 0.22),
                ]),
                with: .color(Color(rgb: 0xfff7ce)))
        }
        let tail = polygon([(243, 25), (210, 45), (209, 47)])
        ctx.fill(
            tail,
            with: .linearGradient(
                Gradient(colors: [.white.opacity(0.8), .clear]),
                startPoint: CGPoint(x: 210, y: 46), endPoint: CGPoint(x: 243, y: 25)))
        var crescent = Path()
        crescent.addArc(
            center: center, radius: 22, startAngle: .degrees(284), endAngle: .degrees(12),
            clockwise: true)
        crescent.addCurve(
            to: CGPoint(x: center.x + 5.32, y: center.y - 21.35),
            control1: CGPoint(x: center.x + 5, y: center.y + 9),
            control2: CGPoint(x: center.x - 3, y: center.y - 12))
        ctx.fill(crescent, with: .color(Color(rgb: 0xfff8db)))
    }

    private func sun(in ctx: inout GraphicsContext, center: CGPoint) {
        for (radius, alpha) in [(40.0, 0.13), (32.0, 0.23), (24.0, 1.0)] {
            let sun = Path(
                ellipseIn: CGRect(
                    x: center.x - radius, y: center.y - radius,
                    width: radius * 2, height: radius * 2))
            ctx.fill(sun, with: .color(Color(rgb: 0xfffee0).opacity(alpha)))
        }
        for (x, y, width) in [(143, 27, 46), (178, 24, 26), (289, 58, 72), (305, 54, 27), (209, 74, 53)] {
            let streak = CGRect(x: x, y: y, width: width, height: 2)
            ctx.fill(Path(roundedRect: streak, cornerRadius: 1), with: .color(.white.opacity(0.45)))
        }
        for (x, y, scale) in [(180.0, 51.0, 1.0), (194, 42, 0.72), (201, 58, 0.56)] {
            var bird = Path()
            bird.move(to: CGPoint(x: x - 8 * scale, y: y - 2 * scale))
            bird.addQuadCurve(to: CGPoint(x: x, y: y + 2 * scale), control: CGPoint(x: x - 3 * scale, y: y - 2 * scale))
            bird.addQuadCurve(
                to: CGPoint(x: x + 7 * scale, y: y - 3 * scale),
                control: CGPoint(x: x + 2 * scale, y: y - 2 * scale))
            ctx.stroke(
                bird, with: .color(Color(rgb: 0x774552)), style: StrokeStyle(lineWidth: 1.4 * scale, lineCap: .round))
        }
    }

    private func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
        var path = Path()
        for (index, pair) in points.enumerated() {
            let point = CGPoint(x: pair.0, y: pair.1)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }

    private func pine(_ ctx: inout GraphicsContext, x: CGFloat, y: CGFloat, height h: CGFloat, ink: Color) {
        var shape = Path()
        shape.addRect(CGRect(x: x - h * 0.023, y: y - h * 0.38, width: h * 0.046, height: h * 0.40))
        for i in 0..<5 {
            let w = h * (0.084 + CGFloat(i) * 0.033)
            let baseline = y - h * (0.67 - CGFloat(i) * 0.136)
            shape.addPath(
                polygon([
                    (x, baseline - h * 0.34), (x - w * 0.61, baseline - h * 0.11),
                    (x - w, baseline), (x, baseline - h * 0.034), (x + w, baseline),
                    (x + w * 0.55, baseline - h * 0.11),
                ]))
        }
        ctx.fill(shape, with: .color(ink))
    }

    private func cabin(_ ctx: inout GraphicsContext, x: CGFloat, y: CGFloat, ink: Color) {
        ctx.fill(Path(CGRect(x: x, y: y - 8, width: 16, height: 11)), with: .color(ink))
        ctx.fill(
            polygon([
                (x - 3, y - 7), (x + 4, y - 14), (x + 12, y - 14),
                (x + 19, y - 7),
            ]), with: .color(ink))
        ctx.fill(Path(CGRect(x: x + 11, y: y - 16, width: 2, height: 5)), with: .color(ink))
        for dx in [2.0, 6, 12] {
            ctx.fill(
                Path(CGRect(x: x + dx, y: y - 5, width: 2.3, height: 3.3)),
                with: .color(Color(rgb: 0xffd483)))
        }
    }
}
