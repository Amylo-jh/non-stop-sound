import SwiftUI

/// 단축키를 눌렀을 때 할 일. 저장하지 않고 누를 때마다 새로 정하므로, 화면을 어떻게 떠나도 확인만 하는 상태로 남지 않는다.
enum HotkeyUse: Equatable {
    case toggle, show, nothing

    /// 등록해 둘 단축키. 첫 설정에서 고른 것은 확인하는 동안에만 등록하고, 끝내기 전에는 열기 전의 것을 쓴다.
    static func wanted(chosen: Shortcut?, before: Shortcut?, guiding: Bool, testing: Bool) -> Shortcut? { guiding && !testing ? before : chosen }

    /// registered: 눌린 단축키. 화면을 막 오갔을 때는 아직 바꿔 등록하기 전일 수 있다.
    static func pressed(registered: Shortcut?, wanted: Shortcut?, testing: Bool) -> HotkeyUse {
        registered != wanted ? .nothing : testing ? .show : .toggle
    }

    static func selfTest() -> Bool {
        let old = Shortcut.base, new = Shortcut(code: 35, modifiers: old.modifiers)
        let ok = wanted(chosen: new, before: old, guiding: true, testing: true) == new
            && wanted(chosen: new, before: old, guiding: true, testing: false) == old
            && wanted(chosen: new, before: nil, guiding: true, testing: false) == nil
            && wanted(chosen: new, before: old, guiding: false, testing: false) == new
            && pressed(registered: new, wanted: new, testing: true) == .show
            && pressed(registered: new, wanted: new, testing: false) == .toggle
            && pressed(registered: new, wanted: old, testing: false) == .nothing
        print("\(ok ? "ok  " : "FAIL") 단축키 확인: 보이는 동안에는 표시만 하고, 첫 설정에서 고르는 중인 것은 다른 곳에서 동작하지 않는다")
        return ok
    }
}

/// 단축키 칸이 실제로 보이는지 알려 주는 빈 뷰. 스크롤해서 가려지거나 다른 창이 앞에 있으면 아니다.
struct HotkeyProbe: NSViewRepresentable {
    let hotkey: Hotkey

    func makeNSView(context: Context) -> NSView { NSView() }
    func updateNSView(_ view: NSView, context: Context) { hotkey.probes.add(view) }
}

/// 단축키를 눌러 보는 줄. 진짜 단축키가 앱에 닿았을 때만 켜진다.
struct HotkeyTestRow: View {
    @ObservedObject var hotkey: Hotkey
    let shortcut: Shortcut

    private var steady: Bool { Motion.reduced }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                // 글이 바뀌어도 줄의 높이가 그대로이게 둘을 겹쳐 둔다.
                ZStack(alignment: .leading) {
                    Text(L("shortcut.try")).foregroundStyle(.secondary).opacity(hotkey.lit ? 0 : 1).accessibilityHidden(hotkey.lit)
                    Label(L("shortcut.works"), systemImage: "checkmark.circle.fill").foregroundStyle(Color.green).fontWeight(.semibold)
                        .opacity(hotkey.lit ? 1 : 0).accessibilityHidden(!hotkey.lit)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(shortcut.text).font(.system(.title3, design: .rounded).weight(.semibold))
                    .foregroundStyle(hotkey.lit ? Color.white : Color.primary)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 8).fill(hotkey.lit ? Color.green : Color.primary.opacity(0.08)))
                    .scaleEffect(hotkey.bounce && !steady ? 1.15 : 1)
                    .accessibilityHidden(true)
            }
            if hotkey.unanswered {
                Text(L("shortcut.no_answer")).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .animation(steady ? nil : .easeOut(duration: 0.15), value: hotkey.lit)
        .animation(steady ? nil : .spring(duration: 0.25), value: hotkey.bounce)
    }
}
