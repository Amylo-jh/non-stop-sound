import AppKit

/// 메뉴 막대 알림에 쓰는 색. "#RRGGBB"로 저장한다.
struct RGB: Equatable {
    var r, g, b: Double         // 0에서 1

    /// 기본값은 밝은 메뉴 막대와 어두운 메뉴 막대에서 모두 눈에 띄는 분홍이다.
    static let base = "#FF3D7F"
    static var presets: [(String, String)] { [(L("playback.pink"), base), (L("playback.orange"), "#FF8A00"), (L("playback.yellow"), "#FFD60A"), (L("playback.green"), "#30D158"), (L("playback.blue"), "#0A84FF"), (L("playback.purple"), "#A259FF")] }
    static let black = RGB(r: 0, g: 0, b: 0), white = RGB(r: 1, g: 1, b: 1)

    init(r: Double, g: Double, b: Double) { (self.r, self.g, self.b) = (r, g, b) }

    init?(_ hex: String) {
        guard hex.count == 7, hex.hasPrefix("#"), let n = Int(hex.dropFirst(), radix: 16) else { return nil }
        self.init(r: Double(n >> 16 & 255) / 255, g: Double(n >> 8 & 255) / 255, b: Double(n & 255) / 255)
    }

    init?(_ color: NSColor) {
        guard let c = color.usingColorSpace(.sRGB) else { return nil }
        self.init(r: min(1, max(0, c.redComponent)), g: min(1, max(0, c.greenComponent)), b: min(1, max(0, c.blueComponent)))
    }

    var hex: String { String(format: "#%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded())) }
    var color: NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }

    /// 사람 눈에 보이는 밝기와 대비 (WCAG).
    var luminance: Double {
        func line(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * line(r) + 0.7152 * line(g) + 0.0722 * line(b)
    }
    func contrast(_ other: RGB) -> Double {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// 이 색 위에서 더 잘 읽히는 글자색.
    var text: RGB { contrast(.black) >= contrast(.white) ? .black : .white }

    func mixed(_ other: RGB, _ amount: Double) -> RGB {
        RGB(r: r + (other.r - r) * amount, g: g + (other.g - g) * amount, b: b + (other.b - b) * amount)
    }

    /// 깜빡일 때 번갈아 보일 색. 글자와 멀어지는 쪽으로 바꿔 계속 읽히게 하고, 이미 아주 밝거나 어두우면 조금 가까워지게 한다.
    var soft: RGB {
        let away = mixed(text == .black ? .white : .black, 0.5)
        return contrast(away) >= 1.35 ? away : mixed(text, text == .black ? 0.35 : 0.3)
    }
}

/// 메뉴 막대 알림의 모양이 시간에 따라 어떻게 바뀌는지.
struct Notice: Equatable {
    static let length = Activity.flash
    static let fade = 0.4
    static let pulses = 3.0

    let since: Date
    let steady: Bool            // macOS의 "움직임 줄이기"를 켰으면 깜빡이지 않는다

    /// level: 0이면 옅은 색, 1이면 고른 색. alpha: 나타나고 사라지는 정도. 끝났으면 nil이다.
    func look(at now: Date) -> (level: Double, alpha: Double)? {
        let t = now.timeIntervalSince(since)
        guard t < Self.length else { return nil }
        if steady { return (1, 1) }
        let alpha = min(1, max(0, t) / Self.fade, (Self.length - t) / Self.fade)
        return (0.5 + 0.5 * cos(2 * .pi * Self.pulses * t / Self.length), alpha)
    }

    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") 메뉴 막대 알림: \(label)")
            if !passed { ok = false }
        }
        check(RGB("#FFFFE0")!.text == .black && RGB("#101018")!.text == .white && RGB("#FFD60A")!.text == .black, "밝은 색에는 검은 글자, 어두운 색에는 흰 글자를 쓴다")
        let steps = stride(from: 0.0, through: 1, by: 0.125)
        let all = steps.flatMap { r in steps.flatMap { g in steps.map { RGB(r: r, g: g, b: $0) } } }
        check(all.allSatisfy { c in [0, 0.25, 0.5, 0.75, 1].allSatisfy { c.mixed(c.soft, $0).contrast(c.text) >= 4.5 } }, "어떤 색을 골라도 깜빡이는 내내 글자가 읽힌다")
        check(all.allSatisfy { $0.contrast($0.soft) >= 1.15 }, "어떤 색을 골라도 깜빡임이 보인다")
        let base = RGB(RGB.base)!
        check(base.contrast(.white) >= 3 && base.contrast(RGB("#1E1E1E")!) >= 3, "기본 색은 밝은 메뉴 막대와 어두운 메뉴 막대에서 모두 눈에 띈다")
        check(RGB("#0A84FF")?.hex == "#0A84FF" && RGB("분홍") == nil && RGB(RGB("#A259FF")!.color)?.hex == "#A259FF", "색을 그대로 저장하고 읽는다")

        let start = Date(timeIntervalSince1970: 100)
        let n = Notice(since: start, steady: false)
        let looks = stride(from: 0.0, to: length, by: 0.05).compactMap { n.look(at: start.addingTimeInterval($0)) }
        let tops = (1..<looks.count - 1).filter { looks[$0].level > looks[$0 - 1].level && looks[$0].level >= looks[$0 + 1].level }.count + 1
        check(looks.count == 100 && tops == 3 && zip(looks, looks.dropFirst()).allSatisfy { abs($0.level - $1.level) < 0.11 && abs($0.alpha - $1.alpha) < 0.14 },
              "5초 동안 세 번, 끊기지 않고 부드럽게 깜빡인다")
        check(n.look(at: start.addingTimeInterval(length)) == nil && looks.last!.alpha < 0.2, "서서히 사라지고 끝난다")
        let s = Notice(since: start, steady: true)
        check(stride(from: 0.0, to: length, by: 0.5).allSatisfy { s.look(at: start.addingTimeInterval($0))! == (1, 1) } && s.look(at: start.addingTimeInterval(length)) == nil,
              "움직임 줄이기를 켰으면 색만 보인다")
        // 알리는 중에 음악이 다시 나오면 보일 글자가 없어지고, 앱은 그때 바로 알림을 멈춘다.
        check(Activity.held(.owner).bar(deaf: false, heldFor: 2).title != "" && Activity.playing("곡").bar(deaf: false, heldFor: 2).title == "", "음악이 다시 나오면 바로 끝난다")
        return ok
    }
}

