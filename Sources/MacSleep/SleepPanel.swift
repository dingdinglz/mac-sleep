import SleepCore
import SwiftUI

struct SleepPanel: View {
    @ObservedObject var model: PanelModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var language: AppLanguage { model.language }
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
                    message(language.describe(error), isError: true)
                } else if reviewing {
                    message(language[.noteReview], isError: false)
                } else if status?.mode == .unmanaged {
                    message(language[.noteUnmanaged], isError: false)
                } else if status?.mode == .interrupted {
                    message(language[.noteInterrupted], isError: true)
                } else if status?.mode == .awake {
                    message(language[.noteAwake], isError: false)
                }
                if model.settingsMayBeStale && model.error == nil && !reviewing {
                    message(language[.noteStale], isError: false)
                }
                actions.padding(.top, 14)
                footer.padding(.top, 12)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 13)
        }
        .environment(\.locale, language.locale)
        .frame(width: 360)
        .fixedSize(horizontal: true, vertical: true)
        .foregroundStyle(ink)
        .background(scheme == .dark ? Color(rgb: 0x1e202b) : Color(rgb: 0xf7f8fc))
    }

    private var title: AppLanguage.Key {
        if reviewing { return .modeReview }
        guard let status else { return model.isBusy ? .modeReading : .modeFailed }
        switch status.mode {
        case .normal: return .modeNormal
        case .awake: return .modeAwake
        case .unmanaged: return status.live.isFullyAwake ? .modeAwake : .modePartial
        case .interrupted: return .modeInterrupted
        }
    }

    private var detail: AppLanguage.Key {
        if reviewing { return .detailReview }
        guard let status else { return model.isBusy ? .detailReading : .detailFailed }
        switch status.mode {
        case .normal: return .detailNormal
        case .awake: return .detailAwake
        case .unmanaged: return status.live.isFullyAwake ? .detailAwake : .detailPartial
        case .interrupted: return .detailInterrupted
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
                    Text(language[model.demo ? .demoName : .appName])
                        .font(.system(size: 13, weight: .semibold))
                        .tracking(1)
                }
                .opacity(0.9)
                Text(language[title])
                    .font(.system(size: 26, weight: .bold))
                    .padding(.top, 8)
                Text(language[detail]).font(.system(size: 12.5, weight: .medium)).padding(.top, 4).opacity(0.94)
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
                .help(language[.refreshHelp])
                .accessibilityLabel(language[.refreshLabel])
            }
        }
    }

    private func sectionHeader(_ status: Status) -> some View {
        HStack {
            Text(language[reviewing ? .normalTimers : model.showSavedValues ? .normalBackup : .currentSettings])
                .foregroundStyle(secondary)
                .font(.system(size: 12, weight: .medium))
            Spacer()
            if let backup = status.restore {
                let format = Date.FormatStyle(date: .abbreviated, time: .shortened, locale: language.locale)
                Button(action: model.toggleSavedValues) {
                    HStack(spacing: 4) {
                        Image(systemName: model.showSavedValues ? "arrow.uturn.backward" : "clock.arrow.circlepath")
                        Text(language[model.showSavedValues ? .showCurrent : .showBackup])
                    }
                    .foregroundStyle(accent)
                    .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(FeedbackStyle())
                .disabled(model.isBusy)
                .help(language.format(.savedAt, backup.savedAt.formatted(format)))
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
                    Text(language[field.title]).font(.system(size: 13))
                    Spacer(minLength: 4)
                    if reviewing {
                        timePicker(for: field, draft: shown)
                    } else {
                        Text(field.label(for: field.value(shown), in: language))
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
                Button(language[.systemDefault]) { model.setTime(nil, for: field) }
                Divider()
            }
            ForEach(field.options(for: draft), id: \.self) { number in
                Button {
                    model.setTime(number, for: field)
                } label: {
                    if field.value(draft) == number {
                        Label(field.label(for: number, in: language), systemImage: "checkmark")
                    } else {
                        Text(field.label(for: number, in: language))
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(field.label(for: field.value(draft), in: language)).font(.system(size: 13, weight: .medium))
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
        .accessibilityLabel(language[field.title])
        .accessibilityValue(field.label(for: field.value(draft), in: language))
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

    private var actionLabel: (symbol: String, text: AppLanguage.Key) {
        if let work = model.work { return ("hourglass", work.title) }
        guard let status else { return ("arrow.clockwise", .retry) }
        if !status.authorized { return ("lock.open", .authorize) }
        if reviewing { return ("checkmark", .apply) }
        switch status.mode {
        case .normal: return ("sun.max.fill", .enable)
        case .awake: return ("moon.stars.fill", .restore)
        case .unmanaged: return ("moon.stars.fill", .review)
        case .interrupted: return ("clock.arrow.circlepath", .recover)
        }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                if reviewing {
                    Button(action: model.cancelReview) {
                        Text(language[.cancel]).font(.system(size: 14, weight: .medium))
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
                        Text(language[actionLabel.text]).font(.system(size: 14, weight: .semibold))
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
                .accessibilityHint(reviewing ? language[.applyHint] : "")
            }
            if !reviewing, let status, status.mode == .unmanaged, !status.live.isFullyAwake, status.authorized {
                Button(language[.allNever], action: model.completeAwake)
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
                Text(language[model.demo ? .demoFooter : authorized ? .authorized : .readOnly])
            }
            .help(language[.authorizationHelp])
            Spacer()
            Button(action: model.quit) {
                HStack(spacing: 4) {
                    Image(systemName: "power").font(.system(size: 11, weight: .medium))
                    Text(language[.quit])
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(FeedbackStyle())
            .keyboardShortcut("q")
            .disabled(model.isBusy)
            .help(language[.quitHelp])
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
