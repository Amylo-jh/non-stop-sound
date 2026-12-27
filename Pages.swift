import SwiftUI

/// 앱의 창. 처음에는 간단한 설정을, 그 뒤로는 모든 기능을 화면별로 보인다.
struct MainView: View {
    @ObservedObject var settings: Settings
    @ObservedObject var updater: Updater
    @ObservedObject var model: ViewModel
    unowned let app: AppDelegate

    var body: some View {
        Group {
            if settings.setupDone { pages } else { SetupView(settings: settings, app: app) }
        }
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
                            Image(systemName: "arrow.down.circle.fill").foregroundStyle(Color.accentColor).accessibilityLabel("새 버전 있음")
                        }
                        if page == .status && model.needsAttention {
                            Image(systemName: "exclamationmark.circle.fill")
                                .foregroundStyle(Color.orange)
                                .accessibilityLabel("확인 필요")
                        }
                    }
                    .tag(page)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { AboutRow(model: model, app: app) }
            .navigationSplitViewColumnWidth(190)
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

/// 처음 켰을 때만 보이는 화면.
private struct SetupView: View {
    @ObservedObject var settings: Settings
    unowned let app: AppDelegate

    var body: some View {
        VStack(spacing: 0) {
            Form {
                DevicesPage(settings: settings)
                Section("크롬 연결") {
                    StateLabel(ok: settings.chromeConnected, text: settings.chromeConnected ? "연결됨" : "연결 안 됨")
                    if !settings.chromeConnected { ChromeSteps(app: app) }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    StateLabel(ok: settings.chromeConnected, text: settings.chromeConnected ? "크롬 연결됨" : "크롬 연결 안 됨 (목록 아래쪽에 방법이 있습니다)")
                    Text("시작한 뒤 macOS가 물으면 소리 측정을 허용해 주세요. 크기만 확인하고 저장하지 않습니다.").foregroundStyle(.secondary)
                }
                .font(.callout).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("시작하기") { app.finishSetup() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!settings.hasDevice)
            }
            .padding(12)
        }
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
                        Label("다른 앱 소리는 감지하지 못하고 있습니다. 연결 및 권한을 확인해 주세요.", systemImage: "exclamationmark.triangle")
                            .font(.callout).foregroundStyle(Color.orange)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            if model.activity.hold != nil {
                LabeledContent("음악") { Button("음악 다시 재생") { app.replay() }.buttonStyle(.borderedProminent) }
            }
        }
        Section {
            Toggle("자동 전환", isOn: Binding(get: { power.isOn }, set: { settings.setEnabled($0) }))
            LabeledContent("잠시 끄기") {
                HStack {
                    ForEach(Settings.pauses, id: \.minutes) { pause in
                        Button(pause.short) { settings.pause(minutes: pause.minutes) }
                            .disabled(!power.canPause)
                            .accessibilityLabel(pause.title)
                    }
                }
            }
            if let end = power.end {
                LabeledContent("\(Power.clock(end))에 자동으로 켜짐") {
                    Button("지금 다시 켜기") { settings.setEnabled(true) }
                }
            }
        }
        Section {
            Picker(QueueEnd.label, selection: $settings.queueEnd) {
                ForEach(QueueEnd.allCases, id: \.self) { Text($0.title).tag($0) }
            }
        }
        Section {
            Toggle("배경 색으로 알리기", isOn: $settings.noticeColored)
            if settings.noticeColored {
                LabeledContent("색") {
                    HStack(spacing: 8) {
                        ForEach(RGB.presets, id: \.1) { preset($0.0, $0.1) }
                        ColorPicker("직접 고르기", selection: Binding(
                            get: { Color(nsColor: (RGB(settings.noticeColor) ?? .black).color) },
                            set: { if let c = RGB(NSColor($0)) { settings.noticeColor = c.hex } }), supportsOpacity: false)
                            .labelsHidden().help("직접 고르기")
                    }
                }
            }
            HStack {
                Button("미리 보기") { app.previewNotice() }
                Spacer()
                if settings.noticeColored {
                    Button("기본값으로") { settings.noticeColor = RGB.base }.disabled(settings.noticeColor == RGB.base)
                }
            }
        } header: {
            Text("메뉴 막대 알림")
        } footer: {
            Text("음악을 직접 멈추거나 플레이리스트가 끝나 멈춰 두면 메뉴 막대에 5초 동안 알립니다.")
        }
        Section {
            LabeledContent("YouTube Music") { Button("YouTube Music 열기") { app.openMusic() } }
        }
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

private struct DevicesPage: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Section {
            Toggle("모든 기기", isOn: $settings.allDevices)
            ForEach(settings.rows) { row in device(row) }
        } header: {
            Text("어떤 기기로 들을 때 음악을 이어 줄까요?")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("고른 기기로 소리가 나가고 있을 때만 동작합니다. 블루투스 기기는 연결하면 목록에 나타납니다.")
                if !settings.hasDevice { Text("고른 기기가 없어 지금은 동작하지 않습니다.").foregroundStyle(Color.orange) }
            }
        }
    }

    private func device(_ row: DeviceRow) -> some View {
        HStack {
            Toggle(isOn: Binding(get: { settings.isChosen(row.id) }, set: { settings.choose(row, $0) })) {
                Label {
                    VStack(alignment: .leading) {
                        Text(row.label)
                        Text(row.connected ? row.kind.rawValue + (row.current ? " · 현재 출력 중" : "") : "연결 안 됨")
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
            if settings.failedTone == row.id { Text("재생 실패").font(.caption).foregroundStyle(.red) }
            Button("테스트음") { settings.playTone(row) }
                .disabled(!row.connected)
                .accessibilityLabel("\(row.label) 테스트음")
        }
    }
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
                        .accessibilityLabel(line.ok ? "정상" : "확인 필요")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line.id).font(.caption).foregroundStyle(.secondary)
                        Text(line.value)
                        if let advice = line.advice { Text(advice).font(.callout).foregroundStyle(.secondary) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    ForEach(line.fixes, id: \.self) { fix in Button(fix.rawValue) { app.perform(fix) }.fixedSize() }
                }
            }
        }
        Section("크롬 확장 프로그램") {
            if settings.chromeConnected {
                LabeledContent("다시 설치할 때") {
                    HStack {
                        Button("연결 방법") { app.showChromeGuide() }
                        Button("폴더 보기") { app.revealExtension() }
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
                Text("최근 기록").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("로그 보기") { app.showLog() }.help("별도 창으로 보기")
                Button("로그 내보내기…") { app.exportLog() }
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
            Toggle("로그를 파일로 저장", isOn: $settings.logToFile)
            if settings.logToFile {
                LabeledContent("폴더") {
                    VStack(alignment: .trailing) {
                        Text((settings.logFolder as NSString).abbreviatingWithTildeInPath)
                            .lineLimit(1).truncationMode(.middle).help(settings.logFolder)
                        HStack {
                            Button("폴더 열기") { app.openLogFolder() }
                            Button("바꾸기…") { app.chooseLogFolder() }
                        }
                    }
                }
                Picker("최대 용량", selection: $settings.logLimit) {
                    ForEach([1, 5, 20], id: \.self) { Text("\($0) MB").tag($0) }
                }
                if let problem = log.problem {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(Color.orange)
                }
            }
        } footer: {
            Text("끄면 최근 1 MB까지만 메모리에 두고, 앱을 종료하면 사라집니다. 상태와 앱 이름만 남기며 곡 제목은 남기지 않습니다.")
        }
    }
}

private struct GeneralPage: View {
    @ObservedObject var settings: Settings
    @ObservedObject var model: ViewModel
    unowned let app: AppDelegate

    var body: some View {
        Section {
            Toggle("로그인할 때 자동 실행", isOn: Binding(get: { model.login }, set: { _ in app.toggleLogin() }))
        }
        if AboutInfo.current.project != nil { UpdateSection(updater: app.updater, app: app) }
        if !AppIcon.available.isEmpty {
            Section {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 12) {
                    ForEach(AppIcon.available, id: \.icon.id) { icon($0.icon, $0.image) }
                }
            } header: {
                Text("앱 아이콘")
            } footer: {
                Text("앱이 켜져 있는 동안 바뀝니다. Finder에는 늘 기본 아이콘이 보입니다.")
            }
        }
        Section {
            LabeledContent("버전", value: "\(AppDelegate.version) (빌드 \(AppDelegate.build))")
            LabeledContent("도움말") { Button("사용법") { app.showGuide() } }
        }
        Section {
            LabeledContent("Non-Stop Sound") { Button("종료") { app.quit() } }
        } footer: {
            Text("창을 닫아도 앱은 메뉴 막대에서 계속 동작합니다.")
        }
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

private struct ChromeSteps: View {
    unowned let app: AppDelegate
    static let text = "1. 크롬 주소창에 chrome://extensions 를 입력하고 오른쪽 위 개발자 모드를 켭니다.\n2. 아래 버튼으로 연 폴더를 그 페이지로 끌어다 놓습니다.\n3. 30초쯤 안에 '연결됨'으로 바뀝니다."

    var body: some View {
        if !Place.hasChrome {
            Text("이 앱은 Google Chrome에서 연 YouTube Music을 다룹니다. 먼저 크롬을 설치해 주세요.").fixedSize(horizontal: false, vertical: true)
            Button("크롬 받는 페이지 열기") { app.openLink(Place.chromePage) }
        }
        Text(Self.text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        Button("확장 프로그램 폴더 보기") { app.revealExtension() }
    }
}

extension AppDelegate { static let chromeSteps = ChromeSteps.text }

private struct StateLabel: View {
    let ok: Bool
    let text: String
    var body: some View {
        Label(text, systemImage: ok ? "checkmark.circle.fill" : "exclamationmark.circle")
            .foregroundStyle(ok ? Color.green : Color.orange)
    }
}
