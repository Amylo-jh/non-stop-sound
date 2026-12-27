import AppKit
import ServiceManagement

/// 누르면 할 일을 직접 담고 있는 메뉴 항목.
final class ActionItem: NSMenuItem, NSMenuItemValidation {
    private let run: () -> Void
    private let usable: Bool

    init(_ title: String, key: String = "", on: Bool = false, usable: Bool = true, _ run: @escaping () -> Void) {
        self.run = run
        self.usable = usable
        super.init(title: title, action: #selector(fire), keyEquivalent: key)
        target = self
        state = on ? .on : .off
    }

    required init(coder: NSCoder) { fatalError("쓰지 않음") }

    @objc private func fire() { run() }
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool { usable }
}

/// 열 때마다 항목을 새로 만드는 메뉴.
final class LiveMenu: NSMenu, NSMenuDelegate {
    private let build: () -> [NSMenuItem]

    init(_ title: String = "", _ build: @escaping () -> [NSMenuItem]) {
        self.build = build
        super.init(title: title)
        delegate = self
    }

    required init(coder: NSCoder) { fatalError("쓰지 않음") }

    func menuNeedsUpdate(_ menu: NSMenu) { items = build() }
}

extension NSMenuItem {
    static func label(_ title: String) -> NSMenuItem { NSMenuItem(title: title, action: nil, keyEquivalent: "") }

    static func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let item = label(title)
        let menu = NSMenu(title: title)
        menu.items = items
        item.submenu = menu
        return item
    }
}

/// 지금 소리가 나는 앱. blocking이면 이 앱 때문에 음악이 멈춰 있다.
struct SoundingApp: Equatable {
    let id: String
    let name: String
    let blocking: Bool
}

extension AppDelegate {
    // MARK: 메뉴 막대 아이콘의 메뉴

    func statusItems() -> [NSMenuItem] {
        var items: [NSMenuItem] = [.label(stateText)]
        if settings.setupDone && !settings.meterGranted {
            items.append(MeterPermission.needsRestart
                ? ActionItem("⚠️ 소리 측정이 허용됐습니다. 앱 다시 켜기") { [weak self] in self?.restart() }
                : ActionItem("⚠️ 다른 앱 소리를 감지하려면 소리 측정 허용하기…") { [weak self] in self?.openPrivacy() })
        }
        if let version = updater.found {
            var choices = [ActionItem("변경 내용 보기") { [weak self] in self?.openRelease(version) },
                           ActionItem("이 버전 건너뛰기", usable: !updater.stage.isWorking) { [weak self] in self?.updater.skip() }]
            if updater.canInstall { choices.insert(ActionItem("설치", usable: !updater.stage.isWorking) { [weak self] in self?.updater.install() }, at: 0) }
            items.append(.submenu("새 버전 \(version)", choices))
        }
        items.append(.separator())
        items += playbackItems()
        items.append(.separator())
        items.append(ActionItem("설정…") { [weak self] in self?.openSettings() })
        items.append(loginItem())
        items.append(.separator())
        items.append(ActionItem("종료", key: "q") { [weak self] in self?.quit() })
        return items
    }

    // MARK: 두 메뉴가 함께 쓰는 항목

    func playbackItems() -> [NSMenuItem] {
        let power = settings.power(at: Date())
        var items: [NSMenuItem] = []
        if let hold = activityNow.hold {
            items += [.label(hold.why), ActionItem("음악 다시 재생") { [weak self] in self?.replay() }, .separator()]
        }
        items += [
            ActionItem("자동 전환", on: power.isOn) { [weak self] in self?.settings.setEnabled(!power.isOn) },
        ]
        if let end = power.end {
            items.append(ActionItem("지금 다시 켜기 (\(Power.clock(end))에 자동으로 켜짐)") { [weak self] in self?.settings.setEnabled(true) })
        }
        for (minutes, title, _) in Settings.pauses {
            items.append(ActionItem(title, usable: power.canPause) { [weak self] in self?.settings.pause(minutes: minutes) })
        }
        items.append(.separator())
        items.append(.submenu(QueueEnd.label, QueueEnd.allCases.map { choice in
            ActionItem(choice.title, on: settings.queueEnd == choice) { [weak self] in self?.settings.queueEnd = choice }
        }))
        items.append(ActionItem("YouTube Music 열기") { [weak self] in self?.openMusic() })
        return items
    }

