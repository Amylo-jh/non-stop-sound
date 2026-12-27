# 개발 안내

어색한 번역을 고치거나 새 언어를 더하려면 [번역 안내](translations/GUIDE.ko.md)([English](translations/GUIDE.md))만 보면 됩니다. 빌드하지 않아도 됩니다.

## 필요한 것

| 도구 | 버전 | 쓰는 곳 |
|---|---|---|
| macOS | 14.4 이상 | 앱 |
| Apple 명령줄 도구 (`xcode-select --install`) | macOS 14.4 이상의 SDK | 앱 빌드. Xcode 프로젝트는 없습니다 |
| Google Chrome | 116 이상 | 앱을 쓸 때와 크롬 시험 |
| Python 3 | 3.9 이상. 명령줄 도구에 들어 있습니다 | 번역 파일 확인과 빌드. 설치할 패키지는 없습니다 |
| Node.js | 18.2 이상 | 크롬 시험에만. 설치할 패키지는 없습니다 |

마지막으로 확인한 환경은 macOS 27.3(Apple Silicon), Swift 6.4.4, Chrome 159, Node.js 26.15입니다. 인텔 맥에서는 시험하지 않았습니다.

## 빌드와 시험

설치된 앱을 건드리지 않고 빌드와 자체 테스트만 합니다.

```bash
./build.sh --check
```

크롬까지 함께 시험합니다. 전부 돌리면 4~5분쯤 걸립니다.

```bash
node tests/run.mjs
```

`~/Applications` 에 설치합니다. 앱이 켜져 있으면 먼저 종료하세요. 이미 있던 앱과 확장 프로그램 폴더를 바꿉니다.

```bash
./build.sh
```

`build.sh` 는 `app/` 의 Swift 파일을 모두 컴파일합니다. 새 파일은 그 폴더에 만들기만 하면 됩니다.

### 자체 테스트

규칙이 든 형식마다 `static func selfTest() -> Bool` 이 있고, `main.swift` 맨 위에서 `--self-test` 로 모두 부릅니다. 소리를 내거나 크롬을 쓰지 않습니다. 새 형식을 만들면 그 목록에 더하세요.

SwiftUI의 `@State` 는 쓰지 않습니다. Xcode 없이 명령줄 도구만 설치한 맥에서는 이 매크로를 풀지 못해 빌드가 실패합니다. 화면이 기억할 값은 `Model.swift` 의 `ViewModel` 에 둡니다.

앱 실행 파일은 `--list`(출력 기기와 출력을 열어 둔 앱 보기), `--log-to 파일`(설정을 바꾸지 않고 로그를 파일에도 적기)도 받습니다.

### 크롬 시험

```bash
node tests/run.mjs owner queue
```

이름을 주면 그것만 돌립니다. `--list` 는 이름을 보여 줍니다. 하나라도 실패하면 종료 코드가 1이고, 실패한 시나리오의 앱 로그를 보여 줍니다. 그 로그에는 출력 기기와 켜져 있는 앱의 이름이 들어 있으니 다른 곳에 붙이기 전에 확인하세요.

| 환경 변수 | 뜻 |
|---|---|
| `CHROME` | 크롬 실행 파일. 없으면 `/Applications` 와 `~/Applications` 에서 찾습니다 |
| `JOBS` | 동시에 띄울 크롬 수. 기본값 4. 12개를 한꺼번에 띄웠을 때는 시간이 밀려 잘못 실패했습니다 |

시험은 임시 폴더에 만든 시험용 앱, 버릴 크롬 프로필, 흉내 낸 음악 페이지(`localhost`)로 돌아갑니다. 설치된 앱과 그 설정, 개발자의 크롬 프로필과 연결 파일은 쓰지 않습니다. 끝나거나 실패하거나 Ctrl-C를 누르면 띄운 것과 임시 파일을 정리합니다.

