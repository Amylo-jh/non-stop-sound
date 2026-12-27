import AppKit
import ServiceManagement
import SwiftUI

if Bridge.isRelay { Bridge.relay() }
if CommandLine.arguments.contains("--self-test") {
    let passed = [Switcher.selfTest(), Log.selfTest(), Power.selfTest(), StatusFacts.selfTest()]
    exit(passed.contains(false) ? 1 : 0)
}
if CommandLine.arguments.contains("--list") {
    for d in Audio.outputDevices() { print("출력 기기:", d.name, d.kind.rawValue, d == Audio.currentOutput() ? "(현재)" : "") }
    for s in Set(Audio.runningSources().values) { print("출력을 열어 둔 앱:", s.name, s.id) }
    exit(0)
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private static let musicAppID = "com.google.Chrome.app.cinhimbnkkaeohfgghhklpknlkffjgod"

    let settings = Settings()
    private let bridge = Bridge()
    private let listener = Listener()
    private var switcher = Switcher()

    private var window: NSWindow!
    private(set) lazy var guideWindow = TextWindow(title: "사용법", size: NSSize(width: 520, height: 460), font: .systemFont(ofSize: 13))
    private(set) lazy var logWindow = TextWindow(title: "로그", size: NSSize(width: 640, height: 420),
                                                 font: .monospacedSystemFont(ofSize: 11, weight: .regular),
                                                 button: "내보내기…") { [weak self] in self?.exportLog() }
    private let statusModel = StatusModel()
    private(set) lazy var statusWindow: NSWindow = {
        let w = NSWindow(contentViewController: NSHostingController(rootView: StatusView(model: statusModel)))
        w.title = "연결 및 권한 상태"
        w.styleMask = [.titled, .closable, .miniaturizable]
        w.isReleasedWhenClosed = false
        return w
    }()
    private var item: NSStatusItem!
    private var timer: Timer?
    private var activity: NSObjectProtocol?

    private var wasActive = false
    private var pauseUntil = Date.distantPast
    private var openedMusic = false
    private var refreshedAt = Date.distantPast
    private(set) var stateText = ""
    /// 지금 소리가 나는 앱들. 소리를 확인하지 않는 동안에는 nil이다.
    private(set) var sounding: [SoundingApp]?
    private var lastLog = ""
    private var noted: [String: String] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(settings: settings) { [weak self] in
            self?.settings.setupDone = true
            self?.window.close()
        }))
        window.title = "Non-Stop Sound"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        NSWindow.allowsAutomaticWindowTabbing = false
        NSApp.mainMenu = makeMainMenu()

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.menu = LiveMenu { [weak self] in self?.statusItems() ?? [] }
        Log.shared.onAdd = { [weak self] in self?.logWindow.append($0, dropping: $1) }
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
            if statusWindow.isVisible { refreshStatus() }
        }
        guard settings.setupDone else { return idle("설정을 마쳐 주세요") }
        switch settings.power(at: Date()) {
        case .on: break
        case .off: return idle("자동 전환 꺼짐")
        case .paused(let end): return idle("\(Power.clock(end))까지 자동 전환 꺼짐")
        }
        guard settings.allows(Audio.currentOutput()) else { return idle("지정한 기기를 기다리는 중") }
        guard let music = bridge.music else {
            wasActive = false
            sounding = nil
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
        for s in listener.audible(running) { names[s.id] = s.name }
        if music.others { names[Switcher.chrome] = "Google Chrome" }
        let heard = names
        names = names.filter { settings.delay($0.key) >= 0 }      // 무시하는 앱은 메뉴에만 보인다

        let audible = Dictionary(uniqueKeysWithValues: names.keys.map { ($0, settings.delay($0)) })
        let play = switcher.update(audible: audible, now: Date())
        sounding = heard.map { SoundingApp(id: $0.key, name: $0.value, blocking: !play && names[$0.key] != nil && switcher.blockers.contains($0.key)) }
            .sorted { $0.name < $1.name }
        guard play else {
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
        sounding = nil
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

    // MARK: 창

    /// 설정 창이 열려 있는 동안에만 화면 위쪽에 앱 메뉴를 보인다.
    func openSettings() {
        settings.refresh(chromeConnected: bridge.music != nil)
        NSApp.setActivationPolicy(.regular)
        // 정책이 바뀐 다음 차례에 활성화해야 위쪽 메뉴가 비어 보이지 않는다.
        DispatchQueue.main.async { [self] in
            NSApp.activate(ignoringOtherApps: true)
            if window.isMiniaturized { window.deminiaturize(nil) }
            else if !window.isVisible { window.center() }
            window.makeKeyAndOrderFront(nil)
        }
        // 막 켜졌을 때는 활성화가 무시되기도 한다. 그러면 위쪽 메뉴가 바뀌지 않으므로 한 번만 더 한다.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [self] in
            guard window.isVisible, NSWorkspace.shared.menuBarOwningApplication != .current else { return }
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard notification.object as? NSWindow === window else { return }
        DispatchQueue.main.async { [self] in
            if !window.isVisible && !window.isMiniaturized { NSApp.setActivationPolicy(.accessory) }
        }
    }

    func refreshStatus() {
        let output = Audio.currentOutput(), music = bridge.music
        let lines = StatusFacts(connected: music != nil, open: music?.open ?? false, hasSong: music?.hasSong ?? false,
                                blocked: music?.blocked ?? false, granted: MeterPermission.granted, output: output?.name,
                                chosen: settings.allows(output), setupDone: settings.setupDone,
                                power: settings.power(at: Date())).lines
        if lines != statusModel.lines { statusModel.lines = lines }
    }

    /// 크롬에 설치된 YouTube Music 앱을 열고, 없으면 크롬 탭으로 연다.
    func openMusic() {
        let workspace = NSWorkspace.shared
        if let app = workspace.urlForApplication(withBundleIdentifier: Self.musicAppID) {
            workspace.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        } else if let chrome = workspace.urlForApplication(withBundleIdentifier: Switcher.chrome) {
            workspace.open([URL(string: "https://music.youtube.com/")!], withApplicationAt: chrome,
                           configuration: NSWorkspace.OpenConfiguration())
        }
    }

    func openPrivacy() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }

    func toggleLogin() {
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
