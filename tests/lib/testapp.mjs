// 시험용 앱을 만든다. 저장소의 소스를 임시 폴더에 복사하고, 설치된 앱과 겹치는 이름과 위치를 바꾼 뒤 시험용 조작을 넣는다.
// 배포하는 앱에는 이런 것을 바꾸는 통로를 두지 않으려고 소스를 고치는 방법을 쓴다. 소스가 달라져 고칠 곳을 찾지 못하면 여기서 멈춘다.
import { execFileSync } from "node:child_process";
import { cpSync, mkdirSync, readFileSync, readdirSync, writeFileSync, appendFileSync } from "node:fs";

const EDITS = {
  "Bridge.swift": [
    ['hostName = "local.nonstopsound"', 'hostName = "local.nonstopsound.test"'],
    ['FileManager.default.homeDirectoryForCurrentUser\n        .appendingPathComponent("Library/Application Support")', "testBase"],
  ],
  // 등록은 진짜로 하되, 개발자가 켜 둔 앱이나 함께 도는 다른 시험과 겹치지 않게 앱마다 다른 키(네 보조 키와 F13 너머의 키)를 쓴다.
  "Hotkey.swift": [["RegisterEventHotKey(shortcut.code, shortcut.modifiers,", "RegisterEventHotKey(128 + UInt32(getpid()) % 4096, UInt32(cmdKey | controlKey | optionKey | shiftKey),"]],
  // 시험 창에서 "파일로 저장"을 켜도 개발자의 로그 파일에 섞이지 않게 한다.
  "Log.swift": [['FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/NonStopSound")', 'testBase.appendingPathComponent("logs")']],
  // 소개와 저장소, GitHub 대신 물을 서버를 "about" 파일로 정한다.
  "About.swift": [["static let current = AboutInfo()", "static var current: AboutInfo { testAbout() }"]],
  "Release.swift": [['static let api = "https://api.github.com"', 'static var api: String { testValue("about", "api") }']],
  "Extension.swift": [
    ['FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/NonStopSound-extension")', 'testBase.appendingPathComponent("ext")'],
  ],
  "Place.swift": [["static var isReady: Bool {", 'static var isReady: Bool { !testHas("bad-place") }\n    private static var realReady: Bool {']],
  // 가짜 GitHub에서 받고, 시험마다 만든 키로 확인한다. 다시 켜진 앱의 로그는 log2.txt에 남긴다.
  "Installer.swift": [
    ['private static let site = "https://github.com"', 'private static var site: String { testValue("about", "api") }'],
    [/static let publicKey = "[^"]*"/, 'static var publicKey: String { testValue("about", "key") }'],
    ["static let startLimit: TimeInterval = 30", "static let startLimit: TimeInterval = 10"],
    ['run("/usr/bin/open", [app])', 'run("/usr/bin/open", [app, "--args", "--log-to", (app as NSString).deletingLastPathComponent + "/log2.txt"])'],
  ],
  "Updater.swift": [["static let first: TimeInterval = 60 ", "static let first: TimeInterval = 1 "]],
  // 권한 창이 뜨지 않게 실제 측정은 하지 않는다. "granted" 파일로 허용된 것처럼 보일 수 있다.
  "Meter.swift": [
    ["        let description = CATapDescription", '        if true { throw MeterFailure(step: "시험", status: -1) }\n        let description = CATapDescription'],
    ["static var isGranted: Bool { current == .granted }", 'static var isGranted: Bool { current == .granted || testHas("granted") }'],
    // 평소에는 로그인할 때 켜진 것으로 쳐서 권한 안내 창이 뜨지 않게 한다. "by-hand" 파일이 있으면 직접 켠 것이다.
    ["    static var atLogin: Bool {\n", '    static var atLogin: Bool {\n        if true { return !testHas("by-hand") }\n'],
  ],
  "Settings.swift": [
    ["    private static var playing: NSSound?", "    static var isPlaying: Bool { playing?.isPlaying == true }\n    private static var playing: NSSound?"],
  ],
  // 진짜 Spotify에는 묻지 않는다. "spotify" 파일이 가짜 Spotify이고, 받은 지시는 "spotify.log"에 남긴다.
  "Spotify.swift": [
    ["static var isInstalled: Bool { ", 'static var isInstalled: Bool { testHas("spotify") }\n    private static var realInstalled: Bool { '],
    ["static var isRunning: Bool { ", 'static var isRunning: Bool { testHas("spotify") }\n    private static var realRunning: Bool { '],
    ["    private static func answer(_ what: String) -> SpotifyReply {\n", "    private static func answer(_ what: String) -> SpotifyReply {\n        if true { return testSpotify(what) }\n"],
  ],
  "main.swift": [
    ["Audio.microphoneUsers()", "testMicrophone()"],
    ["let output = Audio.currentOutput()\n        watchOutput", "testHook()\n        let output = testOutput()\n        watchOutput"],
    ["gate.apply(listener.measure(running), settings", "gate.apply(listener.measure(running) + testOther(), settings"],
    // 다시 켜진 앱의 로그는 log2.txt에 남긴다.
    ['exec open \\"$2\\"', 'exec open \\"$2\\" --args --log-to \\"\\(testBase.path)/log2.txt\\"'],
    // 개발자의 크롬과 브라우저를 열지 않는다.
    ["{ NSWorkspace.shared.open(url) }", '{ Log.shared.add("시험: 링크 열기 \\(url.absoluteString)") }'],
    ["    func openMusic() {\n", '    func openMusic() {\n        Log.shared.add("시험: 음악 열기")\n        if true { return }\n'],
  ],
};

export function buildTestApp(root, folder) {
  const src = `${folder}/src`;
  mkdirSync(src, { recursive: true });
  for (const file of readdirSync(`${root}/app`)) if (file.endsWith(".swift") || file === "Info.plist") cpSync(`${root}/app/${file}`, `${src}/${file}`);
  for (const [file, edits] of Object.entries(EDITS)) {
    let text = readFileSync(`${src}/${file}`, "utf8");
    for (const [from, to] of edits) {
      const count = from instanceof RegExp ? (text.match(new RegExp(from, "g")) ?? []).length : text.split(from).length - 1;
      if (count !== 1) {
        throw new Error(`${file}에서 고칠 곳을 ${count}군데 찾았습니다(한 군데여야 함). 소스가 바뀌었으면 tests/lib/testapp.mjs의 EDITS도 맞춰 주세요.\n찾은 글: ${from}`);
      }
      text = text.replace(from, () => to);
    }
    writeFileSync(`${src}/${file}`, text);
  }
  // 글과 크롬 확장의 _locales는 build.sh와 같은 방법으로 만든다.
  mkdirSync(`${folder}/Contents`, { recursive: true });
  cpSync(`${root}/app/Info.plist`, `${folder}/Contents/Info.plist`);
  execFileSync("python3", [`${root}/tools/translations.py`, "build", `${folder}/Contents`], { stdio: ["ignore", "inherit", "inherit"] });
  cpSync(`${root}/tests/app/Test.swift`, `${src}/Test.swift`);
  appendFileSync(`${src}/main.swift`, readFileSync(`${root}/tests/app/hooks.swift`));

  const arch = process.arch === "arm64" ? "arm64" : "x86_64";
  const files = readdirSync(src).filter((f) => f.endsWith(".swift")).map((f) => `${src}/${f}`);
  execFileSync("swiftc", ["-Onone", "-swift-version", "5", "-suppress-warnings", "-target", `${arch}-apple-macos14.4`, ...files, "-o", `${folder}/NonStopSound`],
    { stdio: ["ignore", "inherit", "inherit"] });
}
