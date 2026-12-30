import AppKit
import ServiceManagement
import SleepCore
import SwiftUI

@main
@MainActor
struct MacSleepApp {
    static func main() {
        let args = CommandLine.arguments
        if args.contains("--diagnose") {
            do {
                print(String(decoding: try SleepController.diagnostics(), as: UTF8.self))
            } catch {
                FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
                exit(1)
            }
            return
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let model: PanelModel
        #if DEBUG
        if args.contains("--render") {
            do { try Artwork.render() } catch { fatalError("Couldn’t export previews: \(error)") }
            return
        }
        let demo =
            args.contains("--demo") || args.contains("--check-ui")
            || Bundle.main.bundleIdentifier == "io.github.dingdinglz.MacSleep.InterfaceCheck"
        model = demo ? PanelModel(controller: .demonstration(), demo: true, defaults: nil) : PanelModel()
        #else
        model = PanelModel()
        #endif
        let delegate = MenuBarDelegate(model: model)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class MenuBarDelegate: NSObject, NSApplicationDelegate {
    private var item: NSStatusItem!
    private let model: PanelModel
    private let popover = NSPopover()
    private var fallback: NSPanel?
    private let anchor = MenuBarAnchor()
    private var waitingForAuthorization = false
    private var quitApproved = false
    private var lastIcon: MenuBarIcon?
    #if DEBUG
    private var successfulPresentations = 0
    #endif

    init(model: PanelModel) {
        self.model = model
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let button = item.button
        button?.target = self
        button?.action = #selector(itemClicked(_:))
        button?.sendAction(on: [.leftMouseUp, .rightMouseUp])

        let hosting = NSHostingController(rootView: SleepPanel(model: model))
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting
        popover.behavior = .transient
        popover.animates = false
        model.changed = { [weak self] in self?.update() }
        model.quit = { NSApp.terminate(nil) }
        model.finishQuit = { [weak self] in
            self?.quitApproved = true
            NSApp.terminate(nil)
        }
        update()
        Task {
            // AppKit creates the status item with a zero-height window until
            // the system menu bar has laid it out, often several frames later.
            for _ in 0..<12 where menuPosition() == nil {
                try? await Task.sleep(for: .milliseconds(35))
            }
            present()
            model.start()
            #if DEBUG
            if CommandLine.arguments.contains("--check-ui") {
                await runInterfaceCheck()
            }
            #endif
        }
    }

    // LaunchServices sends a reopen event for a second Finder double-click.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard item != nil else { return true }
        showAndRefresh()
        return true
    }

    @objc private func itemClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            secondaryMenu(at: sender)
        } else if popover.isShown || fallback?.isVisible == true {
            hide()
        } else {
            let click = event?.type == .leftMouseUp ? NSEvent.mouseLocation : nil
            present(at: menuPosition(click: click))
            model.refresh()
        }
    }

    @objc private func showAndRefresh() {
        present()
        model.refresh()
    }

    private func menuPosition(click: NSPoint? = nil) -> NSPoint? {
        guard item.isVisible, let frame = item.button?.window?.frame else { return nil }
        return MenuBarPlacement.point(
            for: frame, click: click, screens: NSScreen.screens.map { ($0.frame, $0.visibleFrame) })
    }

    private func present(at position: NSPoint? = nil) {
        let point = position ?? menuPosition()
        NSApp.activate()
        if let point, !popover.isShown {
            fallback?.orderOut(nil)
            anchor.show(popover, at: point)
        }
        if popover.isShown {
            popover.contentViewController?.view.window?.makeKey()
        } else {
            // A hidden status item (or a full menu bar) must not make the
            // application unreachable when opened from Finder.
            if fallback == nil {
                let window = NSPanel(
                    contentRect: NSRect(x: 0, y: 0, width: 360, height: 430),
                    styleMask: [.titled, .closable, .utilityWindow],
                    backing: .buffered, defer: true)
                window.title = model.language[.appName]
                window.contentViewController = NSHostingController(rootView: SleepPanel(model: model))
                window.isReleasedWhenClosed = false
                window.hidesOnDeactivate = true
                window.center()
                fallback = window
            }
            fallback?.makeKeyAndOrderFront(nil)
        }
        #if DEBUG
        if (popover.isShown && popover.contentViewController?.view.window?.isVisible == true)
            || fallback?.isVisible == true
        {
            successfulPresentations += 1
        }
        #endif
    }