- 돌리는 동안 시험용 앱의 아이콘이 메뉴 막대에 보입니다. `pages`, `clicks`, `about`, `logs`, `permission`, `upgrade`, `calls`, `guide`, `firstrun`, `languages`, `shortcut`, `spotify` 는 앱 창도 띄웁니다. 쓰고 있는 앱과 똑같이 생겼으니 헷갈리지 마세요. `clicks` 가 도는 동안에는 그 창을 누르지 마세요.
- `preview` 는 지금 출력 기기로 -60 dB의 아주 작은 소리를 냅니다. 크롬도 거의 들리지 않는 소리를 냅니다.
- `about` 과 `upgrade` 는 이 맥에 띄운 가짜 GitHub에 묻습니다. `upgrade` 는 시험용 앱을 실제로 두 번 업데이트하고 한 번 되돌립니다. 진짜 GitHub에는 접속하지 않습니다.
- `pages`, `about`, `logs`, `permission`, `firstrun`, `languages` 는 화면을 `build/screens` 에 그림으로 남깁니다. 눈으로 확인하기 위한 것입니다.
- 다른 앱의 소리와 마이크 사용, Spotify, 출력 기기 변경, 측정 권한은 흉내 냅니다. 단축키는 macOS에 실제로 등록하지만 누르는 것은 같은 이벤트를 보내 흉내 냅니다. 실제 YouTube Music과 Spotify, 통화 앱도 시험하지 않습니다. 이런 부분을 바꿨다면 설치해서 직접 확인하세요.

시험용 앱은 `tests/lib/testapp.mjs` 가 소스를 복사한 뒤 몇 군데를 바꿔 만듭니다. 배포하는 앱에 소켓이나 연결 이름을 바꾸는 통로를 두지 않기 위해서입니다. 바꿀 곳을 정확히 한 군데 찾지 못하면 어느 파일의 어떤 글인지 알리고 멈춥니다. 그때는 그 파일의 `EDITS` 를 소스에 맞추세요.

## 구조

```
크롬 확장 프로그램  <- 표준 입출력 ->  중계 프로세스  <- 유닉스 소켓 ->  앱
(background.js)                      (같은 실행 파일)                (Bridge.swift)
```

확장 프로그램은 본 것만 알리고, 음악을 틀고 멈출지는 앱이 정합니다. 앱은 0.4초마다 `main.swift` 의 `tick()` 에서 상태를 보고 지시를 보냅니다.

앱의 소스는 모두 `app/` 폴더에 있습니다. 이 문서에서 폴더 없이 적은 Swift 파일과 `Info.plist` 는 그 안의 것입니다.

