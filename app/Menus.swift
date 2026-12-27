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
                ? ActionItem(L("meter.menu_restart")) { [weak self] in self?.restart() }
                : ActionItem(L("meter.menu_allow")) { [weak self] in self?.openPrivacy() })
        }
        if let version = updater.found {
            var choices = [ActionItem(L("update.changes")) { [weak self] in self?.openRelease(version) },
                           ActionItem(L("update.skip"), usable: !updater.stage.isWorking) { [weak self] in self?.updater.skip() }]
            if updater.canInstall { choices.insert(ActionItem(L("update.install"), usable: !updater.stage.isWorking) { [weak self] in self?.updater.install() }, at: 0) }
            items.append(.submenu(L("notice.version", ["version": version]), choices))
        }
        items.append(.separator())
        items += playbackItems()
        items.append(.separator())
        items.append(ActionItem(L("menu.settings")) { [weak self] in self?.openSettings() })
        items.append(loginItem())
        items.append(.separator())
        items.append(ActionItem(L("common.quit"), key: "q") { [weak self] in self?.quit() })
        return items
    }

    // MARK: 두 메뉴가 함께 쓰는 항목

    func playbackItems() -> [NSMenuItem] {
        let power = settings.power(at: Date())
        var items: [NSMenuItem] = []
        if let hold = activityNow.hold {
            items += [.label(hold.why), ActionItem(L("common.replay")) { [weak self] in self?.replay() }, .separator()]
        }
        items += [
            ActionItem(L("playback.auto"), on: power.isOn) { [weak self] in self?.settings.setEnabled(!power.isOn) },
        ]
        if let end = power.end {
            items.append(ActionItem(L("playback.on_now_menu", ["time": Power.clock(end)])) { [weak self] in self?.settings.setEnabled(true) })
        }
        for (minutes, title, _) in Settings.pauses {
            items.append(ActionItem(title, usable: power.canPause) { [weak self] in self?.settings.pause(minutes: minutes) })
        }
        items.append(.separator())
        items.append(.submenu(QueueEnd.label, QueueEnd.allCases.map { choice in
            ActionItem(choice.title, on: settings.queueEnd == choice) { [weak self] in self?.settings.queueEnd = choice }
        }))
        items.append(ActionItem(L("common.open_app", ["app": settings.player.name])) { [weak self] in self?.openMusic() })
        return items
    }

    func loginItem() -> NSMenuItem {
        ActionItem(L("general.login"), on: SMAppService.mainApp.status == .enabled) { [weak self] in self?.toggleLogin() }
    }

    // MARK: 설정 창이 열려 있을 때 화면 위쪽에 보이는 메뉴

    func makeMainMenu() -> NSMenu {
        let name = "Non-Stop Sound"
        let window = NSMenu(title: L("menu.window"))
        window.items = [
            NSMenuItem(title: L("menu.minimize"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"),
            NSMenuItem(title: L("menu.close"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"),
        ]
        let edit = NSMenu(title: L("menu.edit"))
        edit.items = [
            NSMenuItem(title: L("menu.copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c"),
            NSMenuItem(title: L("menu.select_all"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"),
        ]
        let help = NSMenu(title: L("menu.help"))
        help.items = [
            ActionItem(L("menu.guide")) { [weak self] in self?.showGuide() },
            ActionItem(L("extension.title")) { [weak self] in self?.showChromeGuide() },
            .separator(),
            ActionItem(L("menu.status")) { [weak self] in self?.openSettings(.status) },
            ActionItem(L("log_page.show")) { [weak self] in self?.showLog() },
            ActionItem(L("log_page.export")) { [weak self] in self?.exportLog() },
        ]
        let menus: [NSMenu] = [
            LiveMenu(name) { [weak self] in
                guard let self else { return [] }
                return [
                    ActionItem(L("menu.about", ["app": name])) { [weak self] in self?.showAbout() },
                    .separator(),
                    ActionItem(L("menu.settings"), key: ",") { [weak self] in self?.openSettings() },
                    self.loginItem(),
                    .separator(),
                    NSMenuItem(title: L("menu.hide", ["app": name]), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"),
                    .separator(),
                    ActionItem(L("common.quit"), key: "q") { [weak self] in self?.quit() },
                ]
            },
            LiveMenu(L("page.playback")) { [weak self] in self?.playbackItems() ?? [] },
            LiveMenu(L("page.devices")) { [weak self] in self?.deviceItems() ?? [] },
            LiveMenu(L("page.sounds")) { [weak self] in self?.soundItems() ?? [] },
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
            ActionItem(L("devices.all"), on: settings.allDevices) { [weak self] in self?.settings.allDevices.toggle() },
            .separator(),
        ]
        for row in settings.rows {
            let title = row.current ? L("devices.menu_current", ["device": row.label]) : row.connected ? row.label : L("devices.menu_missing", ["device": row.label])
            items.append(ActionItem(title, on: settings.isChosen(row.id), usable: !settings.allDevices) { [weak self] in
                guard let self else { return }
                self.settings.choose(row, !self.settings.isChosen(row.id))
            })
        }
        items.append(.separator())
        items.append(.submenu(L("devices.tone_menu"), settings.rows.filter(\.connected).map { row in
            ActionItem(row.label) { [weak self] in self?.settings.playTone(row) }
        }))
        items.append(ActionItem(L("devices.open_page")) { [weak self] in self?.openSettings(.devices) })
        return items
    }

    private func soundItems() -> [NSMenuItem] {
        var items: [NSMenuItem] = []
        if let sounding {
            items.append(.label(sounding.isEmpty ? L("sounds.now_none") : L("sounds.now")))
            items += sounding.map { ruleItem($0.id, $0.blocking ? L("sounds.blocking_menu", ["app": $0.name]) : $0.name) }
        } else {
            items.append(.label(L("sounds.now_asleep_menu")))
        }
        let now = Set((sounding ?? []).map(\.id))
        let others = settings.apps.filter { !now.contains($0.key) }.sorted { $0.value < $1.value }
        if !others.isEmpty {
            items.append(.separator())
            items.append(.label(L("sounds.before")))
            items += others.map { ruleItem($0.key, $0.value) }
        }
        items.append(.separator())
        items.append(ActionItem(L("sounds.open_page")) { [weak self] in self?.openSettings(.sounds) })
        return items
    }

    private func ruleItem(_ id: String, _ title: String) -> NSMenuItem {
        .submenu(title, Settings.delays.map { seconds in
            ActionItem(Settings.delayText(seconds), on: settings.delay(id) == seconds) { [weak self] in self?.settings.setRule(id, seconds) }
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
        updater.look()
    }

    func openRelease(_ version: String) { AboutInfo.current.releasePage(version).map(openLink) }

    func showChromeGuide() {
        front()
        let alert = NSAlert()
        alert.messageText = L("extension.title")
        alert.informativeText = Self.chromeSteps
        alert.addButton(withTitle: L("common.ok"))
        alert.addButton(withTitle: L("extension.show_folder"))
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

    /// "사용법" 창의 글. 작은 제목과 문단을 차례로 잇는다.
    static var guide: String {
        [L("help.intro"),
         [L("help.start_title"), L("help.start")], [L("help.pause_title"), L("help.pause")],
         [L("help.sounds_title"), L("help.sounds"), L("help.takeover")], [L("help.calls_title"), L("help.calls")],
         [L("help.hold_title"), L("help.hold")], [L("help.queue_title"), L("help.queue")],
         [L("help.update_title"), L("help.update")], [L("help.trouble_title"), L("help.trouble")],
         L("help.window")].map { ($0 as? [String])?.joined(separator: "\n") ?? "\($0)" }.joined(separator: "\n\n")
    }
}
