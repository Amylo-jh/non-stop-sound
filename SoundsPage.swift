import SwiftUI

/// 앱 소리 화면. 민감도와 지금 소리 나는 앱을 보이고, 앱마다의 설정은 접어 둔다.
struct SoundsPage: View {
    @ObservedObject var settings: Settings
    @ObservedObject var model: ViewModel
    unowned let app: AppDelegate

    var body: some View {
        if !settings.meterGranted {
            Section {
                LabeledContent {
                    if !model.needsRestart { Button("설정 열기") { app.openPrivacy() } }
                } label: {
                    Label(model.needsRestart
                        ? "소리 측정이 허용됐습니다. 앱을 종료하고 다시 켜면 적용됩니다."
                        : "소리 측정이 허용되지 않아 다른 앱 소리에 반응하지 못합니다. 시스템 오디오 녹음을 허용한 뒤 앱을 다시 켜 주세요.",
                          systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Color.orange).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        Section {
            SensitivitySlider(name: "소리 민감도", level: settings.sensitivity.main) { settings.sensitivity.set($0) }
            HStack {
                PreviewButton(app: app, id: nil, failed: settings.failedTone == AppDelegate.previewTone)
                Spacer()
                Button("기본값으로") { settings.sensitivity.set(Sensitivity.base) }
                    .disabled(settings.sensitivity.main == Sensitivity.base)
            }
        } header: {
            Text("소리 민감도")
        } footer: {
            Text("다른 앱 소리가 이보다 크면 반응합니다. 예시는 반응하는 가장 작은 소리입니다. 맥의 음량에 따라 다르게 들리고, 민감하게 두면 거의 들리지 않을 수 있습니다.")
        }
        Section("지금 소리 나는 앱") {
            if !model.listening {
                Text("자동 전환이 동작할 때만 확인합니다.").foregroundStyle(.secondary)
            } else if model.order.sounding.isEmpty {
                Text("없음").foregroundStyle(.secondary)
            }
            ForEach(model.order.sounding, id: \.self) { id in
                if let row = model.rows[id] { SoundTitle(row: row) }
            }
        }
        Section {
            DisclosureRow(title: "앱별 세부 설정", open: $model.showDetails, hovered: $model.overDetails)
            if model.showDetails {
                ForEach(model.details.sounding + model.details.others, id: \.self) { id in
                    if let row = model.rows[id] { AppDetail(settings: settings, row: row, app: app) }
                }
            }
        } footer: {
            if model.showDetails {
                Text("소리가 정한 크기보다 크고, 고른 시간 이상 이어질 때만 음악을 멈춥니다. 소리를 낸 앱은 자동으로 목록에 추가됩니다.")
            }
        }
    }
}

/// 펼치고 접는 줄. DisclosureGroup은 꺾쇠만 눌리므로 글자와 오른쪽 빈 곳까지 줄 전체가 눌리게 한다.
private struct DisclosureRow: View {
    let title: String
    @Binding var open: Bool
    @Binding var hovered: Bool

    var body: some View {
        Button { toggle() } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                    .rotationEffect(.degrees(open ? 90 : 0))
                    .frame(width: 12)
                Text(title)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(hovered ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, -6).padding(.vertical, -4)      // 칸의 가장자리 가까이까지 눌리게 한다
        .onHover { hovered = $0 }
        .onKeyPress(keys: [.space, .return], phases: .down) { _ in toggle(); return .handled }
        .accessibilityLabel(title)
        .accessibilityValue(open ? "펼쳐짐" : "접힘")
    }

    private func toggle() { withAnimation(.easeOut(duration: 0.15)) { open.toggle() } }
}

private struct SoundTitle: View {
    let row: SoundRow

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(row.name).lineLimit(1)
            Text(row.text).font(.caption).foregroundStyle(row.blocking ? Color.orange : Color.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// 한 앱의 설정을 한곳에 모은다. 얼마나 이어져야 하는지와 얼마나 커야 하는지.
private struct AppDetail: View {
    @ObservedObject var settings: Settings
    let row: SoundRow
    unowned let app: AppDelegate

    var body: some View {
        let own = settings.sensitivity.apps[row.id]
        let level = settings.sensitivity.level(row.id)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SoundTitle(row: row)
                Spacer()
                Picker("\(row.name) 규칙", selection: Binding(get: { settings.delay(row.id) }, set: { settings.setRule(row.id, $0) })) {
                    ForEach(Settings.delays, id: \.0) { Text($0.1).tag($0.0) }
                }
                .labelsHidden().frame(width: 110)
            }
            if row.id == Switcher.chrome {
                note("크롬 탭은 소리가 나는지만 알 수 있어 민감도를 적용하지 않습니다.")
            } else if settings.delay(row.id) == Settings.ignore {
                note("무시하는 앱입니다. 소리가 나도 음악을 멈추지 않습니다.")
            } else {
                LevelBar(level: row.level, mark: Sensitivity.position(level), loud: row.isLoud)
                SensitivitySlider(name: "\(row.name) 민감도", level: level) { settings.sensitivity.set($0, for: row.id) }
                HStack {
                    PreviewButton(app: app, id: row.id, failed: settings.failedTone == AppDelegate.previewTone + row.id)
                    Spacer()
                    if own == nil {
                        Text("기본값을 따르는 중").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Button("기본값 따르기") { settings.sensitivity.set(nil, for: row.id) }
                            .accessibilityLabel("\(row.name) 기본값 따르기")
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// 지금 크기와 기준. 아래 슬라이더와 눈금이 같다.
private struct LevelBar: View {
    let level: Double?
    let mark: Double
    let loud: Bool

    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.1))
                Capsule().fill(loud ? Color.orange : Color.green).frame(width: space.size.width * (level ?? 0))
                Rectangle().fill(Color.primary).frame(width: 2, height: 12).offset(x: space.size.width * mark - 1)
            }
        }
        .frame(height: 6)
        .padding(.horizontal, 10)       // 슬라이더 손잡이가 움직이는 폭에 맞춘다
        .opacity(level == nil ? 0.4 : 1)
        .accessibilityHidden(true)
    }
}

private struct SensitivitySlider: View {
    let name: String
    let level: Double
    let set: (Double) -> Void

    var body: some View {
        VStack(spacing: 2) {
            Slider(value: Binding(get: { level }, set: { set($0) }), in: Sensitivity.range)
                .labelsHidden()
                .accessibilityLabel(name)
                .accessibilityValue("\(Sensitivity.text(level)) 이상")
            HStack {
                Text("작은 소리에도 반응")
                Spacer()
                Text(Sensitivity.text(level)).monospacedDigit()
                Spacer()
                Text("큰 소리에만 반응")
            }
            .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct PreviewButton: View {
    unowned let app: AppDelegate
    let id: String?
    let failed: Bool

    var body: some View {
        HStack {
            Button("예시 듣기") { app.playPreview(id) }
                .accessibilityLabel(id == nil ? "예시 듣기" : "이 앱의 예시 듣기")
            if failed { Text("재생 실패").font(.caption).foregroundStyle(.red) }
        }
    }
}