| 파일 | 하는 일 |
|---|---|
| `main.swift` | 앱 시작, 자동 전환, 창 열고 닫기 |
| `Audio.swift` | 출력 기기 목록과 출력을 열어 둔 앱 찾기 |
| `Meter.swift` | 앱별 소리 크기 측정과 권한 확인 |
| `Switcher.swift` | 음악을 언제 멈추고 이어 틀지 정하는 규칙 |
| `Hold.swift` | 직접 멈췄거나 플레이리스트가 끝났을 때 멈춰 두는 규칙 |
| `Mic.swift` | 마이크를 쓰는 앱을 통화로 볼지, 끝난 뒤 언제 이어 틀지 |
| `Player.swift`, `Spotify.swift` | 이어서 재생할 음악 앱. YouTube Music은 `Bridge.swift` 가 맡습니다 |
| `Hotkey.swift` | 자동 전환 단축키 |
| `HotkeyTest.swift` | 단축키를 눌러 보는 줄, 눌렀을 때 할 일 정하기 |
| `Sensitivity.swift` | 소리 민감도와 앱별 기준, 이어진 소리 판단 |
| `Preview.swift` | 예시를 듣는 동안 음악을 멈췄다 이어 트는 순서 |
| `Notice.swift` | 메뉴 막대 알림의 색과 깜빡임 |
| `Power.swift` | 자동 전환 켜짐, 꺼짐, 잠시 꺼짐 상태 |
| `Bridge.swift` | 크롬 확장 프로그램과의 통신, 중계 프로세스 |
| `Extension.swift` | 크롬에서 도는 확장 프로그램이 최신인지 확인 |
| `Settings.swift` | 저장되는 설정, 테스트음 |
| `Model.swift` | 창에 보이는 현재 값, 상태 문구, 앱 목록 순서 |
| `Pages.swift`, `SoundsPage.swift`, `CallsPage.swift` | 앱 창의 화면들 |
| `Guide.swift` | 첫 설정 |
| `GuideSteps.swift` | 첫 설정의 진행 목록, 환영 화면과 움직임 |
| `Phrase.swift` | 언어 고르기와 번역된 글 찾기 |
| `Menus.swift` | 위쪽 메뉴, 메뉴 막대 아이콘의 메뉴, 도움말 |
| `LogView.swift` | 로그 창과 로그 화면이 함께 쓰는 글, 실시간 최근 기록 |
| `Windows.swift` | 로그와 사용법 창, 연결 및 권한 상태의 내용 |
| `About.swift` | 정보 창, 개발자 소개와 저장소 주소 |
| `Release.swift` | GitHub에 최신 버전 묻기, 버전 비교 |
| `Updater.swift` | 업데이트를 확인할 때, 알림, 일반 화면의 업데이트 부분 |
| `Installer.swift` | 업데이트를 받아 확인하고 바꾸기, 되돌리기 |
| `Place.swift` | 앱이 놓인 자리와 크롬이 있는지 |
| `Icons.swift` | 고를 수 있는 앱 아이콘 목록과 적용 |
| `Log.swift`, `SoundLog.swift` | 로그 보관과 저장, 앱별 소리 기록 |
| `Info.plist` | 앱 정보와 권한 안내 문구 |
| `build.sh` | 빌드, 자체 테스트, 설치 |
| `translations/` | 앱에 보이는 모든 글. 언어마다 파일 하나 |
| `tools/translations.py` | 번역 파일 확인, 앱과 확장에 넣기 |
| `extension/` | 크롬 확장 프로그램. `_locales` 는 빌드할 때 만들어집니다 |
| `icons/`, `icons/source/` | 앱 아이콘 그림과 그 원본 SVG |
| `tools/extension-icons.swift` | 확장 프로그램 아이콘 만들기 |
| `tools/release.sh`, `tools/signing.swift`, `tools/check-secrets.sh` | 릴리스, 업데이트 서명, 비밀 키가 들어갔는지 확인 |
| `tests/run.mjs`, `tests/lib/` | 크롬 시험 실행, 시험용 앱과 크롬과 가짜 페이지 |
| `tests/scenarios/` | 시나리오. 파일 하나가 하나입니다 |
| `tests/app/` | 시험용 앱에만 넣는 코드 |
| `tests/fixtures/extension-1.0/` | 앱 1.5까지 쓰던 확장 프로그램. 예전 버전과 함께 쓸 때를 시험합니다 |

## 앱과 확장 프로그램의 통신

앱은 켜질 때 `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/local.nonstopsound.json` 을 씁니다. 크롬은 이 파일을 보고 앱의 실행 파일을 한 번 더 띄우고, 그 중계 프로세스가 `~/Library/Application Support/NonStopSound/bridge.sock` 으로 이어 줍니다. 폴더와 소켓은 사용자 본인만 열 수 있습니다. 메시지는 4바이트 길이(리틀 엔디언) 뒤에 JSON이 붙는 크롬의 형식 그대로입니다.

앱이 보내는 것:

