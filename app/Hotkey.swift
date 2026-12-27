import AppKit
import Carbon

/// 단축키 하나. 키 번호는 자판에서의 자리라 언어를 바꿔도 같다.
struct Shortcut: Equatable {
    var code: UInt32
    var modifiers: UInt32       // Carbon의 cmdKey, controlKey, optionKey, shiftKey

    /// ⌃⌥⌘N. macOS, Windows, 많이 쓰는 앱의 기본 단축키와 겹치지 않는 것을 확인했다. 근거는 CONTRIBUTING.md에 있다.
    static let base = Shortcut(code: UInt32(kVK_ANSI_N), modifiers: UInt32(controlKey | optionKey | cmdKey))

    /// 다른 앱에서 늘 쓰는 ⌘C 같은 것을 빼앗지 않도록, ⌃나 ⌘를 넣어 둘 이상을 함께 눌러야 한다.
    var isAllowed: Bool {
        let held = [cmdKey, controlKey, optionKey, shiftKey].filter { modifiers & UInt32($0) != 0 }
        return held.count >= 2 && modifiers & UInt32(cmdKey | controlKey) != 0
    }

    init(code: UInt32, modifiers: UInt32) { (self.code, self.modifiers) = (code, modifiers) }

    init(_ event: NSEvent) {
        var held = 0
        for (flag, value) in [(NSEvent.ModifierFlags.command, cmdKey), (.control, controlKey), (.option, optionKey), (.shift, shiftKey)] where event.modifierFlags.contains(flag) { held |= value }
        self.init(code: UInt32(event.keyCode), modifiers: UInt32(held))
    }

    var text: String {
        [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")].filter { modifiers & UInt32($0.0) != 0 }.map(\.1).joined() + Self.name(code)
    }

    private static let names: [Int: String] = [
        kVK_Return: "↩", kVK_Tab: "⇥", kVK_Space: "␣", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
        kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]

    /// 지금 자판에서 그 자리에 있는 글자. 한글 자판에서도 영문 글자로 보인다.
    private static func name(_ code: UInt32) -> String {
        if let name = names[Int(code)] { return name }
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "#\(code)" }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var dead: UInt32 = 0, length = 0, letters = [UniChar](repeating: 0, count: 4)
        let status = data.withUnsafeBytes {
            UCKeyTranslate($0.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                           OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, letters.count, &length, &letters)
        }
        let text = String(utf16CodeUnits: letters, count: length).uppercased()
        return status == noErr && !text.trimmingCharacters(in: .controlCharacters).isEmpty ? text : "#\(code)"
    }

    /// macOS가 쓰고 있는 단축키인지.
    var isSystem: Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let keys = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        return keys.contains {
            $0[kHISymbolicHotKeyEnabled] as? Bool == true && ($0[kHISymbolicHotKeyCode] as? NSNumber)?.uint32Value == code
                && ($0[kHISymbolicHotKeyModifiers] as? NSNumber)?.uint32Value == modifiers
        }
    }

    static func selfTest() -> Bool {
        func key(_ code: Int, _ held: Int) -> Shortcut { Shortcut(code: UInt32(code), modifiers: UInt32(held)) }
        let ok = base.isAllowed && base.text == "⌃⌥⌘N" && key(kVK_F5, controlKey | cmdKey).text == "⌃⌘F5"
            && [0, cmdKey, shiftKey, optionKey | shiftKey].allSatisfy { !key(kVK_ANSI_C, $0).isAllowed }
        print("\(ok ? "ok  " : "FAIL") 단축키: 둘 이상을 함께 눌러야 하고 글자로 보인다")
        return ok
    }
}

/// 어떤 앱을 쓰고 있어도 듣는 단축키. 손쉬운 사용 권한이 필요 없는 방법이다.
final class Hotkey: ObservableObject {
    enum Problem: Equatable {
        case weak, taken
        var text: String { self == .weak ? L("shortcut.weak") : L("shortcut.taken") }
    }

    @Published private(set) var problem: Problem?
    @Published private(set) var recording = false
    var onPress: (() -> Void)?
    private var onRecord: ((Shortcut) -> Void)?
    private var registered: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var monitor: Any?
    private(set) var wanted: Shortcut?

