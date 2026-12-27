import AppKit
import ServiceManagement
import SwiftUI

if Bridge.isRelay { Bridge.relay() }
if CommandLine.arguments.contains("--self-test") {
    let passed = [Switcher.selfTest(), Log.selfTest()]
    exit(passed.contains(false) ? 1 : 0)
}
if CommandLine.arguments.contains("--list") {
    for d in Audio.outputDevices() { print("출력 기기:", d.name, d.kind.rawValue, d == Audio.currentOutput() ? "(현재)" : "") }
    for s in Set(Audio.runningSources().values) { print("출력을 열어 둔 앱:", s.name, s.id) }
    exit(0)
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private static let musicAppID = "com.google.Chrome.app.cinhimbnkkaeohfgghhklpknlkffjgod"

    private let settings = Settings()
    private let bridge = Bridge()
    private let listener = Listener()
    private var switcher = Switcher()

    private var window: NSWindow!
    private var item: NSStatusItem!
    private var timer: Timer?
    private var activity: NSObjectProtocol?

    private var wasActive = false
    private var pauseUntil = Date.distantPast
    private var openedMusic = false
    private var refreshedAt = Date.distantPast
    private var stateText = ""
    private var lastLog = ""
    private var noted: [String: String] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(settings: settings) { [weak self] in
            self?.settings.setupDone = true
            self?.window.close()
        }))
        window.title = "Non-Stop Sound"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "소리 감지")
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        Log.shared.add("앱 시작 \(version)")
        settings.applyLog()
        bridge.start()
        let t = Timer(timeInterval: 0.4, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        tick()
        if !settings.setupDone { openSettings() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openSettings()
        return true
    }

    // MARK: 자동 전환

    private func tick() {
        if Date().timeIntervalSince(refreshedAt) > 1 {
            refreshedAt = Date()
            settings.refresh(chromeConnected: bridge.music != nil)
            note("chrome", "크롬 확장 프로그램 " + (settings.chromeConnected ? "연결됨" : "연결 안 됨"))
            note("meter", "소리 측정 권한 " + (settings.meterGranted ? "허용됨" : "허용되지 않음"))
            note("output", "출력 기기: " + (Audio.currentOutput()?.name ?? "없음"))
        }
        guard settings.setupDone else { return idle("설정을 마쳐 주세요") }
        guard settings.enabled else { return idle("자동 전환 꺼짐") }
        guard settings.allows(Audio.currentOutput()) else { return idle("지정한 기기를 기다리는 중") }
        guard let music = bridge.music else {
            wasActive = false
            listener.stop()
            bridge.send("none")
            return setState("크롬 확장 프로그램 연결을 기다리는 중", icon: "exclamationmark.triangle")
        }
        if !wasActive {
            wasActive = true
            switcher.start(playing: !music.paused)
        }

        // 크롬 소리는 탭을 구분할 수 있는 확장이 알려 준다.
        let running = Audio.runningSources().filter { !Self.isChrome($0.value.id) }
        for s in running.values where settings.apps[s.id] != s.name { settings.apps[s.id] = s.name }
        var names: [String: String] = [:]
        for s in listener.audible(running.filter { settings.delay($0.value.id) >= 0 }) { names[s.id] = s.name }
        if music.others && settings.delay(Switcher.chrome) >= 0 { names[Switcher.chrome] = "Google Chrome" }

        let audible = Dictionary(uniqueKeysWithValues: names.keys.map { ($0, settings.delay($0)) })
        guard switcher.update(audible: audible, now: Date()) else {
            bridge.send("pause")
            let list = names.values.sorted().joined(separator: ", ")
            return setState(list.isEmpty ? "곧 음악을 이어서 재생합니다" : "\(list) 소리 재생 중", icon: "speaker.wave.2")
        }
        bridge.send("play")
        if !music.open {
            if !openedMusic { openedMusic = true; openMusic() }
            setState("YouTube Music을 열어 주세요", icon: "music.note")
        } else if !music.hasSong {
            setState("YouTube Music에서 첫 곡을 골라 주세요", icon: "music.note")
        } else if music.blocked {
            setState("YouTube Music 창을 한 번 클릭해 주세요", icon: "exclamationmark.triangle")
        } else {
            setState("♪ " + music.title, icon: "music.note", log: "음악 재생")
        }
    }

    /// 쉬는 상태로 들어갈 때 한 번 음악을 멈추고, 그 뒤로는 사용자가 직접 틀어도 건드리지 않는다.
    private func idle(_ text: String) {
        if wasActive { pauseUntil = Date().addingTimeInterval(2) }
        wasActive = false
        listener.stop()
        bridge.send(Date() < pauseUntil ? "pause" : "none")
        setState(text, icon: "moon.zzz")
    }

    private static func isChrome(_ id: String) -> Bool {
        id == Switcher.chrome || id.hasPrefix("com.google.Chrome.app.") || id.hasPrefix("com.google.Chrome.helper")
    }

    private func setState(_ text: String, icon: String, log: String? = nil) {
        if stateText != text {
            stateText = text
            let image = NSImage(systemSymbolName: icon, accessibilityDescription: text)
            image?.isTemplate = true
            item.button?.image = image
            item.button?.toolTip = text
        }
        let line = log ?? text
        if line != lastLog { lastLog = line; Log.shared.add(line) }
    }

    /// 값이 바뀐 때에만 기록한다.
    private func note(_ key: String, _ line: String) {
        guard noted[key] != line else { return }
        noted[key] = line
        Log.shared.add(line)
    }

    // MARK: 메뉴

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let state = NSMenuItem(title: stateText, action: nil, keyEquivalent: "")
        state.isEnabled = false
        menu.addItem(state)
        if settings.setupDone && !settings.meterGranted {
            add(menu, "⚠️ 정확한 감지를 위해 소리 측정 허용하기…", #selector(openPrivacy))
        }
        menu.addItem(.separator())
        add(menu, "자동 전환", #selector(toggleEnabled), on: settings.enabled)
        add(menu, "YouTube Music 열기", #selector(openMusic))
        add(menu, "설정…", #selector(openSettings))
        add(menu, "로그인할 때 자동 실행", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "종료", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    private func add(_ menu: NSMenu, _ title: String, _ action: Selector, on: Bool = false) {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: "")
        entry.target = self
        entry.state = on ? .on : .off
        menu.addItem(entry)
    }

    @objc private func toggleEnabled() { settings.enabled.toggle() }

    @objc private func openSettings() {
        settings.refresh(chromeConnected: bridge.music != nil)
        NSApp.activate(ignoringOtherApps: true)
        if !window.isVisible { window.center() }
        window.makeKeyAndOrderFront(nil)
    }

    /// 크롬에 설치된 YouTube Music 앱을 열고, 없으면 크롬 탭으로 연다.
    @objc private func openMusic() {
        let workspace = NSWorkspace.shared
        if let app = workspace.urlForApplication(withBundleIdentifier: Self.musicAppID) {
            workspace.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        } else if let chrome = workspace.urlForApplication(withBundleIdentifier: Switcher.chrome) {
            workspace.open([URL(string: "https://music.youtube.com/")!], withApplicationAt: chrome,
                           configuration: NSWorkspace.OpenConfiguration())
        }
    }

    @objc private func openPrivacy() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
