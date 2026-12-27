
// 여기부터는 시험용 앱에만 붙는다. main.swift 끝에 붙어야 private 값에 닿을 수 있다.
extension AppDelegate {
    /// 파일로 받은 지시를 한 번씩 실행한다. 0.4초마다 불린다.
    fileprivate func testHook() {
        func take(_ name: String) -> Bool {
            guard testHas(name) else { return false }
            try? FileManager.default.removeItem(at: testBase.appendingPathComponent(name))
            return true
        }
        if take("restart") { restart() }
        for mode in UpdateMode.allCases where take("update-" + mode.rawValue) { updater.mode = mode }
        if take("update-due") { updater.next = .distantPast }
        if take("update-go") { updater.install() }
        if take("update-skip") { updater.skip() }
        if take("look-later") { updater.askedAt = updater.askedAt?.addingTimeInterval(-301) }
        if take("update-check") { updater.check() }
        if take("lost-permission") { settings.grantedBuild = "예전 빌드" }
        if testHas("watch-update") {
            let menu = statusItems().first { $0.title.hasPrefix("새 버전") }
            try? "버전 \(Self.version), 찾음 \(updater.found ?? "없음"), 단계 \(updater.stage.text.isEmpty ? "없음" : updater.stage.text), 메뉴 \(menu?.submenu?.items.map(\.title).joined(separator: "/") ?? "없음"), 막대 \(flash?.title ?? "없음"), 방식 \(updater.mode.rawValue)."
                .write(to: testBase.appendingPathComponent("update.txt"), atomically: true, encoding: .utf8)
        }
        if take("replay") { replay() }
        if take("hotkey-on") { settings.hotkeyOn = true }
        // 시험하는 사람이 다른 앱을 쓰고 있어도 되게, 창이 앞에 있는지를 정해 준다.
        if take("front-yes") { hotkey.isFront = { $0.isVisible && !$0.isMiniaturized } }
        if take("front-no") { hotkey.isFront = { _ in false } }
        if take("minimize") { window.miniaturize(nil); hotkey.isFront = { NSApp.isActive && $0.isKeyWindow } }
        if take("scroll-bottom"), let scroll = hotkey.probes.allObjects.first(where: { $0.window != nil })?.enclosingScrollView, let page = scroll.documentView {
            page.scroll(NSPoint(x: 0, y: page.isFlipped ? page.bounds.maxY : 0))
        }
        if take("hotkey-press") {
            // 단축키를 누르면 macOS가 앱에 보내는 것과 같은 이벤트.
            var event: EventRef?
            CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, 0, &event)
            SendEventToEventTarget(event, GetApplicationEventTarget())
        }
        // 내용은 "키 번호|보조 키(c, o, s, m)". 새 단축키를 기다리는 동안 누른 것으로 친다.
        if let text = try? String(contentsOf: testBase.appendingPathComponent("hotkey-record"), encoding: .utf8), take("hotkey-record") {
            var parts = text.components(separatedBy: "|")
            let flags: [Character: NSEvent.ModifierFlags] = ["c": .control, "o": .option, "s": .shift, "m": .command]
            if !hotkey.recording { hotkey.record { [self] in settings.hotkey = $0 } }
            var list: Unmanaged<CFArray>?
            CopySymbolicHotKeys(&list)
            // "system"이면 이 맥에서 macOS가 쓰고 있는 단축키 가운데 하나를 누른다.
            let system = (list?.takeRetainedValue() as? [[String: Any]] ?? []).compactMap { key -> Shortcut? in
                guard let code = key[kHISymbolicHotKeyCode] as? Int, let held = key[kHISymbolicHotKeyModifiers] as? Int, code < 128 else { return nil }
                return Shortcut(code: UInt32(code), modifiers: UInt32(held))
            }.first { $0.isAllowed && $0.isSystem }
            if parts[0] == "system", let system {
                parts = [String(system.code), [(controlKey, "c"), (optionKey, "o"), (shiftKey, "s"), (cmdKey, "m")].filter { system.modifiers & UInt32($0.0) != 0 }.map(\.1).joined()]
            }
            hotkey.take(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: NSEvent.ModifierFlags(parts[1].compactMap { flags[$0] }), timestamp: 0,
                                         windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(parts[0])!)!)
        }
        if take("guide") { startGuide() }
        if let text = try? String(contentsOf: testBase.appendingPathComponent("step"), encoding: .utf8), take("step") { settings.guideStep = Int(text) ?? 0 }
        if take("spotify-choose") { settings.player = .spotify }
        if take("youtube-choose") { settings.player = .youtube }
        if let code = try? String(contentsOf: testBase.appendingPathComponent("language"), encoding: .utf8), take("language") { settings.language = code }
        if let mode = try? String(contentsOf: testBase.appendingPathComponent("mic-mode"), encoding: .utf8), take("mic-mode") { settings.mic.mode = MicMode(rawValue: mode)! }
        if let end = try? String(contentsOf: testBase.appendingPathComponent("mic-end"), encoding: .utf8), take("mic-end") { settings.micEnd = MicEnd(rawValue: end)! }
        if take("mic-exclude"), let user = model.microphone.first { excludeMicrophone(user) }
        if take("countdown") { previewCountdown() }
        if take("ask-reset") { DispatchQueue.main.async { self.askReset() } }
        if take("ask-guide") { DispatchQueue.main.async { self.askGuide() } }
        if testHas("watch-state") {
            try? "상태 \(stateText), 안내 \(settings.guiding) \(settings.guideStep), 단축키 \(settings.hotkeyOn) \(settings.hotkey.text) \(hotkey.problem?.text ?? "없음"), 등록 \(hotkey.wanted?.text ?? "없음"), 확인 중 \(hotkey.isTesting), 표시 \(hotkey.lit), 도움말 \(hotkey.unanswered), 기다림 \(hotkey.recording), 움직임 \(testMoving(window.contentView)), 막대 \(barNow), 너비 \(Int(item.button?.frame.width ?? 0)), 알림창 \(NSApp.modalWindow != nil), 제목 \(aboutWindow.title), 음악 앱 \(settings.player.rawValue)."
                .write(to: testBase.appendingPathComponent("state.txt"), atomically: true, encoding: .utf8)
        }
        if take("toggle") { settings.setEnabled(!settings.enabled) }
        for end in QueueEnd.allCases where take("end-" + end.rawValue) { settings.queueEnd = end }
        if take("preview") { playPreview(nil) }
        if take("notice") { previewNotice() }
        if take("main-30") { settings.sensitivity.set(-30) }
        if take("own-40") { settings.sensitivity.set(-40, for: "other") }
        if take("own-off") { settings.sensitivity.set(nil, for: "other") }
        if testHas("watch-bar"), let button = item.button {
            Log.shared.add("시험 막대: 너비 \(Int(button.frame.width)), 움직임 \(notice.isRunning), 틀 \(button.image?.isTemplate == true)")
        }
        if testHas("watch-tone") {
            let me = Audio.runningSources().values.contains { $0.name == "NonStopSound" || $0.id == Bundle.main.bundleIdentifier }
            Log.shared.add("시험 소리: 재생 \(TestTone.isPlaying), 나를 셈 \(me)")
        }

        for page in Page.allCases where take("page-" + page.rawValue) { openSettings(page) }
        if take("choose-devices") { settings.allDevices = false }
        // 내용은 "누를 것의 이름|가로 위치(0~1)". 이름을 비우면 첫 체크 상자다.
        if let text = try? String(contentsOf: testBase.appendingPathComponent("click"), encoding: .utf8), take("click") {
            let parts = text.components(separatedBy: "|")
            testClick(([NSApp.modalWindow] + [window, aboutWindow]).compactMap { $0 }.filter(\.isVisible), parts[0], Double(parts[1]) ?? 0.5)
        }
        if let key = try? String(contentsOf: testBase.appendingPathComponent("key"), encoding: .utf8), take("key") { testKey(window, key) }
        if testHas("watch-ui") { Log.shared.add("시험 화면: 펼침 \(model.showDetails), 고른 기기 \(settings.devices.count), 아이콘 \(settings.icon ?? "기본"), 정보 창 \(aboutWindow.isVisible), 창 \(window.isVisible), 화면 \(settings.page.rawValue), 초점 \(testFocus())") }
        if take("details") { model.showDetails = true }
        for (width, height) in [(760, 560), (640, 440), (760, 1250), (640, 1250), (640, 1700)] where take("size-\(width)x\(height)") {
            window.setContentSize(NSSize(width: width, height: height))
        }
        if take("dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        if take("light") { NSApp.appearance = NSAppearance(named: .aqua) }
        for (name, target) in [("window", window!), ("about", aboutWindow), ("alert", NSApp.modalWindow ?? window!)] where take("shot-" + name) {
            guard let view = target.contentView?.superview, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: image)
            testSave(image.tiffRepresentation, name + ".png")
        }
        if take("close-window") { window.close() }
        if take("log-file") { settings.logToFile = true }
        if take("lines-1") { Log.shared.add("시험 줄 하나") }
        if take("lines-400") { for i in 1...400 { Log.shared.add("시험 줄 \(i)") } }
        if take("scroll-top") { testPreview(window)?.text.scrollToBeginningOfDocument(nil) }
        // 로그에 적으면 보려는 것이 바뀌므로 파일에 적는다.
        if testHas("watch-preview") {
            let view = testPreview(window), lines = view?.string.split(separator: "\n") ?? []
            let all = Log.shared.text.split(separator: "\n")
            try? "있음 \(view != nil), 줄 \(lines.count), 최신 \(lines.last == all.last), 따라감 \(view?.follows == true), 바닥 \(view.map { $0.text.visibleRect.maxY >= $0.text.bounds.maxY - 1 } ?? false), 높이 \(Int(view?.frame.height ?? 0))."
                .write(to: testBase.appendingPathComponent("preview.txt"), atomically: true, encoding: .utf8)
        }
        if take("shot-empty") {
            let box = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 150), styleMask: .titled, backing: .buffered, defer: true)
            let view = LogPreview(log: Log())
            box.isReleasedWhenClosed = false
            box.contentView = view
            box.layoutIfNeeded()
            let image = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: image)
            testSave(image.tiffRepresentation, "empty.png")
        }
        if take("open-about") { updater.objectWillChange.send(); showAbout() }
        if take("close-about") { aboutWindow.close() }
        if take("frames") { testSave(testFrames().tiffRepresentation, "frames.png") }
    }
}
