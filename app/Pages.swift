import SwiftUI

/// 앱의 창. 처음에는 간단한 설정을, 그 뒤로는 모든 기능을 화면별로 보인다.
struct MainView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var updater: Updater
    @ObservedObject var model: ViewModel
    unowned let app: AppDelegate

    var body: some View {
        Group {
            if settings.guiding { GuideView(settings: settings, model: model, app: app) } else { pages }
        }
        .id(settings.language)                  // 언어를 바꾸면 모든 글을 새로 그린다
        .environment(\.locale, Language.current.locale)
        .frame(minWidth: 640, minHeight: 440)
    }

    private var pages: some View {
        NavigationSplitView {
            List(selection: Binding<Page?>(get: { settings.page }, set: { if let page = $0 { settings.page = page } })) {
                ForEach(Page.allCases) { page in
                    HStack {
                        Label(page.title, systemImage: page.icon).fixedSize()
                        Spacer()
                        if page == .general && updater.found != nil {
                            Image(systemName: "arrow.down.circle.fill").foregroundStyle(Color.accentColor).accessibilityLabel(L("update.found_short"))
                        }
                        if page == .status && model.needsAttention {
                            Image(systemName: "exclamationmark.circle.fill")
                                .foregroundStyle(Color.orange)
                                .accessibilityLabel(L("common.needs_attention"))
                        }
                    }
                    .tag(page)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { AboutRow(model: model, app: app) }
            .frame(minWidth: 176)                 // 스페인어 이름이 들어가는 너비
            .navigationSplitViewColumnWidth(min: 176, ideal: 190, max: 190)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            VStack(alignment: .leading, spacing: 0) {
                Text(settings.page.title).font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 20).padding(.top, 14)
                if settings.page == .log { LogPage(settings: settings, app: app) } else { Form { content }.formStyle(.grouped) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .onHover { model.pointerOverSounds = $0 }
        }
    }

    @ViewBuilder private var content: some View {
        switch settings.page {
        case .playback: PlaybackPage(settings: settings, model: model, app: app)
        case .devices: DevicesPage(settings: settings)
        case .sounds: SoundsPage(settings: settings, model: model, app: app)
        case .calls: CallsPage(settings: settings, model: model, app: app)
        case .status: StatusPage(settings: settings, model: model, app: app)
        case .log: EmptyView()                  // 아래쪽이 창을 따라 늘어나야 해서 Form 밖에 둔다
        case .general: GeneralPage(settings: settings, model: model, app: app)
        }
    }
}

/// 줄 전체가 눌리는 버튼. 포인터를 올리면 밝아지고, 초점이 있으면 스페이스와 리턴으로도 눌린다.
struct WideButton<Content: View>: View {
    let label: String
    let value: String
    @Binding var hovered: Bool
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                content
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(hovered ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .onKeyPress(keys: [.space, .return], phases: .down) { _ in action(); return .handled }
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }
}

private struct PlaybackPage: View {
    @ObservedObject var settings: Settings
    @ObservedObject var model: ViewModel
    unowned let app: AppDelegate

    var body: some View {
        let power = settings.shownPower
        Section {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: model.activity.icon).font(.title2).frame(width: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.activity.text).font(.headline)
                    Text(model.activity.detail).foregroundStyle(.secondary)
                    if model.deaf {
                        Label(L("playback.deaf"), systemImage: "exclamationmark.triangle")
                            .font(.callout).foregroundStyle(Color.orange)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            if model.activity.hold != nil {
                LabeledContent(L("playback.music")) { Button(L("common.replay")) { app.replay() }.buttonStyle(.borderedProminent) }
            } else if case .callEnding = model.activity {
                LabeledContent(L("playback.music")) { Button(L("playback.resume_now")) { app.replay() } }
            }
        }
        MicrophoneNow(model: model, app: app)
        Section {
            Toggle(L("playback.auto"), isOn: Binding(get: { power.isOn }, set: { settings.setEnabled($0) }))
            LabeledContent(L("playback.pause")) {
                HStack {
                    ForEach(Settings.pauses, id: \.minutes) { pause in
                        Button(pause.short) { settings.pause(minutes: pause.minutes) }
                            .disabled(!power.canPause)
                            .accessibilityLabel(pause.title)
                    }
                }
            }
            if let end = power.end {
                LabeledContent(L("playback.back_at", ["time": Power.clock(end)])) {
                    Button(L("playback.on_now")) { settings.setEnabled(true) }
                }
            }
        }
        Section {
            Picker(QueueEnd.label, selection: $settings.queueEnd) {
                ForEach(QueueEnd.allCases, id: \.self) { Text($0.title).tag($0) }
            }
        }
        Section {
            Toggle(L("playback.notice_color"), isOn: $settings.noticeColored)
            if settings.noticeColored {
                LabeledContent(L("playback.color")) {
                    HStack(spacing: 8) {
                        ForEach(RGB.presets, id: \.1) { preset($0.0, $0.1) }
                        ColorPicker(L("playback.custom_color"), selection: Binding(
                            get: { Color(nsColor: (RGB(settings.noticeColor) ?? .black).color) },
                            set: { if let c = RGB(NSColor($0)) { settings.noticeColor = c.hex } }), supportsOpacity: false)
                            .labelsHidden().help(L("playback.custom_color"))
                    }
                }
            }
            HStack {
                Button(L("common.preview")) { app.previewNotice() }
                Spacer()
                if settings.noticeColored {
                    Button(L("common.default")) { settings.noticeColor = RGB.base }.disabled(settings.noticeColor == RGB.base)
                }
            }
        } header: {
            Text(L("playback.notice"))
        } footer: {
            Text(L("playback.notice_about"))
        }
        Section {
            LabeledContent(settings.player.name) { Button(L("common.open_app", ["app": settings.player.name])) { app.openMusic() } }
        }
        PlayerPicker(settings: settings)
    }
}

private extension PlaybackPage {
    func preset(_ name: String, _ hex: String) -> some View {
        let chosen = settings.noticeColor == hex
        return Button { settings.noticeColor = hex } label: {
            Circle().fill(Color(nsColor: (RGB(hex) ?? .black).color)).frame(width: 18, height: 18)
                .padding(3)
                .overlay(Circle().stroke(Color.primary, lineWidth: chosen ? 2 : 0))
                .contentShape(Circle())
        }
        .buttonStyle(.plain).help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

struct DevicesPage: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Section {
            Toggle(L("devices.all"), isOn: $settings.allDevices)
            ForEach(settings.rows) { row in device(row) }
        } header: {
            Text(L("devices.title"))
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("devices.about"))
                if !settings.hasDevice { Text(L("devices.nothing")).foregroundStyle(Color.orange) }
            }
        }
    }

    private func device(_ row: DeviceRow) -> some View {
        HStack {
            Toggle(isOn: Binding(get: { settings.isChosen(row.id) }, set: { settings.choose(row, $0) })) {
                Label {
                    VStack(alignment: .leading) {
                        Text(row.label)
                        Text(row.connected ? row.current ? L("devices.current", ["kind": row.kind.title]) : row.kind.title : L("common.not_connected"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: row.kind.icon).frame(width: 22)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())      // 이름 오른쪽의 빈 곳도 눌리게 한다
            }
            .toggleStyle(.checkbox)
            .disabled(settings.allDevices)
            if settings.failedTone == row.id { Text(L("common.tone_failed")).font(.caption).foregroundStyle(.red) }
            Button(L("devices.tone")) { settings.playTone(row) }
                .disabled(!row.connected)
                .accessibilityLabel(L("devices.tone_for", ["device": row.label]))
        }
    }
}

private struct StatusButtons: View {
    let fixes: [StatusFix]
    unowned let app: AppDelegate

    var body: some View { ForEach(fixes, id: \.self) { fix in Button(fix.title) { app.perform(fix) }.fixedSize() } }
}

private struct StatusPage: View {
    @ObservedObject var settings: Settings
    @ObservedObject var model: ViewModel
    unowned let app: AppDelegate

    var body: some View {
        Section {
            ForEach(model.lines) { line in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: line.ok ? "checkmark.circle.fill" : "exclamationmark.circle")
                        .foregroundStyle(line.ok ? Color.green : Color.orange)
                        .accessibilityLabel(line.ok ? L("status.ok") : L("common.needs_attention"))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line.name).font(.caption).foregroundStyle(.secondary)
                        Text(line.value)
                        if let advice = line.advice { Text(advice).font(.callout).foregroundStyle(.secondary) }
                        // 버튼을 옆에 두면 긴 설명이 좁은 칸에 갇힌다.
                        if line.advice != nil && !line.fixes.isEmpty { HStack { StatusButtons(fixes: line.fixes, app: app) }.padding(.top, 4) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if line.advice == nil { StatusButtons(fixes: line.fixes, app: app) }
                }
            }
        }
        Section(L("status.extension")) {
            if settings.chromeConnected {
                LabeledContent(L("status.reinstall")) {
                    HStack {
                        Button(L("status.how_to_connect")) { app.showChromeGuide() }
                        Button(L("status.show_folder")) { app.revealExtension() }
                    }
                }
            } else {
                ChromeSteps(app: app)
            }
        }
    }
}

