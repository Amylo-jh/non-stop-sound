import AppKit
import SwiftUI

/// 로그 창과 로그 화면이 함께 쓰는 글. 맨 아래를 보고 있을 때만 새 줄을 따라 내려간다.
final class LogText: NSObject {
    let scroll = NSTextView.scrollableTextView()
    var text: NSTextView { scroll.documentView as! NSTextView }
    /// 맨 아래를 보고 있는지가 바뀌면 부른다.
    var onFollow: ((Bool) -> Void)?
    private(set) var follows = true { didSet { if follows != oldValue { onFollow?(follows) } } }
    private let style: [NSAttributedString.Key: Any]
    private var size = NSSize.zero

    init(font: NSFont, inset: CGFloat) {
        style = [.font: font, .foregroundColor: NSColor.textColor]
        super.init()
        text.isEditable = false
        text.isRichText = false
        text.textContainerInset = NSSize(width: inset, height: inset)
        // 줄의 높이를 어림하지 않고 정확히 재야 맨 아래까지 내려간다.
        text.layoutManager?.allowsNonContiguousLayout = false
        scroll.contentView.postsBoundsChangedNotifications = true
        scroll.contentView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(resized), name: NSView.frameDidChangeNotification, object: scroll.contentView)
        NotificationCenter.default.addObserver(self, selector: #selector(moved), name: NSView.boundsDidChangeNotification, object: scroll.contentView)
    }

    func show(_ content: String, atEnd: Bool) {
        text.textStorage?.setAttributedString(NSAttributedString(string: content, attributes: style))
        follows = atEnd
        if atEnd { toEnd() }
    }

    /// 앞의 count줄을 지우고 끝에 한 줄을 붙인다.
    func append(_ line: String, dropping count: Int) {
        guard let storage = text.textStorage else { return }
        let follow = follows
        storage.beginEditing()
        if count > 0 {
            var end = 0
            let all = storage.string as NSString
            for _ in 0..<count { end = NSMaxRange(all.lineRange(for: NSRange(location: end, length: 0))) }
            storage.deleteCharacters(in: NSRange(location: 0, length: end))
        }
        storage.append(NSAttributedString(string: line + "\n", attributes: style))
        storage.endEditing()
        if follow { toEnd() }
    }

    func toEnd() {
        follows = true
        if let container = text.textContainer { text.layoutManager?.ensureLayout(for: container) }
        text.scrollToEndOfDocument(nil)
    }

    @objc private func moved() {
        // 크기가 바뀌면서 움직인 것은 사용자가 올려 본 것이 아니다. 그때는 resized가 맞춘다.
        guard scroll.contentView.bounds.size == size else { return }
        follows = scroll.contentView.bounds.maxY >= text.frame.maxY - 30
    }

    @objc private func resized() {
        size = scroll.contentView.bounds.size
        guard follows else { return }
        DispatchQueue.main.async { [weak self] in if self?.follows == true { self?.toEnd() } }
    }
}

/// 로그 화면 아래쪽의 최근 기록. 화면이 보이지 않는 동안에는 아무것도 하지 않고, 다시 보일 때 새로 읽는다.
final class LogPreview: NSView {
    static let limit = 300
    private let log: Log
    private let body = LogText(font: .monospacedSystemFont(ofSize: 11, weight: .regular), inset: 6)
    private let empty = NSTextField(labelWithString: L("log_page.empty"))
    private let back = NSButton(title: L("log_page.to_bottom"), target: nil, action: nil)
    private var count = 0
    private var stale = true

    var string: String { body.text.string }
    var follows: Bool { body.follows }
    var text: NSTextView { body.text }

    init(log: Log = .shared) {
        self.log = log
        super.init(frame: .zero)
        body.scroll.borderType = .noBorder
        body.text.setAccessibilityLabel(L("log_page.recent"))
        empty.textColor = .secondaryLabelColor
        back.image = NSImage(systemSymbolName: "arrow.down", accessibilityDescription: nil)
        back.imagePosition = .imageLeading
        back.bezelStyle = .rounded
        back.controlSize = .small
        back.target = self
        back.action = #selector(toEnd)
        back.isHidden = true
        body.onFollow = { [weak self] in self?.back.isHidden = $0 }
        for view in [body.scroll, empty, back] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            body.scroll.topAnchor.constraint(equalTo: topAnchor), body.scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            body.scroll.leadingAnchor.constraint(equalTo: leadingAnchor), body.scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            empty.centerXAnchor.constraint(equalTo: centerXAnchor), empty.centerYAnchor.constraint(equalTo: centerYAnchor),
            back.centerXAnchor.constraint(equalTo: centerXAnchor), back.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
        ])
    }

    required init?(coder: NSCoder) { fatalError("쓰지 않음") }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        log.watchers[ObjectIdentifier(self)] = nil
        stale = true
        guard let window else { return }
        log.watchers[ObjectIdentifier(self)] = { [weak self] in self?.add($0) }
        NotificationCenter.default.addObserver(self, selector: #selector(seen), name: NSWindow.didChangeOcclusionStateNotification, object: window)
        reload()
    }

    @objc private func seen() { if stale, window?.isVisible == true { reload() } }
    @objc private func toEnd() { body.toEnd() }

    private func reload() {
        let lines = log.recent(Self.limit)
        count = lines.count
        stale = false
        empty.isHidden = count > 0
        body.show(lines.map { $0 + "\n" }.joined(), atEnd: true)
    }

    private func add(_ line: String) {
        guard window?.isVisible == true else { stale = true; return }
        guard !stale else { return reload() }
        let dropped = count == Self.limit ? 1 : 0
        count += 1 - dropped
        empty.isHidden = true
        body.append(line, dropping: dropped)
    }
}

struct RecentLog: NSViewRepresentable {
    func makeNSView(context: Context) -> LogPreview { LogPreview() }
    func updateNSView(_ view: LogPreview, context: Context) {}
}
