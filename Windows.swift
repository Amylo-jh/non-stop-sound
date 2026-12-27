import AppKit

/// 선택해서 복사할 수 있는 글 창. 로그는 새 줄을 따라가며 보여 준다.
final class TextWindow: NSObject {
    let window: NSWindow
    private let body: LogText
    private let onButton: (() -> Void)?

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

    func append(_ line: String, dropping count: Int) {
        guard window.isVisible || window.isMiniaturized else { return }
        body.append(line, dropping: count)
    }

    @objc private func press() { onButton?() }
}

/// 상태 화면에서 문제 옆에 두는 버튼.
enum StatusFix: String {
    case chrome = "크롬 받기", privacy = "설정 열기", restart = "다시 켜기", music = "YouTube Music 열기", devices = "기기 고르기", playback = "재생 화면"
}

struct StatusLine: Identifiable, Equatable {
    let id: String
    let ok: Bool
    let value: String
    var advice: String? = nil
    var fixes: [StatusFix] = []
}

/// 연결 및 권한 상태를 만드는 데 쓰는, 지금 실제로 확인한 값들.
struct StatusFacts {
    var connected = false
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
    var updated = false                 // 업데이트하면서 권한이 풀렸는지
    var hasChrome = true
    var readings: [Reading] = []        // 지금 출력을 열어 둔 앱들

    /// 왼쪽 목록에 경고를 붙일지. 직접 끄거나 다른 기기를 쓰는 것은 문제가 아니다.
    var needsAttention: Bool { !connected || outdated || !granted || !open || !hasSong || blocked }

    var lines: [StatusLine] {
        var result: [StatusLine] = []
        result.append(connected
            ? StatusLine(id: "크롬 확장 프로그램", ok: !outdated, value: outdated ? "연결됨, 새로고침 필요" : "연결됨",
                         advice: outdated ? ExtensionUpdate.steps : nil)
            : !hasChrome ? StatusLine(id: "크롬 확장 프로그램", ok: false, value: "Google Chrome이 없음",
                                      advice: "이 앱은 크롬에서 연 YouTube Music을 다룹니다. 크롬을 설치한 뒤 아래 순서대로 확장 프로그램을 추가해 주세요.", fixes: [.chrome])
            : StatusLine(id: "크롬 확장 프로그램", ok: false, value: "연결 안 됨",
                         advice: "크롬이 켜져 있는지 확인하고, 처음이면 아래 순서대로 추가해 주세요."))
        let music = "YouTube Music"
        if !connected {
            result.append(StatusLine(id: music, ok: false, value: "확인할 수 없음", advice: "크롬 확장 프로그램이 연결되면 확인할 수 있습니다."))
        } else if !open {
            result.append(StatusLine(id: music, ok: false, value: "열려 있지 않음", advice: "YouTube Music을 열어 주세요.", fixes: [.music]))
        } else if !hasSong {
            result.append(StatusLine(id: music, ok: false, value: "열려 있지만 고른 곡이 없음", advice: "YouTube Music에서 곡을 하나 재생해 주세요.", fixes: [.music]))
        } else if blocked {
            result.append(StatusLine(id: music, ok: false, value: "크롬이 자동 재생을 막음", advice: "YouTube Music 창을 한 번 클릭해 주세요.", fixes: [.music]))
        } else {
            result.append(StatusLine(id: music, ok: true, value: "열려 있고 곡이 준비됨"))
        }
        if granted { result.append(StatusLine(id: "소리 측정 권한", ok: true, value: "허용됨")) }
        else {
            // 없으면 앱이 하는 일의 절반이 멈추므로 맨 위에 둔다.
            result.insert(StatusLine(id: "소리 측정 권한", ok: false, value: needsRestart ? "허용됨, 아직 적용 안 됨" : "허용되지 않음",
                                     advice: needsRestart ? "앱을 다시 켜면 다른 앱 소리에도 음악을 멈춥니다."
                                        : (updated ? "앱을 업데이트하면서 macOS가 권한을 풀었습니다. " : "") + "지금은 다른 앱에서 소리가 나도 음악을 멈추지 못하고, 민감도 설정도 쓰이지 않습니다. 시스템 설정의 '시스템 오디오 녹음'에서 Non-Stop Sound를 켠 뒤 다시 켜기를 눌러 주세요. 이미 켜져 있으면 껐다 켜 주세요.",
                                     fixes: needsRestart ? [.restart] : [.privacy, .restart]), at: 0)
        }
        if let output {
            result.append(chosen
                ? StatusLine(id: "출력 기기", ok: true, value: "\(output) (고른 기기)")
                : StatusLine(id: "출력 기기", ok: false, value: "\(output) (고르지 않은 기기)",
                             advice: "이 기기에서도 쓰려면 기기 화면에서 골라 주세요.", fixes: [.devices]))
        } else {
            result.append(StatusLine(id: "출력 기기", ok: false, value: "없음", advice: "소리를 들을 기기를 연결해 주세요."))
        }
        let auto = "자동 전환"
        if !setupDone {
            result.append(StatusLine(id: auto, ok: false, value: "아직 시작하지 않음", advice: "시작하기를 눌러 주세요."))
        } else {
            switch power {
            case .on: result.append(StatusLine(id: auto, ok: true, value: "켜짐"))
            case .off: result.append(StatusLine(id: auto, ok: false, value: "꺼짐", advice: "쓰려면 자동 전환을 켜 주세요.", fixes: [.playback]))
            case .paused(let end):
                result.append(StatusLine(id: auto, ok: false, value: "\(Power.clock(end))까지 꺼짐", advice: "바로 쓰려면 지금 다시 켜기를 눌러 주세요.", fixes: [.playback]))
            }
        }
        for r in readings where r.measure != .tab {
            if case .failed = r.measure { result.append(StatusLine(id: "출력을 열어 둔 앱: \(r.name)", ok: false, value: r.text)) }
            else if r.measure == .waiting { result.append(StatusLine(id: "출력을 열어 둔 앱: \(r.name)", ok: true, value: r.text)) }
            else { result.append(StatusLine(id: "출력을 열어 둔 앱: \(r.name)", ok: true, value: "\(r.state), 기준 \(Sensitivity.text(r.level)) 이상")) }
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
        check(bad.lines[0].id == "소리 측정 권한" && bad.lines[0].fixes == [.privacy, .restart], "권한이 없으면 맨 위에 두고 여는 버튼과 다시 켜는 버튼을 보인다")
        var allowed = good
        allowed.granted = false
        allowed.needsRestart = true
        check(allowed.lines[0].fixes == [.restart], "허용한 뒤에는 다시 켜기만 남긴다")
        var updated = bad
        updated.updated = true
        updated.hasChrome = false
        check(updated.lines[0].advice?.hasPrefix("앱을 업데이트하면서") == true && updated.lines[1].fixes == [.chrome], "업데이트로 풀린 것과 크롬이 없는 것을 알려 준다")
        check(bad.lines[2].value == "확인할 수 없음", "연결되지 않으면 음악 상태를 추측하지 않는다")
        return ok
    }
}
