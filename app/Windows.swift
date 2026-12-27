import AppKit

/// 선택해서 복사할 수 있는 글 창. 로그는 새 줄을 따라가며 보여 준다.
final class TextWindow: NSObject {
    let window: NSWindow
    private let body: LogText
    private let onButton: (() -> Void)?
    private var button: NSButton?

    init(title: String, size: NSSize, font: NSFont, button: String? = nil, onButton: (() -> Void)? = nil) {
        body = LogText(font: font, inset: 10)
        let scroll = body.scroll
        self.onButton = onButton
        window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: true)
        super.init()
        window.title = title
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 360, height: 220)

        let content = NSView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: content.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor),
        ])
        if let button {
            let export = NSButton(title: button, target: self, action: #selector(press))
            self.button = export
            export.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(export)
            NSLayoutConstraint.activate([
                export.topAnchor.constraint(equalTo: scroll.bottomAnchor, constant: 10),
                export.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -12),
                export.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -10),
            ])
        } else {
            scroll.bottomAnchor.constraint(equalTo: content.bottomAnchor).isActive = true
        }
        window.contentView = content
        window.setContentSize(size)
    }

    func show(_ content: String, atEnd: Bool) {
        if !window.isVisible { window.center() }
        window.makeKeyAndOrderFront(nil)
        body.show(content, atEnd: atEnd)
    }

    /// 언어를 바꿨을 때.
    func rename(_ title: String, button: String? = nil) {
        window.title = title
        if let button { self.button?.title = button }
    }

    func append(_ line: String, dropping count: Int) {
        guard window.isVisible || window.isMiniaturized else { return }
        body.append(line, dropping: count)
    }

    @objc private func press() { onButton?() }
}

/// 상태 화면에서 문제 옆에 두는 버튼.
enum StatusFix {
    case chrome, allow, privacy, automation, restart, music, devices, playback
    var title: String {
        switch self {
        case .chrome: return L("status.get_chrome")
        case .allow: return L("meter.allow")
        case .privacy, .automation: return L("common.open_settings")
        case .restart: return L("common.restart")
        case .music: return L("common.open_app", ["app": MusicApp.current.name])
        case .devices: return L("status.choose_device")
        case .playback: return L("status.playback_page")
        }
    }
}

struct StatusLine: Identifiable, Equatable {
    var id: String { name }
    let name: String
    let ok: Bool
    let value: String
    var advice: String? = nil
    var fixes: [StatusFix] = []
}

/// 연결 및 권한 상태를 만드는 데 쓰는, 지금 실제로 확인한 값들.
struct StatusFacts {
    var connected = false
    var spotify: SpotifyPlayer.Status?  // Spotify를 골랐을 때만 값이 있다
    var outdated = false                // 크롬에서 예전 확장이 돌고 있는지
    var open = false
    var hasSong = false
    var blocked = false
    var granted = false
    var output: String?
    var chosen = false
    var setupDone = false
    var power = Power.on
    var needsRestart = false
    var wrongList = false               // 이름이 비슷한 "화면 녹음" 권한만 허용했는지
    var updated = false                 // 업데이트하면서 권한이 풀렸는지
    var canAsk = false                  // macOS가 아직 권한을 묻지 않았는지
    var hasChrome = true
    var readings: [Reading] = []        // 지금 출력을 열어 둔 앱들

    /// 왼쪽 목록에 경고를 붙일지. 직접 끄거나 다른 기기를 쓰는 것은 문제가 아니다.
    /// Spotify를 고르면 크롬 확장은 없어도 된다.
    var needsAttention: Bool { spotify == nil && !connected || outdated || !granted || !open || !hasSong || blocked }

