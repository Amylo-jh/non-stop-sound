import AppKit

// 시험용 앱에만 들어간다. 앱 옆 폴더에 놓인 파일이 시험 신호다.
let testBase = Bundle.main.bundleURL.deletingLastPathComponent()

func testHas(_ name: String) -> Bool {
    FileManager.default.fileExists(atPath: testBase.appendingPathComponent(name).path)
}

/// "other" 파일이 있으면 다른 앱이 소리를 내는 것으로 친다. 내용은 가장 큰 순간의 크기다.
func testOther() -> [Reading] {
    guard testHas("other") else { return [] }
    let text = try? String(contentsOf: testBase.appendingPathComponent("other"), encoding: .utf8)
    return [Reading(id: "other", name: "다른 앱", measure: .peak(text.flatMap(Float.init) ?? 0.5))]
}

/// "mic" 파일에 적힌 앱들이 마이크를 쓰는 것으로 친다. 한 줄에 하나씩 "앱 ID|이름".
func testMicrophone() -> [SoundSource] {
    let text = (try? String(contentsOf: testBase.appendingPathComponent("mic"), encoding: .utf8)) ?? ""
    return text.split(separator: "\n").map { line in
        let parts = line.components(separatedBy: "|")
        return SoundSource(id: parts[0], name: parts.last!)
    }
}

/// "spotify" 파일이 가짜 Spotify의 상태다. 틀고 멈추라는 지시를 받으면 파일을 바꾸고 기록한다.
func testSpotify(_ what: String) -> SpotifyReply {
    let file = testBase.appendingPathComponent("spotify"), log = testBase.appendingPathComponent("spotify.log")
    guard let data = try? Data(contentsOf: file), var reply = try? JSONDecoder().decode(SpotifyReply.self, from: data) else { return SpotifyReply(error: -600) }
    guard what != "poll" else { return reply }
    let old = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
    try? (old + what + "\n").write(to: log, atomically: true, encoding: .utf8)
    reply.state = what == "play" ? "playing" : "paused"
    try? JSONEncoder().encode(reply).write(to: file, options: .atomic)
    return reply
}

/// JSON 파일에서 값 하나를 읽는다. 없으면 빈 글이다.
func testValue(_ file: String, _ key: String) -> String {
    let data = try? Data(contentsOf: testBase.appendingPathComponent(file))
    return data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: String] }?[key] ?? ""
}

func testAbout() -> AboutInfo {
    AboutInfo(introduction: testValue("about", "introduction"), github: testValue("about", "github"), repository: testValue("about", "repository"))
}

/// "device2" 파일이 있으면 출력 기기가 바뀐 것으로 친다.
func testOutput() -> OutputDevice? {
    OutputDevice(uid: testHas("device2") ? "u2" : "u1", name: "시험 기기", kind: .other)
}

/// 메뉴 막대 알림을 밝은 배경과 어두운 배경에 그린다. 색마다 진할 때, 중간, 옅을 때, 사라지는 중.
func testFrames() -> NSImage {
    let sheet = NSImage(size: NSSize(width: 640, height: 260))
    sheet.lockFocus()
    let backgrounds = [NSColor(white: 0.93, alpha: 1), NSColor(srgbRed: 0.13, green: 0.16, blue: 0.21, alpha: 1)]
    let looks = [(1.0, 1.0), (0.5, 1.0), (0.0, 1.0), (1.0, 0.35)]
    for (column, background) in backgrounds.enumerated() {
        background.setFill()
        NSRect(x: column * 320, y: 0, width: 320, height: 260).fill()
        for (row, color) in [RGB.base, "#FFFFE0", "#101018"].enumerated() {
            for (i, look) in looks.enumerated() {
                NoticePlayer.image(icon: "pause.circle.fill", title: row == 1 ? "플레이리스트 끝" : "음악 일시정지됨",
                                   color: RGB(color)!, level: look.0, alpha: look.1)
                    .draw(at: NSPoint(x: column * 320 + 10 + (i % 2) * 150, y: 225 - row * 80 - (i / 2) * 32),
                          from: .zero, operation: .sourceOver, fraction: 1)
            }
        }
    }
    sheet.unlockFocus()
    return sheet
}

func testSave(_ data: Data?, _ name: String) {
    guard let data, let png = NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]) else { return }
    try? png.write(to: testBase.appendingPathComponent(name), options: .atomic)
}

