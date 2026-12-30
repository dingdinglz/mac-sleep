#if DEBUG
import AppKit
import SleepCore
import SwiftUI

/// Generate deterministic previews from the very same SwiftUI hierarchy the
/// menu bar displays. Never consult or change the running Mac's configuration.
@MainActor
enum Artwork {
    static func render() throws {
        let folder = URL(fileURLWithPath: "outputs/Previews", isDirectory: true)
        for language in AppLanguage.allCases {
            let destination = language == .simplifiedChinese ? folder : folder.appendingPathComponent(language.rawValue)
            try render(in: language, to: destination)
        }
    }

    private static func render(in language: AppLanguage, to folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let normal = PowerSettings(sleepDisabled: false, screenSaverSeconds: 600, batteryMinutes: 5, adapterMinutes: 15)
        let saved = RestorePoint(normal)
        let home = Status(live: normal, restore: nil, authorized: true)
        let awake = Status(live: normal.awake, restore: saved, authorized: true)
        let external = Status(live: normal.awake, restore: nil, authorized: true, lastScreenSaverDelay: 300)
        let denied = Status(live: normal, restore: nil, authorized: false)
        let recovery = Status(live: normal, restore: saved, authorized: true)

        for (name, status) in [
            ("Normal", home), ("Awake", awake), ("External", external),
            ("Review", external), ("Recovery", recovery), ("Locked", denied), ("Backup", awake),
        ] {
            let model = PanelModel(controller: .demonstration(), initial: status, defaults: nil)
            model.selectLanguage(language)
            if name == "Review" { model.mainAction() }
            if name == "Backup" { model.toggleSavedValues() }
            for mode in [ColorScheme.light, .dark] {
                let view = SleepPanel(model: model)
                    .environment(\.colorScheme, mode)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                let suffix = mode == .light ? "" : "-Dark"
                let url = folder.appendingPathComponent(name + suffix + ".png")
                if name == "Review" {
                    // ImageRenderer substitutes a warning glyph for AppKit-backed menus.
                    try hostedPNG(view, scheme: mode, at: url)
                } else {
                    try png(view, scale: 2, at: url)
                }
            }
        }
    }

    static func hostedPNG<V: View>(_ content: V, scheme: ColorScheme, at url: URL) throws {
        let view = NSHostingView(rootView: content)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: view.fittingSize),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            throw SleepError("Couldn’t create a bitmap for the panel.")
        }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try bitmap.representation(using: .png, properties: [:])?.write(to: url, options: .atomic)
    }

    static func png<V: View>(_ view: V, scale: CGFloat, at url: URL) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = scale
        guard let image = renderer.cgImage,
            let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else {
            throw SleepError("Couldn’t render \(url.lastPathComponent)")
        }
        try data.write(to: url, options: .atomic)
    }
}
#endif
