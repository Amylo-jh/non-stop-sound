import SwiftUI

/// 통화 화면. 어떤 앱이 마이크를 쓸 때 음악을 멈추고, 끝나면 어떻게 할지 정한다.
struct CallsPage: View {
    @ObservedObject var settings: Settings
    @ObservedObject var model: ViewModel
    unowned let app: AppDelegate

    var body: some View {
        MicrophoneNow(model: model, app: app)
        CallMode(settings: settings)
        switch settings.mic.mode {
        case .off: EmptyView()
        case .calls: CallApps(settings: settings, app: app)
        case .any: ignored
        }
        if settings.mic.mode != .off { CallEnd(settings: settings, app: app) }
    }

    private var ignored: some View {
        Section {
            ForEach(settings.mic.ignored.sorted { $0.value < $1.value }, id: \.key) { id, name in
                AppRow(name: name) { settings.mic.ignored[id] = nil }
            }
            AddApp(app: app) { settings.mic.ignored[$0.id] = $0.name }
        } header: {
            Text(L("calls.ignored"))
        } footer: {
            Text(L("calls.ignored_about"))
        }
    }
}

/// 지금 음악을 멈추게 한 앱. 여기서 바로 뺄 수 있다.
struct MicrophoneNow: View {
    @ObservedObject var model: ViewModel
    unowned let app: AppDelegate

    var body: some View {
        if !model.microphone.isEmpty {
            Section {
                ForEach(model.microphone, id: \.id) { user in
                    LabeledContent {
                        Button(L("calls.exclude")) { app.excludeMicrophone(user) }.accessibilityLabel(L("calls.exclude_app", ["app": user.name]))
                    } label: {
                        Label(user.name, systemImage: "mic.fill")
                    }
                }
            } header: {
                Text(L("calls.now"))
            } footer: {
                Text(L("calls.now_about"))
            }
        }
    }
}

struct CallMode: View {
    @ObservedObject var settings: Settings

    var body: some View {
        Section {
            Picker(L("calls.mode"), selection: $settings.mic.mode) {
                ForEach(MicMode.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.radioGroup)
        } footer: {
            Text(L("calls.mode_about"))
        }
    }
}

struct CallApps: View {
    @ObservedObject var settings: Settings
    unowned let app: AppDelegate

    var body: some View {
        Section {
            ForEach(CallApp.all) { call in
                Toggle(isOn: Binding(get: { !settings.mic.off.contains(call.id) }, set: { on in
                    if on { settings.mic.off.remove(call.id) } else { settings.mic.off.insert(call.id) }
                })) {
                    Text(call.name)
                    if call.id == Switcher.chrome { Text(L("calls.chrome_about")) }
                }
            }
            ForEach(settings.mic.added.sorted { $0.value < $1.value }, id: \.key) { id, name in
                AppRow(name: name) { settings.mic.added[id] = nil }
            }
            AddApp(app: app) { new in
                // 이미 있는 통화 앱을 고르면 그 앱을 켠다.
                if let known = CallApp.find(new.id) { settings.mic.off.remove(known.id) } else { settings.mic.added[new.id] = new.name }
            }
        } header: {
            Text(L("calls.apps"))
        }
    }
}

struct CallEnd: View {
    @ObservedObject var settings: Settings
    unowned let app: AppDelegate

    var body: some View {
        Section(L("calls.end")) {
            Picker(L("playback.music"), selection: $settings.micEnd) {
                ForEach(MicEnd.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            if settings.micEnd == .delay {
                Stepper(value: $settings.micDelay, in: Settings.micDelays) {
                    LabeledContent(L("calls.wait"), value: L("common.seconds", ["count": settings.micDelay]))
                }
                Toggle(L("calls.countdown"), isOn: $settings.countdown)
                if settings.countdown { Button(L("common.preview")) { app.previewCountdown() } }
            }
        }
    }
}

private struct AppRow: View {
    let name: String
    let remove: () -> Void

    var body: some View {
        LabeledContent(name) {
            Button(action: remove) { Image(systemName: "minus.circle") }
                .buttonStyle(.borderless).help(L("calls.remove")).accessibilityLabel(L("calls.exclude_app", ["app": name]))
        }
    }
}

/// 켜져 있는 앱이나 응용 프로그램 폴더에서 고른다.
private struct AddApp: View {
    unowned let app: AppDelegate
    let add: (SoundSource) -> Void

    var body: some View {
        Menu(L("calls.add")) {
            ForEach(running, id: \.id) { one in Button(one.name) { add(one) } }
            Divider()
            Button(L("calls.add_from_folder")) { app.chooseApp(add) }
        }
        .fixedSize()
    }

    private var running: [SoundSource] {
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0 != .current }
        return apps.compactMap { app in app.bundleIdentifier.map { SoundSource(id: $0, name: app.localizedName ?? $0) } }.sorted { $0.name < $1.name }
    }
}