    private func hide() {
        popover.close()
        fallback?.orderOut(nil)
    }

    private func update() {
        let live = model.status?.live
        let language = model.language
        let description: AppLanguage.Key
        let icon: MenuBarIcon
        if model.status?.mode == .interrupted || model.error != nil && live == nil {
            description = .checkSettings
            icon = .warning
        } else if let live, live.sleepDisabled {
            description = live.isFullyAwake ? .modeAwake : .modePartial
            icon = live.isFullyAwake ? .awake : .partial
        } else {
            description = live == nil ? .modeReading : .modeNormal
            icon = .normal
        }
        let label = language.format(model.demo ? .demoStatusLabel : .statusLabel, language[description])
        if lastIcon != icon, let image = icon.image(label: label) {
            item.button?.image = image
            lastIcon = icon
        }
        if item.button?.toolTip != label {
            item.button?.toolTip = label
            item.button?.setAccessibilityLabel(label)
            item.button?.image?.accessibilityDescription = label
            fallback?.title = language[.appName]
        }

        let reopen = waitingForAuthorization && !model.isBusy
        waitingForAuthorization = model.work == .authorize
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let size = self.popover.contentViewController?.view.fittingSize, size != self.popover.contentSize {
                self.popover.contentSize = size
            }
            if let window = self.fallback, let view = window.contentViewController?.view {
                window.setContentSize(view.fittingSize)
            }
            if reopen { self.present() }
        }
    }

    private func secondaryMenu(at sender: NSStatusBarButton) {
        hide()
        makeMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.minY), in: sender)
    }

    private func makeMenu() -> NSMenu {
        let language = model.language
        let menu = NSMenu()
        let open = menu.addItem(withTitle: language[.menuOpen], action: #selector(showAndRefresh), keyEquivalent: "")
        open.target = self
        if !model.demo && Bundle.main.bundleURL.pathExtension == "app" {
            let login = menu.addItem(withTitle: language[.menuLogin], action: #selector(toggleLogin), keyEquivalent: "")
            login.target = self
            login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        }
        let languages = NSMenu(title: language[.menuLanguage])
        for choice in [nil] + AppLanguage.allCases.map(Optional.some) {
            let title = choice?[.languageName] ?? language[.languageSystem]
            let option = languages.addItem(withTitle: title, action: #selector(changeLanguage(_:)), keyEquivalent: "")
            option.target = self
            option.representedObject = choice
            option.state = model.languageOverride == choice ? .on : .off
        }
        let languageItem = menu.addItem(withTitle: languages.title, action: nil, keyEquivalent: "")
        languageItem.image = NSImage(systemSymbolName: "globe", accessibilityDescription: nil)
        languageItem.submenu = languages
        menu.addItem(.separator())
        menu.addItem(withTitle: language[.menuQuit], action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return menu
    }

    @objc private func changeLanguage(_ sender: NSMenuItem) {
        model.selectLanguage(sender.representedObject as? AppLanguage)
        present()
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems()
            default:
                try service.register()
                if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }
        } catch {
            let language = model.language
            let alert = NSAlert()
            alert.messageText = language[.loginError]
            alert.informativeText = language[.loginHelp] + "\n" + error.localizedDescription
            alert.addButton(withTitle: language[.ok])
            alert.runModal()
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if model.isBusy { return .terminateCancel }
        guard !quitApproved, let status = model.status, status.restore != nil else { return .terminateNow }
        hide()
        let language = model.language
        let alert = NSAlert()
        if status.authorized {
            alert.messageText = language[.quitRestoreTitle]
            alert.informativeText = language[.quitRestoreDetail]
            alert.addButton(withTitle: language[.quitRestore])
        } else {
            alert.messageText = language[.quitKeepTitle]
            alert.informativeText = language[.quitKeepDetail]
        }
        alert.addButton(withTitle: language[.quitKeep])
        alert.addButton(withTitle: language[.cancel]).keyEquivalent = "\u{1b}"
        NSApp.activate()
        let result = alert.runModal()
        if status.authorized && result == .alertFirstButtonReturn {
            present()
            model.restoreAndQuit()
            return .terminateCancel
        }
        if result == (status.authorized ? .alertSecondButtonReturn : .alertFirstButtonReturn) {
            return .terminateNow
        }
        present()
        return .terminateCancel
    }
}

#if DEBUG
extension MenuBarDelegate {
    /// Run within this debug application's own event loop. We only exercise
    /// the in-memory controller and this app's status item and popover.
    private func runInterfaceCheck() async {
        func check(_ success: Bool, line: Int = #line) {
            if !success {
                print("FAIL interface check at line", line)
                exit(1)
            }
        }
        check(model.demo)
        if let expected = UserDefaults.standard.string(forKey: "CheckLanguage") {
            check(model.language.rawValue == expected)
            check(
                Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String == model.language[.appName])
        }
        func settled() async {
            for _ in 0..<100 where model.isBusy {
                try? await Task.sleep(for: .milliseconds(20))
            }
            try? await Task.sleep(for: .milliseconds(150))
            check(!model.isBusy)
        }
        func checkLayout(_ name: String) {
            // Transient popovers can be dismissed by a click in a different
            // app. Opening is checked separately, before any second attempt.
            if !NSApp.isActive && !popover.isShown && fallback?.isVisible != true {
                print(name, "popover dismissed while inactive, reopening for layout")
                present()
            }
            let view = popover.isShown ? popover.contentViewController?.view : fallback?.contentViewController?.view
            guard let view, view.window?.isVisible == true else {
                print(
                    "No window at step", name, "active", NSApp.isActive, "shown", popover.isShown,
                    "content:", popover.contentSize, "fallback:", fallback?.frame as Any)
                exit(1)
            }
            let actual = view.bounds.size
            let expected = view.fittingSize
            print(name, actual, popover.isShown ? "popover" : "fallback", item.button?.toolTip ?? "-")
            if let frame = view.window?.frame {
                check(NSScreen.screens.contains(where: { $0.frame.intersection(frame).height >= actual.height }))
            }
            check(actual.width >= 359 && actual.height + 1 >= expected.height && actual.height > 360)
            guard let button = item.button, let image = button.image,
                let cellRect = button.cell?.imageRect(forBounds: button.bounds)
            else {
                print("FAIL missing menu bar icon")
                exit(1)
            }
            check(image.isTemplate && image.alignmentRect == NSRect(origin: .zero, size: image.size))
            check(button.bounds.contains(cellRect) && cellRect.size == image.size)
            check(lastIcon == (model.status?.live.sleepDisabled == true ? .awake : .normal))
            let mode = model.language[lastIcon == .awake ? .modeAwake : .modeNormal]
            let label = model.language.format(.demoStatusLabel, mode)
            check(button.toolTip == label && image.accessibilityDescription == label)
        }
        check(successfulPresentations > 0)
        await settled()
        checkLayout("launch")
        check(model.status?.mode == .unmanaged)
        item.button?.performClick(nil)
        await settled()
        check(!popover.isShown && fallback?.isVisible != true)
        let beforeClick = successfulPresentations
        item.button?.performClick(nil)
        check(successfulPresentations > beforeClick)
        await settled()
        checkLayout("menu click")
        hide()
        await settled()
        let beforeReopen = successfulPresentations
        if Bundle.main.bundleIdentifier == "io.github.dingdinglz.MacSleep.InterfaceCheck" {
            do {
                let instance = try await NSWorkspace.shared.openApplication(
                    at: Bundle.main.bundleURL, configuration: NSWorkspace.OpenConfiguration())
                check(instance.processIdentifier == ProcessInfo.processInfo.processIdentifier)
                print("PASS  LaunchServices returned the existing instance")
            } catch {
                print("FAIL  LaunchServices", error.localizedDescription)
                exit(1)
            }
        } else {
            _ = applicationShouldHandleReopen(NSApp, hasVisibleWindows: false)
        }
        for _ in 0..<100 where successfulPresentations == beforeReopen {
            try? await Task.sleep(for: .milliseconds(20))
        }
        check(successfulPresentations > beforeReopen)
        await settled()
        checkLayout("reopen")
        model.mainAction()
        await settled()
        checkLayout("manual review")
        check(model.draft?.screenSaverSeconds == 300)
        model.setTime(7, for: .battery)
        model.setTime(15, for: .adapter)
        let draft = model.draft
        for choice in [AppLanguage.english, .simplifiedChinese, nil] {
            hide()
            let title = choice?[.languageName] ?? model.language[.languageSystem]
            guard let languages = makeMenu().item(withTitle: model.language[.menuLanguage])?.submenu,
                let option = languages.item(withTitle: title)
            else {
                print("FAIL missing language option", title)
                exit(1)
            }
            languages.performActionForItem(at: languages.index(of: option))
            await settled()
            check(model.languageOverride == choice && model.draft == draft)
            let menu = makeMenu()
            check(menu.item(withTitle: model.language[.menuOpen]) != nil)
            let options = menu.item(withTitle: model.language[.menuLanguage])?.submenu?.items
            let selected = options?.filter { $0.state == .on }
            check(selected?.count == 1 && selected?.first?.representedObject as? AppLanguage == choice)
            checkLayout("language " + model.language.rawValue)
        }
        model.confirmReview()
        await settled()
        checkLayout("normal")
        check(model.status?.mode == .normal)
        model.mainAction()
        await settled()
        checkLayout("awake")
        check(model.status?.mode == .awake)
        model.toggleSavedValues()
        check(model.showSavedValues && model.status?.restore?.settings.batteryMinutes == 7)
        model.mainAction()
        await settled()
        checkLayout("restored")
        check(model.status?.mode == .normal && model.status?.live.adapterMinutes == 15)

        // Recreate an auto-hidden menu on every connected display. Keep the
        // same popover open across changes; a reopen would mask a lost anchor.
        let screens = NSScreen.screens.map { (frame: $0.frame, visibleFrame: $0.visibleFrame) }
        for screen in screens {
            hide()
            let proxy = NSRect(x: screen.frame.midX, y: screen.frame.maxY + 32, width: 38, height: 30)
            guard let point = MenuBarPlacement.point(for: proxy, screens: screens) else {
                print("FAIL no menu position", proxy)
                exit(1)
            }
            present(at: point)
            await settled()
            guard let window = popover.contentViewController?.view.window, popover.isShown else {
                print("FAIL no popover", screen.frame)
                exit(1)
            }
            let initial = window.frame
            check(abs(initial.midX - point.x) <= 1 && abs(initial.maxY - point.y) < 20)
            func checkPosition(_ name: String) {
                let frame = window.frame
                print(name, "panel", frame, "display", screen.frame)
                check(popover.isShown && window.isVisible && popover.contentViewController?.view.window === window)
                check(screen.frame.contains(frame))
                check(abs(frame.minX - initial.minX) <= 1 && abs(frame.maxY - initial.maxY) <= 1)
            }
            checkPosition("pinned normal")
            model.mainAction()
            await settled()
            check(model.status?.mode == .awake && window.frame.height > initial.height)
            checkPosition("pinned awake")
            model.toggleSavedValues()
            await settled()
            checkPosition("pinned backup")
            model.mainAction()
            await settled()
            check(model.status?.mode == .normal && window.frame.size == initial.size)
            checkPosition("pinned restored")
        }

        model.mainAction()
        await settled()
        var finished = false
        model.finishQuit = { finished = true }
        model.restoreAndQuit()
        await settled()
        check(finished && model.status?.mode == .normal && model.status?.restore == nil)
        print("PASS  menu bar and restoration flow")
        NSApp.terminate(nil)
    }
}
#endif
