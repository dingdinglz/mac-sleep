import SleepCore
import SwiftUI

struct SleepPanel: View {
    @ObservedObject var model: PanelModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var reviewing: Bool { model.draft != nil }
    private var status: Status? { model.status }
    private var daylight: Bool { model.isDay }
    private var ink: Color { scheme == .dark ? Color(rgb: 0xf1f3fc) : Color(rgb: 0x19243e) }
    private var secondary: Color { scheme == .dark ? Color(rgb: 0xb4bacc) : Color(rgb: 0x5e687c) }
    private var accent: Color { scheme == .dark ? Color(rgb: 0xa9bdff) : Color(rgb: 0x425ec5) }

    var body: some View {
        VStack(spacing: 0) {
            illustration
            VStack(spacing: 0) {
                if let status {
                    sectionHeader(status)
                    timerList(status)
                }
                if let error = model.error {
                    message(error, isError: true)
                } else if reviewing {
                    message("没有历史备份，请确认普通模式下的时间。", isError: false)
                } else if status?.mode == .unmanaged {
                    message("常亮已在应用外开启，首次恢复需确认时间。", isError: false)
                } else if status?.mode == .interrupted {
                    message("设置已变化，可从备份恢复普通模式。", isError: true)
                } else if status?.mode == .awake {
                    message("离开时请手动锁屏，合盖前请恢复普通模式。", isError: false)
                }
                if model.settingsMayBeStale && model.error == nil && !reviewing {
                    message("若「系统设置」仍显示旧值，请退出并重开它。", isError: false)
                }
                actions.padding(.top, 14)
                footer.padding(.top, 12)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 13)
        }
        .frame(width: 360)
        .fixedSize(horizontal: true, vertical: true)
        .foregroundStyle(ink)
        .background(scheme == .dark ? Color(rgb: 0x1e202b) : Color(rgb: 0xf7f8fc))
    }

    private var title: String {
        if reviewing { return "设置普通模式" }
        guard let status else { return model.isBusy ? "正在读取" : "无法读取设置" }
        switch status.mode {
        case .normal: return "普通模式"
        case .awake: return "常亮模式"
        case .unmanaged: return status.live.isFullyAwake ? "常亮模式" : "部分常亮"
        case .interrupted: return "等待恢复"
        }
    }

    private var detail: String {
        if reviewing { return "选择你希望保留的时间" }
        guard let status else { return model.isBusy ? "正在检查系统电源设置" : "请刷新后重试" }
        switch status.mode {
        case .normal: return "按系统设置自动休眠"
        case .awake: return "Mac 和屏幕将保持唤醒"
        case .unmanaged: return status.live.isFullyAwake ? "Mac 和屏幕将保持唤醒" : "系统睡眠已关闭"
        case .interrupted: return "已为你保留原设置"
        }
    }

