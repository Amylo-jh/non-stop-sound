import SwiftUI

/// macOS의 "동작 줄이기"를 켰는지. 켰으면 아무것도 움직이지 않는다.
enum Motion {
    static var reduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}

/// 첫 설정의 진행 목록에서 한 단계의 상태.
struct GuideProgress: Equatable {
    enum State { case done, skipped, current, ahead }
    let step: GuideStep
    let state: State

    /// ready: 그 단계에서 할 일이 이 맥에서 이미 끝났는지. 고르기만 하는 단계는 늘 끝난 것으로 치지 않고, 지나와야 끝난 것이다.
    static func list(at current: GuideStep, ready: (GuideStep) -> Bool) -> [GuideProgress] {
        GuideStep.allCases.map { step in
            let state: State = step == current ? .current
                : step.needsWork ? (ready(step) ? .done : step.rawValue < current.rawValue ? .skipped : .ahead)
                : step.rawValue < current.rawValue ? .done : .ahead
            return GuideProgress(step: step, state: state)
        }
    }

    /// 앞으로 할 단계의 수. 확인만 하는 마지막 단계는 세지 않는다.
    static func left(_ list: [GuideProgress]) -> Int { list.filter { $0.state == .ahead && $0.step != .done }.count }

    static func selfTest() -> Bool {
        var ok = true
        func check(_ passed: Bool, _ label: String) {
            print("\(passed ? "ok  " : "FAIL") 첫 설정 목록: \(label)")
            if !passed { ok = false }
        }
        func states(_ current: GuideStep, _ ready: Set<GuideStep>) -> [State] { list(at: current) { ready.contains($0) }.map(\.state) }
        check(states(.language, []) == [.current, .ahead, .ahead, .ahead, .ahead, .ahead, .ahead, .ahead] && left(list(at: .language) { _ in false }) == 6, "처음에는 모두 남아 있다")
        check(states(.language, [.connect, .sound]) == [.current, .ahead, .done, .ahead, .done, .ahead, .ahead, .ahead] && left(list(at: .language) { _ in true }) == 4,
              "이 맥에서 이미 끝난 것은 앞에 있어도 끝난 것으로 보인다")
        check(states(.calls, [.sound]) == [.done, .done, .skipped, .done, .done, .current, .ahead, .ahead], "하지 않고 넘어간 것은 끝난 것과 다르게 보인다")
        check(states(.done, [.connect, .sound]).dropLast().allSatisfy { $0 == .done } && left(list(at: .done) { _ in false }) == 0, "끝에서는 남은 것이 없다")
        check(GuideStep.connect.todo(.spotify) != GuideStep.connect.todo(.youtube), "Spotify를 고르면 크롬 대신 Spotify를 허용하라고 한다")
        return ok
    }
}

extension GuideStep {
    /// 고르는 것만으로 끝나지 않고 다른 곳에서 할 일이 있는 단계.
    var needsWork: Bool { self == .connect || self == .sound }
    var isOptional: Bool { self == .calls || self == .shortcut }
    var name: String { self == .done ? L("guide.finish") : title }

    /// 그 단계에서 할 일. 진행 목록에 짧게 보인다.
    func todo(_ player: MusicApp) -> String {
        switch self {
        case .language: return L("guide.language_about")
        case .player: return L("guide.todo_player")
        case .connect: return player == .spotify ? L("guide.todo_spotify") : L("guide.todo_chrome")
        case .devices: return L("guide.todo_devices")
        case .sound: return L("guide.todo_sound")
        case .calls: return L("guide.todo_calls")
        case .shortcut: return L("guide.todo_shortcut")
        case .done: return L("guide.todo_finish")
        }
    }
}

/// 왼쪽의 진행 목록. 끝난 것, 지금 하는 것, 남은 것과 할 일을 보인다.
struct GuideList: View {
    let list: [GuideProgress]
    let player: MusicApp

    private var left: Int { GuideProgress.left(list) }
    private var step: Int { (list.firstIndex { $0.state == .current } ?? 0) + 1 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 9) {
                Text(left > 0 ? L("guide.left", ["number": left]) : L("guide.none_left")).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    .accessibilityLabel(L("guide.progress", ["total": list.count, "step": step]) + ", " + (left > 0 ? L("guide.left", ["number": left]) : L("guide.none_left")))
                ForEach(list, id: \.step) { row($0) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 14)
        }
        .frame(width: 196)
        .background(Color.primary.opacity(0.035))
        .animation(Motion.reduced ? nil : .easeOut(duration: 0.25), value: list)
    }

    private func row(_ one: GuideProgress) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            mark(one).frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(one.step.name).font(.callout.weight(one.state == .current ? .semibold : .regular))
                    .foregroundStyle(one.state == .current ? Color.primary : Color.secondary)
                if let note = note(one) { Text(note).font(.caption).foregroundStyle(.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([one.step.name, spoken(one), one.state == .ahead ? note(one) : nil].compactMap { $0 }.joined(separator: ", "))
    }

    private func note(_ one: GuideProgress) -> String? {
        switch one.state {
        case .ahead: return one.step.isOptional ? L("guide.optional", ["what": one.step.todo(player)]) : one.step.todo(player)
        case .skipped: return L("guide.skipped")
        case .done, .current: return nil
        }
    }

    private func spoken(_ one: GuideProgress) -> String? {
        switch one.state {
        case .done: return L("guide.finished")
        case .current: return L("guide.now")
        case .skipped: return L("guide.skipped")
        case .ahead: return nil
        }
    }

    @ViewBuilder private func mark(_ one: GuideProgress) -> some View {
        switch one.state {
        case .done:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.green)
                .transition(Motion.reduced ? .identity : .scale(scale: 0.3).combined(with: .opacity))
        case .skipped: Image(systemName: "minus.circle").foregroundStyle(.secondary)
        case .current: Image(systemName: "circle.inset.filled").foregroundStyle(Color.accentColor)
        case .ahead: Image(systemName: "circle").foregroundStyle(.tertiary)
        }
    }
}

