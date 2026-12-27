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
                    if !model.needsRestart { Button(L("common.open_settings")) { app.openPrivacy() } }
                } label: {
                    Label(model.needsRestart
                        ? L("meter.banner_restart")
                        : L("meter.banner"),
                          systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Color.orange).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        Section {
            SensitivitySlider(name: L("sounds.sensitivity"), level: settings.sensitivity.main) { settings.sensitivity.set($0) }
            HStack {
                PreviewButton(app: app, id: nil, failed: settings.failedTone == AppDelegate.previewTone)
                Spacer()
                Button(L("common.default")) { settings.sensitivity.set(Sensitivity.base) }
                    .disabled(settings.sensitivity.main == Sensitivity.base)
            }
        } header: {
            Text(L("sounds.sensitivity"))
        } footer: {
            Text(L("sounds.sensitivity_about"))
        }
        Section(L("sounds.now")) {
            if !model.listening {
                Text(L("sounds.now_asleep")).foregroundStyle(.secondary)
            } else if model.order.sounding.isEmpty {
                Text(L("common.none")).foregroundStyle(.secondary)
            }
            ForEach(model.order.sounding, id: \.self) { id in
                if let row = model.rows[id] { SoundTitle(row: row) }
            }
        }
        Section {
            DisclosureRow(title: L("sounds.details"), open: $model.showDetails, hovered: $model.overDetails)
            if model.showDetails {
                ForEach(model.details.sounding + model.details.others, id: \.self) { id in
                    if let row = model.rows[id] { AppDetail(settings: settings, row: row, app: app) }
                }
            }
        } footer: {
            if model.showDetails {
                Text(L("sounds.details_about"))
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
        WideButton(label: title, value: open ? L("sounds.opened") : L("sounds.folded"), hovered: $hovered) {
            withAnimation(.easeOut(duration: 0.15)) { open.toggle() }
        } content: {
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                .rotationEffect(.degrees(open ? 90 : 0))
                .frame(width: 12)
            Text(title)
        }
        .padding(.horizontal, -6).padding(.vertical, -4)      // 칸의 가장자리 가까이까지 눌리게 한다
    }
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
                Picker(L("sounds.rule_for", ["app": row.name]), selection: Binding(get: { settings.delay(row.id) }, set: { settings.setRule(row.id, $0) })) {
                    ForEach(Settings.delays, id: \.self) { Text(Settings.delayText($0)).tag($0) }
                }
                .labelsHidden().frame(width: 110)
            }
            if row.id == Switcher.chrome {
                note(L("sounds.tab_about"))
            } else if settings.delay(row.id) == Settings.ignore {
                note(L("sounds.ignored_about"))
            } else {
                LevelBar(level: row.level, mark: Sensitivity.position(level), loud: row.isLoud)
                SensitivitySlider(name: L("sounds.sensitivity_for", ["app": row.name]), level: level) { settings.sensitivity.set($0, for: row.id) }
                HStack {
                    PreviewButton(app: app, id: row.id, failed: settings.failedTone == AppDelegate.previewTone + row.id)
                    Spacer()
                    if own == nil {
                        Text(L("sounds.follows")).font(.caption).foregroundStyle(.secondary)
                    } else {
                        Button(L("sounds.follow")) { settings.sensitivity.set(nil, for: row.id) }
                            .accessibilityLabel(L("sounds.follow_for", ["app": row.name]))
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
                .accessibilityValue(L("common.at_least", ["level": Sensitivity.text(level)]))
            HStack {
                Text(L("sounds.quiet_side"))
                Spacer()
                Text(Sensitivity.text(level)).monospacedDigit()
                Spacer()
                Text(L("sounds.loud_side"))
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
            Button(L("sounds.example")) { app.playPreview(id) }
                .accessibilityLabel(id == nil ? L("sounds.example") : L("sounds.example_app"))
            if failed { Text(L("common.tone_failed")).font(.caption).foregroundStyle(.red) }
        }
    }
}