/// 창에서 이름이 맞는 것을 찾아 정한 가로 위치를 진짜 클릭처럼 누른다.
func testButton(_ view: NSView?, _ label: String) -> NSButton? {
    if let button = view as? NSButton, button.title == label { return button }
    for child in view?.subviews ?? [] { if let found = testButton(child, label) { return found } }
    return nil
}

func testClick(_ windows: [NSWindow], _ label: String, _ at: Double) {
    // SwiftUI는 손쉬운 사용 도구가 붙었을 때에만 요소를 만든다.
    NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
    var seen: [String] = []
    func find(_ element: Any, _ depth: Int) -> NSRect? {
        guard depth < 60, let item = element as? NSObject else { return nil }
        func get<T>(_ name: String, _ type: T.Type) -> T? { item.responds(to: Selector((name))) ? item.value(forKey: name) as? T : nil }
        let role = get("accessibilityRole", String.self) ?? "", name = get("accessibilityLabel", String.self) ?? ""
        seen.append("\(role):\(name):\(Int((get("accessibilityFrame", NSValue.self)?.rectValue ?? .zero).width))")
        let frame = get("accessibilityFrame", NSValue.self)?.rectValue ?? .zero
        // 이름을 비우면 기기 줄의 체크 상자. "모든 기기"의 스위치는 좁다.
        if label.isEmpty ? role == "AXCheckBox" && frame.width > 60 : name == label && role == "AXButton" { return frame }
        if let button = item as? NSButtonCell, !label.isEmpty, button.title == label { return frame }      // AppKit 버튼은 이름을 따로 알려 준다
        for child in get("accessibilityChildren", [Any].self) ?? [] { if let found = find(child, depth + 1) { return found } }
        return nil
    }
    var hit: (window: NSWindow, frame: NSRect)?
    for window in windows where hit == nil { hit = find(window, 0).map { (window, $0) } }
    guard let (window, frame) = hit else { return Log.shared.add("시험 클릭: 찾지 못함 \(label) / \(seen.joined(separator: " "))") }
    // 뒤에 있는 앱의 물어보는 창은 첫 클릭을 앞으로 오는 데 써 버린다.
    if window === NSApp.modalWindow, let button = testButton(window.contentView, label) {
        Log.shared.add("시험 클릭: \(label)")
        return button.performClick(nil)
    }
    let point = window.convertPoint(fromScreen: NSPoint(x: frame.minX + frame.width * at, y: frame.midY))
    Log.shared.add("시험 클릭: \(label) 너비 \(Int(frame.width))")
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
        let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                       windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        NSApp.postEvent(event, atStart: false)
    }
}

/// 창에 지금 붙어 있는 최근 기록.
func testPreview(_ window: NSWindow) -> LogPreview? {
    func find(_ view: NSView) -> LogPreview? {
        if let found = view as? LogPreview { return found }
        for child in view.subviews { if let found = find(child) { return found } }
        return nil
    }
    return window.contentView.flatMap(find)
}

/// 키보드 초점이 있는 것의 이름.
func testFocus() -> String {
    guard let item = NSApp.accessibilityFocusedUIElement as? NSObject else { return "없음" }
    func text(_ name: String) -> String { item.responds(to: Selector((name))) ? item.value(forKey: name) as? String ?? "" : "" }
    return "\(text("accessibilityRole")):\(text("accessibilityLabel"))"
}

/// 개발자가 쓰던 앱에서 초점을 빼앗지 않고 키보드를 시험하려고, 뒤에 있어도 앞에 있는 창처럼 답한다.
private final class KeyWindow: NSWindow {
    override var isKeyWindow: Bool { true }
}

func testKey(_ window: NSWindow, _ name: String) {
    if !(window is KeyWindow) {
        object_setClass(window, KeyWindow.self)
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
    }
    if name == "tab" { return window.selectNextKeyView(nil) }
    let (text, code): (String, UInt16) = ["space": (" ", 49), "return": ("\r", 36)][name]!
    for type in [NSEvent.EventType.keyDown, .keyUp] {
        window.sendEvent(NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                          windowNumber: window.windowNumber, context: nil, characters: text,
                                          charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!)
    }
}

/// 첫 설정의 아이콘이 움직이는 중인지.
func testMoving(_ view: NSView?) -> Bool {
    guard let view else { return false }
    return (view as? GuideIcon.IconView)?.isMoving == true || view.subviews.contains { testMoving($0) }
}