/// 첫 화면과 마지막 화면 위의 인사. 바탕은 기본 아이콘의 보라, 분홍, 살구색이다.
struct GuideHero: View {
    let icon: NSImage
    let title: String
    let text: String
    var finished = false

    var body: some View {
        HStack(spacing: 18) {
            GuideIcon(image: icon, finished: finished).frame(width: 92, height: 92).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(.title.bold()).accessibilityAddTraits(.isHeader)
                Text(text).foregroundStyle(Color.primary.opacity(0.8))
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: [Color(red: 0.55, green: 0.45, blue: 0.95), Color(red: 0.93, green: 0.48, blue: 0.72), Color(red: 0.97, green: 0.66, blue: 0.53)],
                                                                   startPoint: .topLeading, endPoint: .bottomTrailing).opacity(0.24))
        }
        .padding(.horizontal, 20).padding(.top, 16)
    }
}

/// 부드럽게 나타나고 소리 물결이 몇 번 퍼진 뒤 멈추는 아이콘. 움직임은 화면을 그리는 쪽이 맡아 앱은 쉬고, 되풀이하지 않는다.
struct GuideIcon: NSViewRepresentable {
    let image: NSImage
    let finished: Bool

    func makeNSView(context: Context) -> IconView { IconView(finished: finished) }
    func updateNSView(_ view: IconView, context: Context) { view.picture.image = image }

    final class IconView: NSView {
        let picture = NSImageView()
        private let finished: Bool
        private var played = false

        init(finished: Bool) {
            self.finished = finished
            super.init(frame: .zero)
            wantsLayer = true
            picture.imageScaling = .scaleProportionallyUpOrDown
            picture.wantsLayer = true
            addSubview(picture)
        }
        required init?(coder: NSCoder) { nil }

        override func layout() {
            super.layout()
            picture.frame = bounds.insetBy(dx: 10, dy: 10)
            play()
        }

        /// 처음 켤 때는 창이 보이기 전에 자리를 잡는다. 창이 화면에 나온 뒤에 움직인다.
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            guard let window else { return }
            NotificationCenter.default.addObserver(self, selector: #selector(play), name: NSWindow.didChangeOcclusionStateNotification, object: window)
        }

        /// 움직이는 것이 남아 있는지.
        var isMoving: Bool { (layer?.sublayers ?? []).contains { !($0.animationKeys() ?? []).isEmpty } }

        @objc private func play() {
            guard !played, window?.occlusionState.contains(.visible) == true, !Motion.reduced, bounds.width > 0, let layer, let icon = picture.layer else { return }
            played = true
            let now = CACurrentMediaTime()
            func move(_ path: String, _ values: [Any], _ duration: Double, delay: Double = 0) -> CAKeyframeAnimation {
                let one = CAKeyframeAnimation(keyPath: path)
                (one.values, one.duration, one.beginTime) = (values, duration, now + delay)
                one.timingFunction = CAMediaTimingFunction(name: .easeOut)
                one.fillMode = .backwards
                return one
            }
            // 뷰의 레이어는 왼쪽 아래가 기준이라 가운데를 기준으로 커지게 옮겨 준다.
            func scale(_ size: CGFloat) -> CATransform3D {
                let x = icon.bounds.width / 2 - icon.anchorPoint.x * icon.bounds.width, y = icon.bounds.height / 2 - icon.anchorPoint.y * icon.bounds.height
                return CATransform3DTranslate(CATransform3DScale(CATransform3DMakeTranslation(x, y, 0), size, size, 1), -x, -y, 0)
            }
            icon.add(move("opacity", [0, 1], 0.35), forKey: "appear")
            icon.add(move("transform", [0.8, finished ? 1.1 : 1.04, 1].map(scale), 0.55), forKey: "grow")
            for i in 0..<(finished ? 2 : 3) {
                let ring = CAShapeLayer()
                ring.frame = bounds
                ring.path = CGPath(roundedRect: bounds.insetBy(dx: 14, dy: 14), cornerWidth: 20, cornerHeight: 20, transform: nil)
                (ring.fillColor, ring.lineWidth, ring.opacity) = (nil, 2, 0)
                ring.strokeColor = NSColor(red: 0.86, green: 0.45, blue: 0.78, alpha: 1).cgColor
                layer.insertSublayer(ring, at: 0)
                let start = 0.45 + Double(i) * 0.55
                ring.add(move("opacity", [0, 0.7, 0], 1.3, delay: start), forKey: "fade")
                ring.add(move("transform.scale", [0.95, 1.32], 1.3, delay: start), forKey: "spread")
                DispatchQueue.main.asyncAfter(deadline: .now() + start + 1.4) { ring.removeFromSuperlayer() }
            }
        }
    }
}