| 필드 | 뜻 |
|---|---|
| `want` | `play`, `pause`, `none`. 1.5 이하의 확장은 이것만 봅니다 |
| `start` | `true` 이면 멈춰 있는 음악을 한 번 틉니다 |
| `reload` | `true` 이면 확장 프로그램이 스스로 다시 읽습니다 |

확장이 답하는 것:

| 필드 | 뜻 |
|---|---|
| `others` | 음악 말고 소리 나는 탭이 있는지. 음소거한 탭은 세지 않습니다 |
| `open`, `hasSong`, `paused` | 음악 탭이 있는지, 고른 곡이 있는지, 멈춰 있는지 |
| `blocked` | 크롬이 자동 재생을 막았는지 |
| `title` | 곡 제목. 화면에만 쓰고 로그에 남기지 않습니다 |
| `version` | 확장 버전. 1.5 이하의 앱과 함께 쓰던 확장은 보내지 않습니다 |
| `stop` | 멈춘 까닭. `us` 앱의 지시, `paused` 지시 없이 멈춤, `ended` 끝까지 재생, `changing` 곡이 바뀌는 중, `asking` 계속 듣는지 묻는 창, `unknown` 재생을 본 적 없음 |
| `musicSounds` | 음악 탭에서 소리가 나는지. Spotify를 골랐을 때 다른 소리로 봅니다. 1.7 이하는 보내지 않습니다 |
| `call` | 통화 사이트가 열려 있는지. 1.7 이하는 보내지 않습니다 |
| `finished` | 끝난 곡이 건너뛰지 않고 90% 이상 나왔는지 |
| `restarted` | 끝난 플레이리스트를 `first` 첫 곡과 `last` 마지막 곡 중 어디부터 틀었는지 |

새 필드는 선택 값으로 더하세요. 사용자가 앱만 올리고 확장은 예전 것을 쓰는 동안이 있습니다.

## 음악을 틀고 멈추는 규칙

아래 숫자는 각 파일의 상수입니다.

**멈추고 이어 틀기** (`Switcher.swift`)

- 소리가 앱마다 정한 시간(기본 1초, Windows App 3초) 이상 이어지면 멈춥니다. 1.5초보다 짧게 끊긴 소리는 이어진 것으로 봅니다.
- 멈추게 한 소리가 2.5초 동안 없으면 이어 틉니다. 크롬의 다른 탭 때문이었다면 1초입니다.
- 다른 앱 때문에 멈춘 음악을 사용자가 직접 틀면 그 앱이 5초 동안 조용할 때까지 봐줍니다. 크롬의 다른 탭은 봐주지 않습니다.

**멈춰 두기** (`Hold.swift`)

- 듣던 곡이 지시 없이 멈춘 채 0.8초가 지나면 사용자가 멈춘 것으로 봅니다. 출력 기기가 바뀌기 전후 3초 안이면 아닙니다.
- 곡이 끝나고 4초 동안 다음 곡이 없으면 플레이리스트가 끝난 것으로 봅니다.
- 다시 틀 때 10초 안에 시작되지 않거나, 5초 이상 나오지 못하고 또 끝나는 일이 세 번 이어지면 멈춰 둡니다.
- 음악이 다시 나오거나, **음악 다시 재생** 을 누르거나, 자동 전환을 껐다 켜면 풀립니다.

**통화** (`Mic.swift`)

- 고른 앱이 마이크를 0.6초 넘게 열고 있으면 멈춥니다. 크롬은 통화 사이트가 열려 있을 때만 셉니다.
- macOS가 프로세스마다 알려 주는 `kAudioProcessPropertyIsRunningInput` 만 읽습니다. 소리를 받지 않으므로 마이크 권한도, 마이크 사용 표시도 필요 없습니다. 이 앱이 마이크 입력을 여는 코드는 넣지 마세요.
- 끝난 뒤 기다리는 동안 다시 열면 기다리기를 그만두고 계속 멈춰 둡니다.

**민감도** (`Sensitivity.swift`)