    func loginItem() -> NSMenuItem {
        ActionItem("로그인할 때 자동 실행", on: SMAppService.mainApp.status == .enabled) { [weak self] in self?.toggleLogin() }
    }

    // MARK: 설정 창이 열려 있을 때 화면 위쪽에 보이는 메뉴

    func makeMainMenu() -> NSMenu {
        let name = "Non-Stop Sound"
        let window = NSMenu(title: "창")
        window.items = [
            NSMenuItem(title: "최소화", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"),
            NSMenuItem(title: "닫기", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"),
        ]
        let edit = NSMenu(title: "편집")
        edit.items = [
            NSMenuItem(title: "복사", action: #selector(NSText.copy(_:)), keyEquivalent: "c"),
            NSMenuItem(title: "전체 선택", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"),
        ]
        let help = NSMenu(title: "도움말")
        help.items = [
            ActionItem("사용법") { [weak self] in self?.showGuide() },
            ActionItem("크롬 확장 프로그램 연결 방법") { [weak self] in self?.showChromeGuide() },
            .separator(),
            ActionItem("연결 및 권한 상태…") { [weak self] in self?.openSettings(.status) },
            ActionItem("로그 보기") { [weak self] in self?.showLog() },
            ActionItem("로그 내보내기…") { [weak self] in self?.exportLog() },
        ]
        let menus: [NSMenu] = [
            LiveMenu(name) { [weak self] in
                guard let self else { return [] }
                return [
                    ActionItem("\(name) 정보") { [weak self] in self?.showAbout() },
                    .separator(),
                    ActionItem("설정…", key: ",") { [weak self] in self?.openSettings() },
                    self.loginItem(),
                    .separator(),
                    NSMenuItem(title: "\(name) 가리기", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"),
                    .separator(),
                    ActionItem("종료", key: "q") { [weak self] in self?.quit() },
                ]
            },
            LiveMenu("재생") { [weak self] in self?.playbackItems() ?? [] },
            LiveMenu("기기") { [weak self] in self?.deviceItems() ?? [] },
            LiveMenu("앱 소리") { [weak self] in self?.soundItems() ?? [] },
            edit, window, help,
        ]
        let main = NSMenu()
        for menu in menus {
            (menu as? LiveMenu)?.menuNeedsUpdate(menu)
            let item = NSMenuItem(title: menu.title, action: nil, keyEquivalent: "")
            item.submenu = menu
            main.addItem(item)
        }
        NSApp.windowsMenu = window
        NSApp.helpMenu = help
        return main
    }

    private func deviceItems() -> [NSMenuItem] {
        var items: [NSMenuItem] = [
            ActionItem("모든 기기", on: settings.allDevices) { [weak self] in self?.settings.allDevices.toggle() },
            .separator(),
        ]
        for row in settings.rows {
            let title = row.label + (row.current ? " (현재 출력 중)" : row.connected ? "" : " (연결 안 됨)")
            items.append(ActionItem(title, on: settings.isChosen(row.id), usable: !settings.allDevices) { [weak self] in
                guard let self else { return }
                self.settings.choose(row, !self.settings.isChosen(row.id))
            })
        }
        items.append(.separator())
        items.append(.submenu("테스트음 재생", settings.rows.filter(\.connected).map { row in
            ActionItem(row.label) { [weak self] in self?.settings.playTone(row) }
        }))
        items.append(ActionItem("기기 화면 열기…") { [weak self] in self?.openSettings(.devices) })
        return items
    }

    private func soundItems() -> [NSMenuItem] {
        var items: [NSMenuItem] = []
        if let sounding {
            items.append(.label(sounding.isEmpty ? "지금 소리 나는 앱 없음" : "지금 소리 나는 앱"))
            items += sounding.map { ruleItem($0.id, $0.name + ($0.blocking ? " (음악을 멈추게 함)" : "")) }
        } else {
            items.append(.label("자동 전환이 동작할 때만 지금 소리 나는 앱을 확인합니다"))
        }
        let now = Set((sounding ?? []).map(\.id))
        let others = settings.apps.filter { !now.contains($0.key) }.sorted { $0.value < $1.value }
        if !others.isEmpty {
            items.append(.separator())
            items.append(.label("소리를 낸 적 있는 앱"))
            items += others.map { ruleItem($0.key, $0.value) }
        }
        items.append(.separator())
        items.append(ActionItem("앱 소리 화면 열기…") { [weak self] in self?.openSettings(.sounds) })
        return items
    }

    private func ruleItem(_ id: String, _ title: String) -> NSMenuItem {
        .submenu(title, Settings.delays.map { seconds, label in
            ActionItem(label, on: settings.delay(id) == seconds) { [weak self] in self?.settings.setRule(id, seconds) }
        })
    }

    // MARK: 도움말과 로그

    private func front() { NSApp.activate(ignoringOtherApps: true) }

    func showGuide() {
        front()
        guideWindow.show(Self.guide, atEnd: false)
    }

    func showAbout() {
        front()
        if !aboutWindow.isVisible { aboutWindow.center() }
        aboutWindow.makeKeyAndOrderFront(nil)
    }

    func openRelease(_ version: String) { AboutInfo.current.releasePage(version).map(openLink) }

    func showChromeGuide() {
        front()
        let alert = NSAlert()
        alert.messageText = "크롬 확장 프로그램 연결 방법"
        alert.informativeText = Self.chromeSteps
        alert.addButton(withTitle: "확인")
        alert.addButton(withTitle: "확장 프로그램 폴더 보기")
        if alert.runModal() == .alertSecondButtonReturn { revealExtension() }
    }

    func showLog() {
        front()
        logWindow.show(Log.shared.text, atEnd: true)
    }

    func exportLog() {
        front()
        let panel = NSSavePanel()
        let day = DateFormatter()
        day.dateFormat = "yyyy-MM-dd"
        panel.nameFieldStringValue = "NonStopSound \(day.string(from: Date())).log"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try Log.shared.text.write(to: url, atomically: true, encoding: .utf8) }
        catch { NSAlert(error: error).runModal() }
    }

    static let guide = """
    Non-Stop Sound는 다른 소리가 나면 크롬의 YouTube Music을 멈추고, 그 소리가 그치면 이어서 재생합니다.

    처음 시작하기
    1. 처음 뜨는 창에서 음악을 이어 들을 기기를 고릅니다.
    2. 크롬에 확장 프로그램을 추가합니다. (도움말 > 크롬 확장 프로그램 연결 방법)
    3. 시작하기를 누르고 macOS가 물으면 시스템 오디오 녹음을 허용합니다.
    4. YouTube Music에서 곡을 하나 재생합니다.

    잠시 끄기
    재생 메뉴에서 30분 또는 1시간 동안 끌 수 있고, 시간이 지나면 저절로 다시 켜집니다. 자동 전환을 직접 끄면 다시 켤 때까지 꺼져 있습니다.

    앱별 소리
    앱 소리 화면에서 얼마나 큰 소리부터 반응할지 정하고 예시로 들어볼 수 있습니다. 앱별 세부 설정을 펼치면 앱마다 따로 정할 수 있습니다.

    앱 소리 메뉴에서도 앱마다 무시하거나, 정한 시간 이상 소리가 이어질 때만 음악을 멈추게 할 수 있습니다. 다른 앱 때문에 멈춘 음악을 직접 틀면 그 앱이 5초 넘게 조용해질 때까지 계속 재생합니다. 크롬의 다른 탭 소리에는 적용되지 않습니다.

    음악을 직접 멈출 때
    YouTube Music에서 직접 멈추면 메뉴 막대에 잠깐 알려 주고 멈춰 둡니다. YouTube Music에서 다시 틀거나 메뉴의 '음악 다시 재생'을 고르면 이어집니다.

    플레이리스트가 끝날 때
    처음부터 다시 재생합니다. 재생 화면이나 메뉴에서 '멈추고 알려 주기'로 바꿀 수 있습니다.

    업데이트
    일반 화면에서 새 버전을 자동으로 설치할지, 알려만 줄지, 확인하지 않을지 고릅니다. 업데이트한 뒤에는 소리 측정 권한을 다시 허용해야 합니다.

    잘 안 될 때
    도움말 > 연결 및 권한 상태에서 문제와 할 일을 확인하세요. 다른 앱 소리에 음악이 멈추지 않으면 소리 측정 권한부터 보세요. 허용한 뒤에는 앱을 다시 켜야 합니다.

    모든 설정과 기능은 이 앱의 창에 있습니다. 창을 닫아도 메뉴 막대의 아이콘에서 다시 열 수 있습니다. 위쪽 메뉴는 창이 열려 있는 동안에만 보입니다.
    """
}