private struct LogPage: View {
    @ObservedObject var settings: Settings
    @ObservedObject var log = Log.shared
    unowned let app: AppDelegate

    /// 창이 낮으면 설정 쪽을 줄여 스크롤하게 하고, 최근 기록은 늘 보이게 둔다.
    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 0) { options.scrollDisabled(true).fixedSize(horizontal: false, vertical: true); recent }
            VStack(spacing: 0) { options; recent }
        }
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L("log_page.recent")).font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(L("log_page.show")) { app.showLog() }.help(L("log_page.show_help"))
                Button(L("log_page.export")) { app.exportLog() }
            }
            RecentLog()
                .frame(minHeight: 130, idealHeight: 130, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.15)))
        }
        .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 16)
    }

    private var options: some View { Form { file }.formStyle(.grouped) }

    @ViewBuilder private var file: some View {
        Section {
            Toggle(L("log_page.to_file"), isOn: $settings.logToFile)
            if settings.logToFile {
                LabeledContent(L("log_page.folder")) {
                    VStack(alignment: .trailing) {
                        Text((settings.logFolder as NSString).abbreviatingWithTildeInPath)
                            .lineLimit(1).truncationMode(.middle).help(settings.logFolder)
                        HStack {
                            Button(L("log_page.open_folder")) { app.openLogFolder() }
                            Button(L("log_page.change")) { app.chooseLogFolder() }
                        }
                    }
                }
                Picker(L("log_page.limit"), selection: $settings.logLimit) {
                    ForEach([1, 5, 20], id: \.self) { Text("\($0) MB").tag($0) }
                }
                if let problem = log.problem {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(Color.orange)
                }
            }
        } footer: {
            Text(L("log_page.about"))
        }
    }
}