- 기준은 -70~-20 dB이고 기본값은 -60 dB입니다. 한 번 넘은 소리는 12 dB 작아질 때까지 이어진 것으로 보되, -60 dB보다 작은 소리까지 넓히지는 않습니다.

## 자주 하는 일

**앱 아이콘 더하기**: 1024x1024 PNG를 `icons/` 에 넣고 `Icons.swift` 의 `AppIcon.all` 에 한 줄을 더합니다. 맨 앞이 기본값이고 목록의 순서대로 보입니다. 파일 이름으로 고른 것을 기억하므로 이미 있는 파일의 이름은 바꾸지 마세요. 그림을 그린 SVG는 `icons/source/` 에 두며 앱에는 들어가지 않습니다. 기본 아이콘을 바꿨다면 확장 프로그램 아이콘도 다시 만듭니다.

```bash
swift tools/extension-icons.swift icons/1-cat.png extension/icons
```

**화면의 글 더하기**: 코드에 바로 적지 않고 `translations/` 의 모든 언어 파일에 같은 이름으로 넣은 뒤 `L("묶음.이름", ["값": 값])` 으로 씁니다. 번역하지 못한 언어에는 영어를 그대로 넣어 주세요. `static let` 에 담으면 언어를 바꿔도 그대로 남으니 `static var` 로 계산합니다. `python3 tools/translations.py` 가 빠진 글과 코드에 바로 적은 글을 찾아 줍니다. 빌드와 시험, 풀 리퀘스트에서도 돌아갑니다.

글을 JSON으로 둔 것은 GitHub의 편집 화면이 틀린 곳을 색으로 보여 주고, 몇째 줄이 틀렸는지 알려 줄 수 있고, 크롬 확장도 같은 형식을 쓰기 때문입니다. Apple의 `.strings` 는 줄 끝의 세미콜론 하나로 파일 전체가 읽히지 않습니다.

**README 고치기**: `README.md` 와 `docs/README.*.md` 는 같은 내용을 다섯 언어로 적은 것입니다. **하나를 고치면 나머지도 같은 커밋에서 함께 고칩니다.** 버튼 이름은 그 언어의 번역 파일에 있는 것을 씁니다. `python3 tools/translations.py` 가 제목, 그림, 코드 블록의 수가 같은지 확인합니다. 그림의 글은 `docs/story/언어.json` 에 있습니다.

**통화 앱 더하기**: `Mic.swift` 의 `CallApp` 목록에 이름과 앱 ID를 넣습니다. 앱 ID는 설치된 앱에서 `mdls -name kMDItemCFBundleIdentifier 앱경로` 로 확인합니다. 지금 있는 것은 설치된 앱, Apple의 앱 조회 서비스, Homebrew의 cask 자료로 확인했습니다. 크롬 통화 사이트는 `extension/background.js` 의 `CALLS`, `extension/manifest.json` 의 `host_permissions`, 다섯 언어의 README를 함께 고칩니다.

**설정 더하기**

1. `Settings.swift` 에 `@Published` 값을 만들고 `didSet` 에서 저장합니다. `init()` 에서 읽고, 저장된 값이 없으면 지금까지의 동작이 되게 합니다.
2. `Pages.swift` 나 `SoundsPage.swift` 의 알맞은 화면에 넣습니다. 메뉴에도 필요하면 `Menus.swift` 에 넣습니다.
3. 키를 `choices` 에 넣습니다. 그래야 **설정 초기화** 로 처음 값이 되고, 첫 설정을 끝내지 않고 닫았을 때 되돌아갑니다.
4. 규칙이 바뀌면 화면과 떨어진 형식에 두고 자체 테스트를 더합니다.

