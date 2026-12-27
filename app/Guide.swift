import SwiftUI

/// 첫 설정의 단계들.
enum GuideStep: Int, CaseIterable {
    case language, player, connect, devices, sound, calls, shortcut, done

    var title: String {
        switch self {
        case .language: return L("guide.language")
        case .player: return L("player.title")
        case .connect: return L("guide.connect")
        case .devices: return L("guide.devices")
        case .sound: return L("guide.sound")
        case .calls: return L("guide.calls")
        case .shortcut: return L("shortcut.title")
        case .done: return L("guide.done")
        }
    }

    var text: String {
        switch self {
        case .language: return L("guide.language_about")
        case .player: return L("guide.player_about")
        case .connect: return MusicApp.current == .spotify ? L("guide.connect_spotify_about")
            : L("guide.connect_youtube_about")
        case .devices: return L("guide.devices_about")
        case .sound: return L("guide.sound_about")
        case .calls: return L("guide.calls_about")
        case .shortcut: return L("guide.shortcut_about")
        case .done: return L("guide.done_about")
        }
    }
}

/// 처음 켰을 때, 또는 "첫 설정 다시 하기"를 골랐을 때 한 단계씩 보이는 화면.
struct GuideView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var model: ViewModel
    unowned let app: AppDelegate

    private var step: GuideStep { GuideStep(rawValue: settings.guideStep) ?? .language }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                GuideList(list: GuideProgress.list(at: step, ready: isReady), player: settings.player)
                Divider()
                ZStack {
                    // 단계를 바꿀 때 잠깐 겹쳐 바뀐다. 아래의 버튼은 밖에 있어 기다리지 않고 누를 수 있다.
                    VStack(spacing: 0) {
                        heading
                        Form { content }.formStyle(.grouped)
                    }
                    .id(step).transition(.opacity)
                }
                .animation(Motion.reduced ? nil : .easeInOut(duration: 0.2), value: step)
                .accessibilitySortPriority(1)
            }
            Divider()
            HStack {
                if step != .language { Button(L("guide.back")) { settings.guideStep -= 1 } }
                if settings.setupDone { Button(L("guide.close")) { app.closeGuide() } }
                Spacer()
                if step == .done {
                    Button(L("guide.start")) { app.finishSetup() }.keyboardShortcut(.defaultAction).disabled(!settings.hasDevice)
                } else {
                    Button(isReady ? L("guide.next") : L("guide.later")) { settings.guideStep += 1 }.keyboardShortcut(.defaultAction)
                        .disabled(step == .devices && !settings.hasDevice)
                        .id(isReady)          // 글이 길어지면 초점 테두리가 예전 크기로 남는다
                }
            }
            .padding(12)
        }
    }

    @ViewBuilder private var heading: some View {
        if step == .language || step == .done {
            GuideHero(icon: AppIcon.image(settings.icon) ?? NSApp.applicationIconImage, title: step == .done ? step.title : L("guide.welcome"),
                      text: step == .done ? step.text : L("guide.welcome_about"), finished: step == .done)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text(step.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Text(step.text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.top, 16)
        }
    }

    /// 이 단계에서 할 일이 끝났는지. 끝나지 않아도 넘어갈 수 있다.
    private var isReady: Bool { isReady(step) }
    private func isReady(_ step: GuideStep) -> Bool {
        switch step {
        case .connect: return settings.player == .spotify ? app.spotify.status == .ready : settings.chromeConnected
        case .sound: return settings.meterGranted
        default: return true
        }
    }

    @ViewBuilder private var content: some View {
        switch step {
        case .language: Section { LanguagePicker(settings: settings).pickerStyle(.radioGroup) } footer: { Text(step.text) }
        case .player: PlayerPicker(settings: settings)
        case .connect: ConnectStep(settings: settings, model: model, app: app)
        case .devices: DevicesPage(settings: settings)
        case .sound: SoundStep(settings: settings, model: model, app: app)
        case .calls:
            CallMode(settings: settings)
            if settings.mic.mode == .calls { CallApps(settings: settings, app: app) }
            if settings.mic.mode != .off { CallEnd(settings: settings, app: app) }
        case .shortcut: ShortcutSection(settings: settings, hotkey: app.hotkey)
        case .done: summary
        }
    }

    private var summary: some View {
        Section {
            LabeledContent(L("player.title"), value: settings.player.title)
            LabeledContent(L("page.devices"), value: settings.allDevices ? L("devices.all") : settings.devices.values.sorted().joined(separator: ", "))
            if settings.player == .youtube { StateLabel(ok: settings.chromeConnected, text: settings.chromeConnected ? L("guide.chrome_ok") : L("guide.chrome_missing")) }
            StateLabel(ok: settings.meterGranted, text: settings.meterGranted ? L("guide.hears") : L("guide.deaf"))
            LabeledContent(L("guide.calls_summary"), value: settings.mic.mode.title)
            LabeledContent(L("shortcut.title"), value: settings.hotkeyOn ? settings.hotkey.text : L("common.off"))
        } footer: {
            if !settings.setupDone { Text(L("guide.first_song", ["app": settings.player.name])) }
        }
    }
}