private struct GeneralPage: View {
    @ObservedObject var settings: Settings
    @ObservedObject var model: ViewModel
    unowned let app: AppDelegate

    var body: some View {
        Section {
            Toggle(L("general.login"), isOn: Binding(get: { model.login }, set: { _ in app.toggleLogin() }))
        }
        Section { LanguagePicker(settings: settings) }
        ShortcutSection(settings: settings, hotkey: app.hotkey)
        if AboutInfo.current.project != nil { UpdateSection(updater: app.updater, app: app) }
        if !AppIcon.available.isEmpty {
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 12) {
                    ForEach(AppIcon.available, id: \.icon.id) { icon($0.icon, $0.image) }
                }
            } header: {
                Text(L("general.icon"))
            } footer: {
                Text(L("general.icon_about"))
            }
        }
        Section {
            LabeledContent(L("general.version"), value: L("general.version_build", ["version": AppDelegate.version, "build": AppDelegate.build]))
            LabeledContent(L("menu.help")) { Button(L("menu.guide")) { app.showGuide() } }
        }
        Section {
            LabeledContent("Non-Stop Sound") { Button(L("common.quit")) { app.quit() } }
        } footer: {
            Text(L("general.close_about"))
        }
        Section {
            LabeledContent(L("general.guide")) { warning(L("general.guide_button")) { app.askGuide() } }
            LabeledContent(L("general.reset")) { warning(L("general.reset_button")) { app.askReset() } }
        } header: {
            Text(L("general.undo"))
        } footer: {
            Text(L("general.kept"))
        }
    }

    private func warning(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(role: .destructive, action: action) { Text(title).foregroundStyle(Color.red) }
    }

    private func icon(_ icon: AppIcon, _ image: NSImage) -> some View {
        let chosen = AppIcon.chosen(settings.icon, from: AppIcon.available.map(\.icon.file)) == icon.file
        return Button { settings.chooseIcon(icon.file) } label: {
            VStack(spacing: 4) {
                Image(nsImage: image).resizable().interpolation(.high).frame(width: 64, height: 64)
                HStack(spacing: 3) {
                    if chosen { Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor) }
                    Text(icon.name).lineLimit(2).multilineTextAlignment(.center)
                }
                .font(.caption)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(chosen ? 0.12 : 0)))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.accentColor, lineWidth: chosen ? 2 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(icon.name)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

struct ChromeSteps: View {
    unowned let app: AppDelegate
    static var text: String { [L("extension.step_1"), L("extension.step_2"), L("extension.step_3")].joined(separator: "\n") }

    var body: some View {
        if !Place.hasChrome {
            Text(L("extension.need_chrome")).fixedSize(horizontal: false, vertical: true)
            Button(L("extension.chrome_page")) { app.openLink(Place.chromePage) }
        }
        Text(Self.text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        Button(L("extension.show_folder")) { app.revealExtension() }
    }
}

extension AppDelegate { static var chromeSteps: String { ChromeSteps.text } }

struct StateLabel: View {
    let ok: Bool
    let text: String
    var body: some View {
        Label(text, systemImage: ok ? "checkmark.circle.fill" : "exclamationmark.circle")
            .foregroundStyle(ok ? Color.green : Color.orange)
    }
}