**정보 창 채우기**: 개발자 소개, GitHub 주소, 저장소 이름은 `About.swift` 의 `AboutInfo` 맨 위 세 줄에만 있습니다. 소개를 비워 두면 창에 보이지 않습니다. 주소는 `https://github.com/` 으로 시작해야 하고, 저장소는 `이름/저장소` 꼴이어야 합니다. 꼴이 틀리면 자체 테스트가 실패합니다. 저장소가 비어 있으면 업데이트도 확인하지 않습니다.

**시나리오 더하기**: `tests/scenarios/이름.mjs` 를 만들면 자동으로 목록에 들어갑니다. 이름은 영문 소문자로 짧게 합니다. 임시 폴더의 소켓 경로가 103바이트를 넘으면 안 되기 때문입니다.

```js
export default async (t) => {
  const music = await t.playing();                 // 앱이 음악을 틀 때까지 기다린다
  await music.press();                             // 페이지의 재생 버튼
  t.ok(await t.until(t.held, 4000), "직접 멈추면 멈춰 둔다");
};
```

`t` 에 든 도구는 `tests/lib/scenario.mjs` 에, `t.signal("이름")` 으로 앱에 보낼 수 있는 신호는 `tests/app/hooks.swift` 와 `tests/app/Test.swift` 에 있습니다.

**로그 더하기**: 곡 제목, 탭의 제목이나 주소는 남기지 않습니다. 되풀이될 수 있는 줄은 `main.swift` 의 `note` 처럼 바뀔 때만 적습니다.

## 버전 올리기

