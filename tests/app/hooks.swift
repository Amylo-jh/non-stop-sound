
// 여기부터는 시험용 앱에만 붙는다. main.swift 끝에 붙어야 private 값에 닿을 수 있다.
extension AppDelegate {
    /// 파일로 받은 지시를 한 번씩 실행한다. 0.4초마다 불린다.
    fileprivate func testHook() {
        func take(_ name: String) -> Bool {
            guard testHas(name) else { return false }
            try? FileManager.default.removeItem(at: testBase.appendingPathComponent(name))
            return true
        }
        if take("replay") { replay() }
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
        if take("details") { model.showDetails = true }
        for (width, height) in [(760, 560), (640, 440), (760, 1250)] where take("size-\(width)x\(height)") {
            window.setContentSize(NSSize(width: width, height: height))
        }
        if take("dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        if take("light") { NSApp.appearance = NSAppearance(named: .aqua) }
        if take("shot"), let view = window.contentView?.superview, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: image)
            testSave(image.tiffRepresentation, "window.png")
        }
        if take("frames") { testSave(testFrames().tiffRepresentation, "frames.png") }
    }
}
