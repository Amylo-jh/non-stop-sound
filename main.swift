import AppKit
import ServiceManagement
import SwiftUI

if Bridge.isRelay { Bridge.relay() }
if CommandLine.arguments.contains("--self-test") {
    let passed = [Switcher.selfTest(), Log.selfTest(), Power.selfTest(), StatusFacts.selfTest(),
                  Reading.selfTest(), SoundLog.selfTest()]
    exit(passed.contains(false) ? 1 : 0)
}
if CommandLine.arguments.contains("--permission") { exit(MeterPermission.ask().rawValue) }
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
    private var soundLog = SoundLog()
    private var limiter = LineLimiter()
    private var readings: [Reading] = []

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
        // 확인용: --log-to 경로. 설정을 바꾸지 않고 로그를 다른 파일에도 적는다.
        if let i = CommandLine.arguments.firstIndex(of: "--log-to"), i + 1 < CommandLine.arguments.count {
            let path = CommandLine.arguments[i + 1]
            FileManager.default.createFile(atPath: path, contents: nil)
            Log.shared.copy = FileHandle(forWritingAtPath: path)
        }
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
            note("meter", "소리 측정 권한: " + MeterPermission.current.text)
            for (key, skipped) in limiter.expired(now: Date()) { Log.shared.add("\(key): 1분 동안 비슷한 기록 \(skipped)줄을 줄였습니다") }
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
            quiet()
            bridge.send("none")
            return setState("크롬 확장 프로그램 연결을 기다리는 중", icon: "exclamationmark.triangle")
        }
        if !wasActive {
            wasActive = true
            switcher.start(playing: !music.paused)
            Log.shared.add("자동 전환 시작: 음악 \(music.paused ? "멈춰 있음" : "재생 중")")
        }
        note("music", "음악 탭: " + (!music.open ? "열려 있지 않음" : !music.hasSong ? "고른 곡 없음"
            : music.blocked ? "크롬이 자동 재생을 막음" : music.paused ? "멈춤" : "재생 중"), limited: "음악 탭")

        // 크롬 소리는 탭을 구분할 수 있는 확장이 알려 준다.
        let running = Audio.runningSources().filter { !Self.isChrome($0.value.id) }
        for s in running.values where settings.apps[s.id] != s.name { settings.apps[s.id] = s.name }
        readings = listener.measure(running)
        if music.others { readings.append(Reading(id: Switcher.chrome, name: "Google Chrome", measure: .tab)) }
        let now = Date()
        for line in soundLog.update(readings, rule: rule, now: now) { Log.shared.add(line) }

        let heard = readings.filter(\.isLoud)
        let names = heard.filter { settings.delay($0.id) >= 0 }      // 무시하는 앱은 메뉴에만 보인다
        let audible = Dictionary(uniqueKeysWithValues: names.map { ($0.id, settings.delay($0.id)) })
        let before = switcher
        var play = switcher.update(audible: audible, now: now)
        if before.musicShouldPlay && !play {
            decide("음악 멈춤: " + soundLog.reason(switcher.blockers, rule: rule))
        } else if !before.musicShouldPlay && play {
            let who = before.blockers.sorted().map { settings.apps[$0] ?? $0 }.joined(separator: ", ")
            decide("음악 재생: \(who.isEmpty ? "다른 소리가" : "\(who) 소리가 그치고") \(SoundLog.seconds(before.resumeDelay)) 동안 \(who.isEmpty ? "없음" : "조용함")")
        }
        let (order, excused) = switcher.order(paused: music.paused, now: now)
        play = switcher.musicShouldPlay
        if !excused.isEmpty {
            let who = excused.sorted().map { settings.apps[$0] ?? $0 }.joined(separator: ", ")
            decide("직접 재생 감지: \(who) 소리가 나도 음악을 계속 재생합니다. 5초 넘게 조용해지면 평소 규칙으로 돌아갑니다")
        }
        note("order", "음악 탭에 지시: " + (order == .play ? "재생" : order == .pause ? "멈춤" : "없음 (직접 트는지 지켜봄)"), limited: "음악 탭에 지시")
        sounding = heard.map { SoundingApp(id: $0.id, name: $0.name, blocking: !play && switcher.blockers.contains($0.id)) }
            .sorted { $0.name < $1.name }
        // 다른 앱 소리를 잴 수 없으면 어떤 상태에서든 알린다.
        let deaf = settings.meterGranted ? "" : " · 다른 앱 소리는 감지 못 함"
        guard play else {
            bridge.send(order.rawValue)
            let list = names.map(\.name).sorted().joined(separator: ", ")
            return setState((list.isEmpty ? "곧 음악을 이어서 재생합니다" : "\(list) 소리 재생 중") + deaf,
                            icon: deaf.isEmpty ? "speaker.wave.2" : "exclamationmark.triangle", log: "")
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
            setState("♪ " + music.title + deaf, icon: deaf.isEmpty ? "music.note" : "exclamationmark.triangle", log: "")
        }
    }

    /// 쉬는 상태로 들어갈 때 한 번 음악을 멈추고, 그 뒤로는 사용자가 직접 틀어도 건드리지 않는다.
    private func idle(_ text: String) {
        if wasActive { pauseUntil = Date().addingTimeInterval(2) }
        wasActive = false
        sounding = nil
        quiet()
        bridge.send(Date() < pauseUntil ? "pause" : "none")
        setState(text, icon: "moon.zzz")
    }

    /// 소리 확인을 쉰다. 열어 둔 출력과 나던 소리도 기록에서 마무리한다.
    private func quiet() {
        listener.stop()
        soundLog = SoundLog()
        guard !readings.isEmpty else { return }
        readings = []
        noted["order"] = nil
        noted["music"] = nil
        Log.shared.add("소리 확인을 쉽니다")
    }

    private func rule(_ id: String) -> String {
        let seconds = settings.delay(id)
        return Settings.delays.first { $0.0 == seconds }?.1 ?? "\(seconds)초 이상"
    }

    private func decide(_ line: String) {
        if limiter.allow("음악 전환", now: Date()) { Log.shared.add(line) }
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
        if line != lastLog { lastLog = line; if !line.isEmpty { Log.shared.add(line) } }
    }

    /// 값이 바뀐 때에만 기록한다.
    private func note(_ key: String, _ line: String, limited: String? = nil) {
        guard noted[key] != line else { return }
        noted[key] = line
        if let limited, !limiter.allow(limited, now: Date()) { return }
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
                                blocked: music?.blocked ?? false, granted: MeterPermission.isGranted, output: output?.name,
                                chosen: settings.allows(output), setupDone: settings.setupDone,
                                power: settings.power(at: Date()), needsRestart: MeterPermission.needsRestart,
                                readings: readings).lines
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