    var lines: [StatusLine] {
        var result: [StatusLine] = []
        result.append(connected
            ? StatusLine(name: L("status.extension"), ok: !outdated, value: outdated ? L("status.extension_old") : L("common.connected"),
                         advice: outdated ? ExtensionUpdate.steps : nil)
            : !hasChrome ? StatusLine(name: L("status.extension"), ok: false, value: L("status.no_chrome"),
                                      advice: L("status.no_chrome_advice"), fixes: [.chrome])
            : StatusLine(name: L("status.extension"), ok: false, value: L("common.not_connected"),
                         advice: L("status.extension_advice")))
        let music = MusicApp.current.name
        if let spotify {
            if !connected { result.removeAll() }
            if spotify != .ready {
                result.append(StatusLine(name: music, ok: false, value: spotify.text, advice: spotify.advice, fixes: spotify == .denied ? [.automation] : spotify == .closed ? [.music] : []))
            } else if !hasSong {
                result.append(StatusLine(name: music, ok: false, value: L("status.music_no_song"), advice: L("status.music_no_song_advice", ["app": music]), fixes: [.music]))
            } else {
                result.append(StatusLine(name: music, ok: true, value: L("status.music_ready")))
            }
        } else if !connected {
            result.append(StatusLine(name: music, ok: false, value: L("status.music_unknown"), advice: L("status.music_unknown_advice")))
        } else if !open {
            result.append(StatusLine(name: music, ok: false, value: L("spotify.closed"), advice: L("status.music_open_advice"), fixes: [.music]))
        } else if !hasSong {
            result.append(StatusLine(name: music, ok: false, value: L("status.music_no_song"), advice: L("status.music_no_song_advice", ["app": music]), fixes: [.music]))
        } else if blocked {
            result.append(StatusLine(name: music, ok: false, value: L("status.music_blocked"), advice: L("status.music_blocked_advice"), fixes: [.music]))
        } else {
            result.append(StatusLine(name: music, ok: true, value: L("status.music_ready")))
        }
        if granted { result.append(StatusLine(name: L("meter.title"), ok: true, value: L("meter.granted"))) }
        else {
            // 없으면 앱이 하는 일의 절반이 멈추므로 맨 위에 둔다.
            result.insert(StatusLine(name: L("meter.title"), ok: false, value: needsRestart ? L("meter.granted_waiting") : L("meter.missing"),
                                     advice: needsRestart ? L("meter.restart_advice")
                                        : [updated ? L("meter.lost_by_update") : nil, L("meter.without"),
                                           wrongList ? MeterPermission.wrongList : MeterPermission.steps].compactMap { $0 }.joined(separator: " "),
                                     fixes: needsRestart ? [.restart] : canAsk ? [.allow, .privacy] : [.privacy, .restart]), at: 0)
        }
        if let output {
            result.append(chosen
                ? StatusLine(name: L("status.output"), ok: true, value: L("status.output_chosen", ["device": output]))
                : StatusLine(name: L("status.output"), ok: false, value: L("status.output_other", ["device": output]),
                             advice: L("status.output_other_advice"), fixes: [.devices]))
        } else {
            result.append(StatusLine(name: L("status.output"), ok: false, value: L("common.none"), advice: L("status.output_none_advice")))
        }
        let auto = L("playback.auto")
        if !setupDone {
            result.append(StatusLine(name: auto, ok: false, value: L("status.not_started"), advice: L("status.not_started_advice")))
        } else {
            switch power {
            case .on: result.append(StatusLine(name: auto, ok: true, value: L("status.auto_on")))
            case .off: result.append(StatusLine(name: auto, ok: false, value: L("status.auto_off"), advice: L("status.auto_off_advice"), fixes: [.playback]))
            case .paused(let end):
                result.append(StatusLine(name: auto, ok: false, value: L("status.auto_paused", ["time": Power.clock(end)]), advice: L("status.auto_paused_advice"), fixes: [.playback]))
            }
        }
        for r in readings where r.measure != .tab {
            if case .failed = r.measure { result.append(StatusLine(name: L("status.open_app", ["app": r.name]), ok: false, value: r.text)) }
            else if r.measure == .waiting { result.append(StatusLine(name: L("status.open_app", ["app": r.name]), ok: true, value: r.text)) }
            else { result.append(StatusLine(name: L("status.open_app", ["app": r.name]), ok: true, value: L("status.open_app_state", ["state": r.state, "level": Sensitivity.text(r.level)]))) }
        }
        return result
    }

    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") 상태: \(label)")
            if !passed { ok = false }
        }
        let good = StatusFacts(connected: true, open: true, hasSong: true, granted: true, output: "A", chosen: true, setupDone: true)
        check(good.lines.count == 5 && good.lines.allSatisfy { $0.ok && $0.advice == nil }, "문제가 없으면 안내도 없다")
        let bad = StatusFacts(power: .off)
        check(bad.lines.count == 5 && bad.lines.allSatisfy { !$0.ok && $0.advice != nil }, "문제마다 할 일을 알려 준다")
        check(!good.needsAttention && bad.needsAttention, "연결이나 권한에 문제가 있으면 목록에 표시한다")
        var old = good
        old.outdated = true
        check(old.needsAttention && old.lines[0].advice?.contains("chrome://extensions") == true && old.lines[1].ok, "예전 확장이면 새로고침 방법을 알려 준다")
        check(bad.lines[0].name == "소리 측정 권한" && bad.lines[0].fixes == [.privacy, .restart], "권한이 없으면 맨 위에 두고 여는 버튼과 다시 켜는 버튼을 보인다")
        var allowed = good
        allowed.granted = false
        allowed.needsRestart = true
        check(allowed.lines[0].fixes == [.restart], "허용한 뒤에는 다시 켜기만 남긴다")
        var updated = bad
        updated.updated = true
        updated.hasChrome = false
        check(updated.lines[0].advice?.hasPrefix("앱을 업데이트하면서") == true && updated.lines[1].fixes == [.chrome], "업데이트로 풀린 것과 크롬이 없는 것을 알려 준다")
        check(bad.lines[2].value == "확인할 수 없음", "연결되지 않으면 음악 상태를 추측하지 않는다")
        var wrong = bad
        (wrong.wrongList, wrong.canAsk) = (true, true)
        check(wrong.lines[0].advice?.contains(MeterPermission.wrongList) == true && wrong.lines[0].fixes == [.allow, .privacy], "비슷한 이름의 다른 권한만 허용한 것을 알려 준다")
        var spotify = good
        (spotify.spotify, spotify.connected) = (.denied, false)
        check(spotify.lines.count == 4 && spotify.lines[0].fixes == [.automation], "Spotify를 고르면 크롬 확장이 없어도 된다")
        spotify.spotify = .ready
        check(!spotify.needsAttention, "Spotify만 준비되면 경고하지 않는다")
        return ok
    }
}
