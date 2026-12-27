import AppKit
import SwiftUI

/// 선택해서 복사할 수 있는 글 창. 로그는 새 줄을 따라가며 보여 준다.
final class TextWindow: NSObject {
    let window: NSWindow
    private let text: NSTextView
    private let onButton: (() -> Void)?
    private let style: [NSAttributedString.Key: Any]

    init(title: String, size: NSSize, font: NSFont, button: String? = nil, onButton: (() -> Void)? = nil) {
        let scroll = NSTextView.scrollableTextView()
        text = scroll.documentView as! NSTextView
        style = [.font: font, .foregroundColor: NSColor.textColor]
        self.onButton = onButton
        window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: true)
        super.init()
        text.isEditable = false
        text.isRichText = false
        text.textContainerInset = NSSize(width: 10, height: 10)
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

    var string: String { text.string }

    func show(_ content: String, atEnd: Bool) {
        text.textStorage?.setAttributedString(NSAttributedString(string: content, attributes: style))
        if !window.isVisible { window.center() }
        window.makeKeyAndOrderFront(nil)
        if atEnd { text.scrollToEndOfDocument(nil) }
    }

    /// 맨 아래를 보고 있을 때만 따라 내려간다.
    func append(_ line: String, dropping count: Int) {
        guard window.isVisible || window.isMiniaturized, let storage = text.textStorage else { return }
        let follows = text.visibleRect.maxY >= text.bounds.maxY - 30
        storage.beginEditing()
        if count > 0 {
            var end = 0
            let all = storage.string as NSString
            for _ in 0..<count { end = NSMaxRange(all.lineRange(for: NSRange(location: end, length: 0))) }
            storage.deleteCharacters(in: NSRange(location: 0, length: end))
        }
        storage.append(NSAttributedString(string: line + "\n", attributes: style))
        storage.endEditing()
        if follows { text.scrollToEndOfDocument(nil) }
    }

    @objc private func press() { onButton?() }
}

struct StatusLine: Identifiable, Equatable {
    let id: String
    let ok: Bool
    let value: String
    var advice: String? = nil
}

/// 연결 및 권한 상태를 만드는 데 쓰는, 지금 실제로 확인한 값들.
struct StatusFacts {
    var connected = false
    var open = false
    var hasSong = false
    var blocked = false
    var granted = false
    var output: String?
    var chosen = false
    var setupDone = false
    var power = Power.on
    var needsRestart = false
    var readings: [Reading] = []        // 지금 출력을 열어 둔 앱들

    var lines: [StatusLine] {
        var result: [StatusLine] = []
        result.append(connected
            ? StatusLine(id: "크롬 확장 프로그램", ok: true, value: "연결됨")
            : StatusLine(id: "크롬 확장 프로그램", ok: false, value: "연결 안 됨",
                         advice: "크롬이 켜져 있는지 확인하고, 처음이면 설정 창의 순서대로 확장 프로그램을 추가해 주세요."))
        let music = "YouTube Music"
        if !connected {
            result.append(StatusLine(id: music, ok: false, value: "확인할 수 없음", advice: "크롬 확장 프로그램이 연결되면 확인할 수 있습니다."))
        } else if !open {
            result.append(StatusLine(id: music, ok: false, value: "열려 있지 않음", advice: "재생 메뉴에서 YouTube Music을 열어 주세요."))
        } else if !hasSong {
            result.append(StatusLine(id: music, ok: false, value: "열려 있지만 고른 곡이 없음", advice: "YouTube Music에서 곡을 하나 재생해 주세요."))
        } else if blocked {
            result.append(StatusLine(id: music, ok: false, value: "크롬이 자동 재생을 막음", advice: "YouTube Music 창을 한 번 클릭해 주세요."))
        } else {
            result.append(StatusLine(id: music, ok: true, value: "열려 있고 곡이 준비됨"))
        }
        result.append(granted
            ? StatusLine(id: "소리 측정 권한", ok: true, value: "허용됨")
            : StatusLine(id: "소리 측정 권한", ok: false, value: needsRestart ? "허용됨, 아직 적용 안 됨" : "허용되지 않음",
                         advice: needsRestart ? "앱을 종료하고 다시 켜 주세요."
                            : "지금은 다른 앱 소리에 음악을 멈추지 않습니다. 시스템 설정의 시스템 오디오 녹음에서 허용한 뒤 앱을 다시 켜 주세요."))
        if let output {
            result.append(chosen
                ? StatusLine(id: "출력 기기", ok: true, value: "\(output) (고른 기기)")
                : StatusLine(id: "출력 기기", ok: false, value: "\(output) (고르지 않은 기기)",
                             advice: "이 기기에서도 쓰려면 기기 메뉴에서 선택해 주세요."))
        } else {
            result.append(StatusLine(id: "출력 기기", ok: false, value: "없음", advice: "소리를 들을 기기를 연결해 주세요."))
        }
        let auto = "자동 전환"
        if !setupDone {
            result.append(StatusLine(id: auto, ok: false, value: "아직 시작하지 않음", advice: "설정 창에서 시작하기를 눌러 주세요."))
        } else {
            switch power {
            case .on: result.append(StatusLine(id: auto, ok: true, value: "켜짐"))
            case .off: result.append(StatusLine(id: auto, ok: false, value: "꺼짐", advice: "재생 메뉴에서 자동 전환을 켜 주세요."))
            case .paused(let end):
                result.append(StatusLine(id: auto, ok: false, value: "\(Power.clock(end))까지 꺼짐", advice: "바로 쓰려면 재생 메뉴에서 지금 다시 켜기를 눌러 주세요."))
            }
        }
        for r in readings where r.measure != .tab {
            if case .failed = r.measure { result.append(StatusLine(id: "출력을 열어 둔 앱: \(r.name)", ok: false, value: r.text)) }
            else if r.measure == .waiting { result.append(StatusLine(id: "출력을 열어 둔 앱: \(r.name)", ok: true, value: r.text)) }
            else { result.append(StatusLine(id: "출력을 열어 둔 앱: \(r.name)", ok: true, value: r.isLoud ? "소리 남 (\(r.text))" : "조용함 (\(r.text))")) }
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
        check(bad.lines[1].value == "확인할 수 없음", "연결되지 않으면 음악 상태를 추측하지 않는다")
        return ok
    }
}

final class StatusModel: ObservableObject { @Published var lines: [StatusLine] = [] }

struct StatusView: View {
    @ObservedObject var model: StatusModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(model.lines) { line in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: line.ok ? "checkmark.circle.fill" : "exclamationmark.circle")
                        .foregroundStyle(line.ok ? Color.green : Color.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line.id).font(.caption).foregroundStyle(.secondary)
                        Text(line.value)
                        if let advice = line.advice {
                            Text(advice).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .padding(20)
        .frame(width: 420, alignment: .leading)
    }
}