struct LanguagePicker: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Picker(L("guide.language"), selection: $settings.language) {
            Text(L("guide.language_system", ["language": Language.system.name])).tag(String?.none)
            ForEach(Language.all) { Text(verbatim: $0.name).tag(String?.some($0.code)) }
        }
    }
}

struct PlayerPicker: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Section {
            Picker(L("player.title"), selection: $settings.player) {
                ForEach(MusicApp.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.radioGroup)
        } footer: {
            Text(settings.player == .spotify
                ? L("player.spotify_about")
                : L("player.youtube_about"))
        }
    }
}

private struct ConnectStep: View {
    @ObservedObject var settings: Settings
    @ObservedObject var model: ViewModel
    unowned let app: AppDelegate

    var body: some View {
        if settings.player == .spotify {
            let status = model.spotify ?? .missing
            Section {
                StateLabel(ok: status == .ready, text: status.text)
                if status != .ready { Text(status.advice).fixedSize(horizontal: false, vertical: true) }
                if status == .closed { Button(L("common.open_app", ["app": settings.player.name])) { app.openMusic() } }
                if status == .denied { Button(L("common.open_settings")) { app.perform(.automation) } }
            } footer: {
                Text(L("guide.extension_optional"))
            }
        }
        Section(L("status.extension")) {
            StateLabel(ok: settings.chromeConnected, text: settings.chromeConnected ? L("common.connected") : L("common.not_connected"))
            if !settings.chromeConnected { ChromeSteps(app: app) }
        }
    }
}

private struct SoundStep: View {
    @ObservedObject var settings: Settings
    @ObservedObject var model: ViewModel
    unowned let app: AppDelegate

    var body: some View {
        Section {
            if settings.meterGranted {
                StateLabel(ok: true, text: L("meter.granted"))
            } else if model.needsRestart {
                StateLabel(ok: true, text: L("meter.granted_waiting"))
                Text(L("guide.sound_restart")).fixedSize(horizontal: false, vertical: true)
                Button(L("common.restart")) { app.restart() }.buttonStyle(.borderedProminent)
            } else {
                StateLabel(ok: false, text: L("meter.missing"))
                if MeterPermission.current == .unknown { Button(L("meter.allow")) { app.perform(.allow) }.buttonStyle(.borderedProminent) }
                Text(MeterPermission.steps).fixedSize(horizontal: false, vertical: true)
                Button(L("common.open_settings")) { app.openPrivacy() }
            }
        } footer: {
            Text(L("guide.sound_update"))
        }
    }
}

/// 자동 전환 단축키를 켜고 끄고 바꾸는 칸.
struct ShortcutSection: View {
    @ObservedObject var settings: Settings
    @ObservedObject var hotkey: Hotkey

    var body: some View {
        Section {
            Toggle(L("shortcut.use"), isOn: $settings.hotkeyOn)
            if settings.hotkeyOn {
                LabeledContent(L("shortcut.title")) {
                    HStack {
                        Button(hotkey.recording ? L("shortcut.press") : settings.hotkey.text) { hotkey.record { settings.hotkey = $0 } }
                            .help(L("shortcut.click")).accessibilityLabel(L("shortcut.change")).accessibilityValue(settings.hotkey.text)
                        Button(L("common.default")) { hotkey.cancel(); settings.hotkey = .base }.disabled(settings.hotkey == .base)
                    }
                }
                .background(HotkeyProbe(hotkey: hotkey))
                if let problem = hotkey.problem {
                    Label(problem.text, systemImage: "exclamationmark.triangle").foregroundStyle(Color.orange).fixedSize(horizontal: false, vertical: true)
                } else if !hotkey.recording {
                    HotkeyTestRow(hotkey: hotkey, shortcut: settings.hotkey)
                }
            }
        } footer: {
            Text(hotkey.recording ? L("shortcut.cancel_hint") : settings.hotkeyOn ? L("shortcut.no_permission") : L("shortcut.off"))
        }
        .onDisappear { hotkey.cancel() }
    }
}
