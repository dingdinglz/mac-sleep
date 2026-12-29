import AppKit
import SwiftUI

/// Vector source for the macOS icon, rasterized independently at each size.
private struct Daybreak: View {
    let compact: Bool
    private let face = RoundedRectangle(cornerRadius: 189, style: .continuous)

    var body: some View {
        ZStack {
            face.fill(.black.opacity(0.24)).blur(radius: 20).offset(y: 15)
            Canvas { ctx, _ in
                let box = Path(CGRect(x: 0, y: 0, width: 824, height: 824))
                let middle = CGPoint(x: 412, y: 423)
                let sky = Gradient(stops: [
                    .init(color: Color(hex: 0x263572), location: 0),
                    .init(color: Color(hex: 0x6369bd), location: 0.31),
                    .init(color: Color(hex: 0xef8e82), location: 0.61),
                    .init(color: Color(hex: 0xffc179), location: 0.68),
                    .init(color: Color(hex: 0x5055a2), location: 1),
                ])
                ctx.fill(box, with: .linearGradient(sky, startPoint: .zero, endPoint: CGPoint(x: 0, y: 824)))
                ctx.fill(
                    box,
                    with: .radialGradient(
                        Gradient(colors: [Color(hex: 0xffb154), Color(hex: 0xffaf65).opacity(0.46), .clear]),
                        center: middle, startRadius: 84, endRadius: 355))
                if !compact {
                    for (x, y, radius) in [(138.0, 166.0, 17.0), (676, 210, 11), (587, 105, 9), (206, 91, 6)] {
                        var star = Path()
                        star.move(to: CGPoint(x: x, y: y - radius * 1.5))
                        for (dx, dy) in [
                            (0.26, -0.26), (1, 0), (0.26, 0.26), (0, 1.5),
                            (-0.26, 0.26), (-1, 0), (-0.26, -0.26),
                        ] {
                            star.addLine(to: CGPoint(x: x + dx * radius, y: y + dy * radius))
                        }
                        star.closeSubpath()
                        ctx.fill(star, with: .color(.white.opacity(0.8)))
                    }
                }
                let ivory = Color(hex: 0xfff7cb)
                for i in -3...3 {
                    let theta = Double(i) * .pi / 7.5
                    func end(_ r: Double) -> CGPoint {
                        CGPoint(x: 412 + r * sin(theta), y: 423 - r * cos(theta))
                    }
                    var ray = Path()
                    ray.move(to: end(243))
                    ray.addLine(to: end(296))
                    ctx.stroke(
                        ray, with: .color(ivory),
                        style: StrokeStyle(lineWidth: compact ? 37 : 28, lineCap: .round))
                }
                let disk = Path(ellipseIn: CGRect(x: 229, y: 240, width: 366, height: 366))
                ctx.fill(
                    disk,
                    with: .linearGradient(
                        Gradient(colors: [Color.white, ivory, Color(hex: 0xffcc6c)]),
                        startPoint: CGPoint(x: 412, y: 260),
                        endPoint: CGPoint(x: 412, y: 546)))
                // Two silhouettes overlap at the waterline.
                var mountains = Path()
                mountains.move(to: CGPoint(x: 0, y: 364))
                mountains.addQuadCurve(to: CGPoint(x: 346, y: 481), control: CGPoint(x: 171, y: 383))
                mountains.addQuadCurve(to: CGPoint(x: 553, y: 439), control: CGPoint(x: 463, y: 497))
                mountains.addQuadCurve(to: CGPoint(x: 824, y: 343), control: CGPoint(x: 674, y: 354))
                mountains.addLine(to: CGPoint(x: 824, y: 824))
                mountains.addLine(to: CGPoint(x: 0, y: 824))
                mountains.closeSubpath()
                ctx.fill(mountains, with: .color(Color(hex: 0x574583)))
                var near = Path()
                near.move(to: CGPoint(x: 0, y: 402))
                near.addCurve(
                    to: CGPoint(x: 420, y: 493), control1: CGPoint(x: 187, y: 378),
                    control2: CGPoint(x: 270, y: 486))
                near.addCurve(
                    to: CGPoint(x: 824, y: 406), control1: CGPoint(x: 591, y: 507),
                    control2: CGPoint(x: 645, y: 437))
                near.addLine(to: CGPoint(x: 824, y: 824))
                near.addLine(to: CGPoint(x: 0, y: 824))
                near.closeSubpath()
                ctx.fill(
                    near,
                    with: .linearGradient(
                        Gradient(colors: [Color(hex: 0x343578), Color(hex: 0x141e4c)]),
                        startPoint: CGPoint(x: 0, y: 405), endPoint: CGPoint(x: 0, y: 824)))
                for (i, width) in [381.0, 242, 117].enumerated() {
                    let h = compact ? 38.0 : 29
                    let rect = CGRect(x: 412 - width / 2, y: 529 + CGFloat(i) * 68, width: width, height: h)
                    ctx.fill(
                        Path(roundedRect: rect, cornerRadius: h / 2),
                        with: .color(i == 0 ? ivory : Color(hex: i == 1 ? 0xffc98e : 0xffa383)))
                }
            }
            .clipShape(face)
            face.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(0.42), .white.opacity(0.02), .white.opacity(0.19)],
                    startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 6)
        }
        .frame(width: 824, height: 824)
        .frame(width: 1024, height: 1024)
    }
}

extension Color {
    fileprivate init(hex: UInt32) {
        self.init(
            .sRGB, red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255,
            blue: Double(hex & 255) / 255, opacity: 1)
    }
}

@main
struct ExportIcon {
    @MainActor static func main() throws {
        let folder = URL(fileURLWithPath: ".build/AppIcon.iconset", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for points in [16, 32, 128, 256, 512] {
            for density in [1, 2] {
                let renderer = ImageRenderer(content: Daybreak(compact: points < 64))
                renderer.scale = CGFloat(points * density) / 1024
                let suffix = density == 2 ? "@2x" : ""
                let name = "icon_\(points)x\(points)\(suffix).png"
                guard let cg = renderer.cgImage,
                    let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
                else { throw CocoaError(.fileWriteUnknown) }
                try png.write(to: folder.appendingPathComponent(name), options: .atomic)
            }
        }
    }
}