- **앱**: `Info.plist` 의 `CFBundleShortVersionString` 을 올립니다. [SemVer](https://semver.org/lang/ko/)대로 `1.11.0` 처럼 세 자리로 씁니다.
- **빌드 번호**: 만든 때(UTC+9)를 `build.sh` 가 넣습니다. 화면에는 `NSSBuild` 의 `20261228_0204` 가 보입니다. `CFBundleVersion` 에는 숫자와 점만 쓸 수 있어 `20261228.0204` 로 넣습니다. 새 버전인지는 빌드 번호가 아니라 버전으로만 봅니다.
- **확장 프로그램**: `extension/` 의 내용을 바꿨을 때만 `extension/manifest.json` 의 `version` 을 올립니다. 앱은 이 값을 비교해 폴더를 바꾸고 다시 읽으라고 하므로, 올리지 않으면 사용자의 크롬에서 예전 코드가 계속 돕니다. 앱 버전과 같을 필요는 없습니다.
- `CHANGELOG.md` 에 `## 1.11.0 - 날짜` 로 적습니다. 이 부분이 릴리스 설명이 됩니다.

`manifest.json` 의 `key` 는 확장 프로그램 ID를 고정하는 공개 키이며 비밀 값이 아닙니다. 바꾸면 ID가 달라지므로 `Bridge.swift` 의 `extensionID` 도 바꿔야 합니다.

## 릴리스

GitHub 명령줄 도구(`gh`)에 저장소 주인으로 로그인되어 있고 서명 키가 있어야 합니다. 버전과 `CHANGELOG.md` 를 고쳐 `main` 에 커밋한 뒤 부릅니다.

```bash
tools/release.sh
```

시험을 모두 돌리고, 애플 실리콘과 인텔에서 모두 도는 앱을 만들어 압축하고 서명한 뒤, 만든 파일을 다시 풀어 확인합니다. 올리지는 않고 올릴 내용을 보여 줍니다. 결과는 `build/release` 에 남습니다. 괜찮으면 올립니다.

```bash
tools/release.sh --publish
```

`main` 과 `v1.11.0` 꼴의 태그를 올리고 릴리스를 만듭니다. 앱은 이 태그와 `NonStopSound-버전.zip`, `.zip.sig` 라는 파일 이름을 찾으므로 손으로 바꾸지 마세요. 방금 시험을 통과한 커밋이면 `NSS_SKIP_TESTS="$(git rev-parse HEAD)"` 로 시험을 건너뛸 수 있습니다.

### 업데이트 서명 키

앱은 내려받은 파일의 Ed25519 서명을 `Installer.swift` 의 `publicKey` 로 확인합니다. 짝이 되는 비밀 키는 `~/.nonstopsound/release-signing.key` 에 있고 저장소에는 절대 넣지 않습니다. `tools/check-secrets.sh` 가 폴더, 커밋할 것, 커밋 기록, 압축 파일을 살펴 키가 들어 있으면 멈춥니다. 커밋할 때마다 돌게 하려면:

```bash
printf '#!/bin/sh\nexec tools/check-secrets.sh\n' > .git/hooks/pre-commit && chmod +x .git/hooks/pre-commit
```

**키를 따로 백업해 두세요.** 잃어버리면 이미 설치된 앱은 스스로 업데이트하지 못하고, 사용자가 새 버전을 직접 내려받아야 합니다. 다른 사람이 갖게 되면 가짜 업데이트를 만들 수 있습니다. 저장소를 갈라 따로 배포하려면 `swift tools/signing.swift new 키파일` 로 새 키를 만들고 `publicKey` 와 `About.swift` 의 저장소를 바꾸세요.

### 업데이트가 설치되는 순서

1. `Updater.swift` 가 때를 정해 최신 버전을 묻습니다. 연결하지 못하면 한 시간 넘게 쉽니다.
2. `Installer.swift` 가 파일과 서명을 받아 서명을 확인한 뒤에만 풉니다. 풀기 전에 경로와 링크를, 푼 뒤에 앱 ID, 버전, 필요한 macOS, 코드 서명을 확인합니다.
3. 쓰던 실행 파일을 `--finish-update` 로 한 번 더 띄우고 앱이 끝납니다. 띄운 쪽이 두 앱의 자리를 한 번에 맞바꾸고 새 앱을 켭니다.
4. 새 앱은 켜지고 2초 뒤에 `update-started` 파일로 알립니다. 30초 안에 알리지 않으면 되돌리고 쓰던 앱을 켭니다.

## 기본 단축키를 ⌃⌥⌘N으로 정한 까닭

2026년 12월에 [맥](https://support.apple.com/en-us/102650), [크롬](https://support.google.com/chrome/answer/157179), [Slack](https://slack.com/help/articles/201374536), [Zoom](https://support.zoom.com/hc/en/article?id=zm_kb&sysparm_article=KB0067050), Windows의 단축키 문서를 찾아 겹치지 않는 것을 확인했습니다. VS Code, Rectangle, Photoshop의 문서는 읽지 못해 확인하지 못했습니다. ⌃⌥⌘ 묶음에서 8, 쉼표, 마침표는 macOS가 씁니다. 앱은 macOS가 쓰거나 다른 앱이 먼저 독점해 등록한 단축키를 받지 않지만, 다른 앱이 메뉴로만 쓰는 단축키는 알 수 없습니다.

## 서명과 권한

macOS는 **시스템 오디오 녹음** 권한을 앱의 서명과 묶어 기억합니다. 인증서가 없으면 `build.sh` 는 임시로 서명하는데, 임시 서명은 빌드할 때마다 달라져 새로 설치하면 권한을 다시 허용해야 합니다. 배포하는 릴리스도 임시 서명이라 사용자도 업데이트할 때마다 겪습니다.

키체인에 `Non-Stop Sound Signing` 이라는 이름의 코드 서명 인증서가 있으면 그것으로 서명해 권한이 유지됩니다. 키체인 접근의 **인증서 지원 > 인증서 생성** 에서 자체 서명, 코드 서명 종류로 만들 수 있습니다. 이 인증서는 자기 맥에서 쓰기 위한 것이고, 다른 사람에게 앱 파일을 나눠 주려면 Apple 개발자 인증서와 공증이 따로 필요합니다.

인증서와 키 파일은 저장소에 넣지 마세요. `.gitignore` 가 흔한 확장자를 막아 둡니다.