/// 알림을 메뉴 막대 버튼에 그린다. 글자까지 그림 하나로 그려 너비가 바뀌지 않는다.
final class NoticePlayer {
    private var timer: Timer?
    var isRunning: Bool { timer != nil }

    /// onEnd: 시간이 다 돼서 끝났을 때만 부른다.
    func show(on button: NSStatusBarButton, icon: String, title: String, color: RGB, notice: Notice, onEnd: @escaping () -> Void) {
        stop()
        button.title = ""
        button.imagePosition = .imageOnly
        let draw = { [weak button] (look: (level: Double, alpha: Double)) in
            button?.image = Self.image(icon: icon, title: title, color: color, level: look.level, alpha: look.alpha)
        }
        guard let first = notice.look(at: Date()) else { onEnd(); return }
        draw(first)
        // 깜빡이지 않을 때는 끝나는 때만 기다린다.
        let wait = notice.steady ? max(0.05, Notice.length - Date().timeIntervalSince(notice.since)) : 0.05
        let t = Timer(timeInterval: wait, repeats: true) { [weak self] _ in
            if let look = notice.look(at: Date()) { draw(look); return }
            self?.stop()
            onEnd()
        }
        RunLoop.main.add(t, forMode: .common)       // 메뉴가 열려 있는 동안에도 움직인다
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// 남은 초를 세는 그림. 숫자가 바뀌어도 너비가 그대로다. 색이 없으면 메뉴 막대에 맞춰 macOS가 색을 입힌다.
    static func countdown(_ left: Int, from total: Int, color: RGB?) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.menuBarFont(ofSize: 0).pointSize, weight: .medium)
        func label(_ n: Int, _ color: NSColor) -> NSAttributedString { NSAttributedString(string: L("notice.countdown", ["number": n]), attributes: [.font: font, .foregroundColor: color]) }
        let text = color?.text.color ?? .black, words = label(left, text)
        let widest = label(max(left, total), text).size().width
        let symbol = NSImage(systemSymbolName: "play.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 10, weight: .regular).applying(.init(paletteColors: [text])))
        let mark = symbol?.size ?? .zero, size = NSSize(width: ceil(8 + mark.width + 5 + widest + 8), height: 20)
        let image = NSImage(size: size, flipped: false) { bounds in
            if let color {
                color.color.setFill()
                NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
            }
            symbol?.draw(in: NSRect(x: 8, y: (size.height - mark.height) / 2, width: mark.width, height: mark.height))
            words.draw(at: NSPoint(x: size.width - 8 - words.size().width, y: (size.height - words.size().height) / 2))
            return true
        }
        image.isTemplate = color == nil
        return image
    }

    static func image(icon: String, title: String, color: RGB, level: Double, alpha: Double) -> NSImage {
        let text = color.text.color
        let label = NSAttributedString(string: title, attributes: [.font: NSFont.menuBarFont(ofSize: 0), .foregroundColor: text])
        let symbol = NSImage(systemSymbolName: icon, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 14, weight: .regular).applying(.init(paletteColors: [color.text == .black ? .white : .black, text])))
        let mark = symbol?.size ?? .zero, words = label.size()
        let size = NSSize(width: ceil(8 + mark.width + 5 + words.width + 9), height: 20)
        let image = NSImage(size: size, flipped: false) { bounds in
            let context = NSGraphicsContext.current!.cgContext
            context.setAlpha(alpha)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            color.soft.mixed(color, level).color.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
            symbol?.draw(in: NSRect(x: 8, y: (size.height - mark.height) / 2, width: mark.width, height: mark.height))
            label.draw(at: NSPoint(x: 8 + mark.width + 5, y: (size.height - words.height) / 2))
            context.endTransparencyLayer()
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = title
        return image
    }
}