    private var illustration: some View {
        ZStack(alignment: .topLeading) {
            Landscape(daylight: daylight)
                .id(daylight)
                .transition(.opacity)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: daylight)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 5) {
                    Image(systemName: "sun.horizon.fill").font(.system(size: 14, weight: .medium))
                    Text(model.demo ? "长明 · 演示" : "长明")
                        .font(.system(size: 13, weight: .semibold))
                        .tracking(1)
                }
                .opacity(0.9)
                Text(title)
                    .font(.system(size: 26, weight: .bold))
                    .padding(.top, 8)
                Text(detail).font(.system(size: 12.5, weight: .medium)).padding(.top, 4).opacity(0.94)
            }
            .foregroundStyle(daylight ? Color(rgb: 0x492d40) : Color.white)
            .padding(.top, 16)
            .padding(.leading, 20)
            .accessibilityElement(children: .combine)
        }
        .frame(height: 164)
        .clipped()
        .overlay(alignment: .topTrailing) {
            if !reviewing {
                Button(action: model.refresh) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 27, height: 27)
                        .foregroundStyle(daylight ? Color(rgb: 0x593942) : Color.white)
                        .background(.white.opacity(daylight ? 0.43 : 0.15), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(FeedbackStyle())
                .padding(13)
                .disabled(model.isBusy)
                .keyboardShortcut("r")
                .help("重新读取系统设置  ⌘R")
                .accessibilityLabel("刷新系统设置")
            }
        }
    }

    private func sectionHeader(_ status: Status) -> some View {
        HStack {
            Text(reviewing ? "普通模式时间" : model.showSavedValues ? "普通模式备份" : "当前设置")
                .foregroundStyle(secondary)
                .font(.system(size: 12, weight: .medium))
            Spacer()
            if let backup = status.restore {
                Button(action: model.toggleSavedValues) {
                    HStack(spacing: 4) {
                        Image(systemName: model.showSavedValues ? "arrow.uturn.backward" : "clock.arrow.circlepath")
                        Text(model.showSavedValues ? "查看当前设置" : "查看备份")
                    }
                    .foregroundStyle(accent)
                    .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(FeedbackStyle())
                .disabled(model.isBusy)
                .help("备份于 " + backup.savedAt.formatted(date: .abbreviated, time: .shortened))
            }
        }
        .frame(height: 18)
        .padding(.top, 13)
        .padding(.bottom, 7)
    }

    private func timerList(_ status: Status) -> some View {
        let shown = model.draft ?? (model.showSavedValues ? status.restore?.settings : nil) ?? status.live
        let rows = TimerField.allCases.filter { $0 != .battery || shown.batteryMinutes != nil }
        return VStack(spacing: 0) {
            ForEach(rows, id: \.self) { field in
                HStack(spacing: 10) {
                    Image(systemName: field.symbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(field.tint)
                        .frame(width: 26, height: 26)
                        .background(
                            field.tint.opacity(scheme == .dark ? 0.23 : 0.11),
                            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                        )
                        .accessibilityHidden(true)
                    Text(field.title).font(.system(size: 13))
                    Spacer(minLength: 4)
                    if reviewing {
                        timePicker(for: field, draft: shown)
                    } else {
                        Text(field.label(for: field.value(shown)))
                            .font(.system(size: 13, weight: .medium).monospacedDigit())
                            .foregroundStyle(model.showSavedValues ? accent : secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.76)
                    }
                }
                .frame(height: 41)
                .padding(.horizontal, 12)
                if field != rows.last {
                    Rectangle().fill(secondary.opacity(0.15)).frame(height: 0.5).padding(.leading, 48)
                }
            }
        }
        .background(
            scheme == .dark ? Color(rgb: 0x2a2d3a) : .white,
            in: RoundedRectangle(cornerRadius: 13, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(secondary.opacity(0.11), lineWidth: 0.7)
        }
    }

    private func timePicker(for field: TimerField, draft: PowerSettings) -> some View {
        Menu {
            if field == .screenSaver {
                Button("系统默认") { model.setTime(nil, for: field) }
                Divider()
            }
            ForEach(field.options(for: draft), id: \.self) { number in
                Button {
                    model.setTime(number, for: field)
                } label: {
                    if field.value(draft) == number {
                        Label(field.label(for: number), systemImage: "checkmark")
                    } else {
                        Text(field.label(for: number))
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(field.label(for: field.value(draft))).font(.system(size: 13, weight: .medium))
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(accent)
            .padding(.horizontal, 8).frame(height: 26)
            .background(accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 7))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(model.isBusy)
        .accessibilityLabel(field.title)
        .accessibilityValue(field.label(for: field.value(draft)))
    }

    private func message(_ text: String, isError: Bool) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "info.circle")
                .font(.system(size: 12))
                .foregroundStyle(isError ? .orange : secondary)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 12)).foregroundStyle(secondary)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(2)
            Spacer(minLength: 0)
        }
        .padding(.top, 11)
        .padding(.horizontal, 2)
    }

    private var actionLabel: (symbol: String, text: String) {
        if let work = model.work { return ("hourglass", work.rawValue + "…") }
        guard let status else { return ("arrow.clockwise", "重新读取") }
        if !status.authorized { return ("lock.open", "授权本次运行") }
        if reviewing { return ("checkmark", "应用并切换") }
        switch status.mode {
        case .normal: return ("sun.max.fill", "开启常亮模式")
        case .awake: return ("moon.stars.fill", "恢复普通模式")
        case .unmanaged: return ("moon.stars.fill", "切换到普通模式…")
        case .interrupted: return ("clock.arrow.circlepath", "从备份恢复普通模式")
        }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                if reviewing {
                    Button(action: model.cancelReview) {
                        Text("取消").font(.system(size: 14, weight: .medium))
                            .frame(width: 84, height: 40)
                            .background(secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 11))
                    }
                    .buttonStyle(FeedbackStyle())
                    .keyboardShortcut(.cancelAction)
                }
                Button {
                    if reviewing { model.confirmReview() } else { model.mainAction() }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: actionLabel.symbol).font(.system(size: 14, weight: .medium))
                        Text(actionLabel.text).font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 40)
                    .background(
                        LinearGradient(
                            colors: daylight
                                ? [Color(rgb: 0x465792), Color(rgb: 0x303d72)]
                                : [Color(rgb: 0x536de1), Color(rgb: 0x4258c9)],
                            startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 11))
                }
                .buttonStyle(FeedbackStyle())
                .accessibilityHint(reviewing ? "应用所选时间并允许系统睡眠" : "")
            }
            if !reviewing, let status, status.mode == .unmanaged, !status.live.isFullyAwake, status.authorized {
                Button("将各项时间全部设为永不", action: model.completeAwake)
                    .foregroundStyle(accent)
                    .buttonStyle(FeedbackStyle())
            }
        }
        .disabled(model.isBusy)
    }

    private var footer: some View {
        HStack {
            let authorized = status?.authorized == true
            HStack(spacing: 5) {
                Image(systemName: authorized ? "lock.shield" : "lock")
                Text(model.demo ? "演示 · 不写入系统" : authorized ? "本次运行已授权" : "仅查看")
            }
            .help("管理员授权在退出长明时结束。不会保存密码。")
            Spacer()
            Button(action: model.quit) {
                HStack(spacing: 4) {
                    Image(systemName: "power").font(.system(size: 11, weight: .medium))
                    Text("退出")
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(FeedbackStyle())
            .keyboardShortcut("q")
            .disabled(model.isBusy)
            .help("退出长明  ⌘Q")
        }
        .font(.system(size: 12))
        .foregroundStyle(secondary)
        .padding(.horizontal, 3)
        .frame(height: 18)
    }
}

private struct FeedbackStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hover = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(enabled ? (configuration.isPressed ? 0.69 : hover ? 0.85 : 1) : 0.6)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .onHover { hover = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