    // 눌러 보는 화면에 쓰는 값
    @Published private(set) var lit = false             // 방금 눌려서 표시하는 중
    @Published private(set) var bounce = false
    @Published private(set) var unanswered = false      // 한참 동안 눌리지 않아 도움말을 보인다
    let probes = NSHashTable<NSView>.weakObjects()     // 화면을 바꾸는 동안에는 둘일 수 있다
    var isFront: (NSWindow) -> Bool = { NSApp.isActive && $0.isKeyWindow }
    private var waitingSince: Date?
    private var answered = false
    private var shows = 0

    /// 단축키 칸이 지금 쓰는 창에 보이는지. 그동안에는 눌러도 표시만 한다.
    var isTesting: Bool {
        probes.allObjects.contains { view in
            guard let window = view.window else { return false }
            return !view.isHiddenOrHasHiddenAncestor && !view.visibleRect.isEmpty && isFront(window)
        }
    }

    /// 0.4초마다 불려 등록할 단축키를 맞추고, 눌러 보라고 한 뒤 얼마나 지났는지 본다.
    func sync(_ shortcut: Shortcut?) {
        let testing = isTesting
        // 새 단축키를 기다리다가 다른 앱으로 가면 쓰던 단축키를 되살린다.
        if recording { if testing { return } else { cancel() } }
        // 화면에 다시 왔을 때는 그사이 다른 앱이 놓아주었을 수 있어 한 번 더 해 본다.
        if shortcut != wanted || (testing && waitingSince == nil && problem == .taken) { set(shortcut) }
        if !testing { waitingSince = nil; answered = false } else if waitingSince == nil { waitingSince = Date() }
        let late = testing && shortcut != nil && problem == nil && !answered && waitingSince.map { Date().timeIntervalSince($0) > 10 } == true
        if unanswered != late { unanswered = late }
    }

    /// 눌린 것을 잠깐 표시한다. 표시하는 중에 또 누르면 처음부터 다시 보인다.
    func show() {
        shows += 1
        let now = shows
        (answered, unanswered, lit, bounce) = (true, false, true, true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in self?.bounce = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in if self?.shows == now { self?.lit = false } }
        NSAccessibility.post(element: NSApp.keyWindow ?? NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: L("shortcut.works"), .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }

    /// nil이면 단축키를 쓰지 않는다.
    func set(_ shortcut: Shortcut?) {
        if shortcut != wanted { (waitingSince, answered, lit) = (nil, false, false) }
        wanted = shortcut
        problem = nil
        release()
        if let shortcut, !register(shortcut) { problem = .taken }
    }

    private func register(_ shortcut: Shortcut) -> Bool {
        if handler == nil {
            var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, me in
                Unmanaged<Hotkey>.fromOpaque(me!).takeUnretainedValue().onPress?()
                return noErr
            }, 1, &kind, Unmanaged.passUnretained(self).toOpaque(), &handler)
        }
        return !shortcut.isSystem && RegisterEventHotKey(shortcut.code, shortcut.modifiers, EventHotKeyID(signature: 0x4E53_534B, id: 1), GetApplicationEventTarget(),
                                                         OptionBits(kEventHotKeyExclusive), &registered) == noErr
    }

    private func release() {
        if let registered { UnregisterEventHotKey(registered) }
        registered = nil
    }

    /// 다음에 누르는 키를 새 단축키로 받는다. Esc를 누르면 그만둔다.
    func record(_ done: @escaping (Shortcut) -> Void) {
        guard !recording else { return cancel() }
        recording = true
        problem = nil
        onRecord = done
        release()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.recording else { return event }
            self.take(event)
            return nil
        }
    }

    func take(_ event: NSEvent) {
        let new = Shortcut(event)
        if Int(event.keyCode) == kVK_Escape, new.modifiers == 0 { return cancel() }
        guard new.isAllowed else { problem = .weak; return }
        guard register(new) else { problem = .taken; return }
        release()
        let done = onRecord
        finish()
        done?(new)
    }

    func cancel() {
        guard recording else { return }
        finish()
        set(wanted)
    }

    private func finish() {
        recording = false
        problem = nil
        onRecord = nil
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
