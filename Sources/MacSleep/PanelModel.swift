import SleepCore
import SwiftUI

@MainActor
final class PanelModel: ObservableObject {
    enum Work: String {
        case refresh = "读取设置"
        case authorize = "等待管理员授权"
        case enable = "正在开启常亮"
        case restore = "正在恢复普通模式"
    }

    @Published private(set) var status: Status?
    @Published private(set) var work: Work?
    @Published private(set) var error: String?
    @Published private(set) var draft: PowerSettings?
    @Published private(set) var showSavedValues = false
    private let controller: SleepController
    private var settingsAtSwitch: NSRunningApplication?
    let demo: Bool
    var changed: () -> Void = {}
    var quit: () -> Void = {}
    var finishQuit: () -> Void = {}

    init(controller: SleepController = SleepController(), demo: Bool = false, initial: Status? = nil) {
        self.controller = controller
        self.demo = demo
        self.status = initial
    }

    var isBusy: Bool { work != nil }
    var isDay: Bool { status?.live.sleepDisabled == true && draft == nil }
    var needsReview: Bool { status?.mode == .unmanaged }
    var settingsMayBeStale: Bool { settingsAtSwitch?.isTerminated == false }

    func start() {
        run(.refresh, onLaunch: true)
    }

    func refresh() {
        guard draft == nil else { return }
        run(.refresh)
    }

    func mainAction() {
        guard !isBusy else { return }
        guard let status else {
            run(.refresh)
            return
        }
        if !status.authorized {
            run(.authorize)
            return
        }
        switch status.mode {
        case .normal: run(.enable)
        case .unmanaged:
            draft = status.live.suggestedNormal(lastScreenSaverDelay: status.lastScreenSaverDelay)
            error = nil
            changed()
        case .awake, .interrupted: run(.restore)
        }
    }

    func completeAwake() {
        guard status?.mode == .unmanaged, status?.authorized == true else { return }
        run(.enable)
    }

    func toggleSavedValues() {
        guard status?.restore != nil, !isBusy else { return }
        showSavedValues.toggle()
        changed()
    }

    func setTime(_ value: Int?, for field: TimerField) {
        switch field {
        case .screenSaver: draft?.screenSaverSeconds = value
        case .battery: if let value { draft?.batteryMinutes = value }
        case .adapter: if let value { draft?.adapterMinutes = value }
        }
    }

    func cancelReview() {
        draft = nil
        changed()
    }

    func confirmReview() {
        guard draft != nil else { return }
        run(.restore)
    }

    func restoreAndQuit() {
        guard status?.restore != nil, status?.authorized == true else { return }
        run(.restore, exitAfter: true)
    }

    private func run(_ operation: Work, onLaunch: Bool = false, exitAfter: Bool = false) {
        guard work == nil else { return }
        let reviewed = draft
        let expected = reviewed == nil ? nil : status?.live
        // An already-open Lock Screen pane can keep showing old timers even
        // after pmset verifies the new values. Track only that app instance.
        let switching = operation == .enable || operation == .restore
        let settings =
            switching && !demo
            ? NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences").first
            : nil
        work = operation
        error = nil
        changed()
        Task {
            var completed = false
            do {
                switch operation {
                case .refresh:
                    status = try await controller.inspect()
                    if onLaunch && status?.authorized == false {
                        work = .authorize
                        changed()
                        status = try await controller.authorize()
                    }
                case .authorize: status = try await controller.authorize()
                case .enable: status = try await controller.enable()
                case .restore: status = try await controller.restore(manual: reviewed, expected: expected)
                }
                completed = true
            } catch {
                self.error = error.localizedDescription
                // A failed write or a lost authorization may have changed the
                // real state. Do not optimistically flip the menu bar icon.
                status = try? await controller.inspect()
            }
            if completed && switching { settingsAtSwitch = settings }
            if operation == .restore { draft = nil }
            if status?.restore == nil || operation != .refresh { showSavedValues = false }
            work = nil
            changed()
            if completed && exitAfter { finishQuit() }
        }
    }
}

enum TimerField: CaseIterable {
    case screenSaver, battery, adapter

    var title: String {
        switch self {
        case .screenSaver: "启动屏幕保护程序"
        case .battery: "电池供电时关屏"
        case .adapter: "接通电源时关屏"
        }
    }

    var symbol: String {
        switch self {
        case .screenSaver: "photo.on.rectangle"
        case .battery: "battery.75percent"
        case .adapter: "powerplug"
        }
    }

    var tint: Color {
        switch self {
        case .screenSaver: Color(rgb: 0x7776da)
        case .battery: Color(rgb: 0x289e78)
        case .adapter: Color(rgb: 0x397cd3)
        }
    }

    func value(_ settings: PowerSettings) -> Int? {
        switch self {
        case .screenSaver: settings.screenSaverSeconds
        case .battery: settings.batteryMinutes
        case .adapter: settings.adapterMinutes
        }
    }

    func label(for value: Int?) -> String {
        guard let value else { return "系统默认" }
        if value == 0 { return "永不" }
        if self == .screenSaver && value % 60 != 0 { return "\(value) 秒" }
        let minutes = self == .screenSaver ? value / 60 : value
        if minutes % 60 == 0 { return "\(minutes / 60) 小时" }
        return "\(minutes) 分钟"
    }

    func options(for draft: PowerSettings) -> [Int] {
        let standard = [1, 2, 3, 5, 10, 15, 20, 30, 45, 60, 90, 120, 150, 180]
        var values = Set(standard.map { $0 * (self == .screenSaver ? 60 : 1) })
        if let current = value(draft), current != 0 { values.insert(current) }
        return values.sorted() + [0]
    }
}
