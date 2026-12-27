# Non-Stop Sound

맥에서 다른 소리가 나면 크롬의 YouTube Music을 멈추고, 그 소리가 그치면 이어서 재생하는 메뉴 막대 앱입니다.

- 고른 출력 기기로 소리가 나가고 있을 때만 동작합니다. 처음 켤 때 기기를 고르고, 메뉴의 **설정…** 에서 바꿀 수 있습니다.
- 크롬에서는 확장 프로그램이 음악 탭과 다른 탭을 구분합니다.
- 다른 앱은 실제로 나는 소리의 크기를 재서 판단합니다. 소리는 저장하지 않습니다.
- 앱마다 무시하거나, 소리가 1·3·5·10초 이상 이어질 때만 음악을 멈추게 할 수 있습니다. 기본값은 1초, Windows App은 3초입니다.

## 필요한 것

- macOS 14.4 이상
- Apple 명령줄 도구 (`xcode-select --install`)
- Google Chrome 116 이상

## 빌드와 설치

```bash
./build.sh
```

자체 테스트를 통과하면 아래 두 곳에 설치합니다. 이미 있던 것은 바꿉니다. 앱이 켜져 있으면 먼저 종료하세요.

- `~/Applications/Non-Stop Sound.app`
- `~/Applications/NonStopSound-extension`

새로 빌드하면 서명이 바뀌어 **시스템 오디오 녹음** 권한을 다시 허용해야 할 수 있습니다. 허용한 뒤에도 반영되지 않으면 앱을 껐다 켜세요.

## 크롬 확장 프로그램 추가

1. 앱을 한 번 실행합니다. 크롬과 통신하는 데 필요한 연결 파일을 앱이 만듭니다.
2. 크롬에서 `chrome://extensions` 를 열고 **개발자 모드** 를 켭니다.
3. `~/Applications/NonStopSound-extension` 폴더를 그 페이지로 끌어다 놓습니다.
4. 앱의 설정 창에서 크롬 연결이 **연결됨** 으로 바뀌는지 확인합니다. 30초쯤 걸릴 수 있습니다.

`manifest.json` 의 `key` 는 확장 프로그램 ID를 고정하는 공개 키이며 비밀 값이 아닙니다.

## 파일

| 파일 | 하는 일 |
|---|---|
| `main.swift` | 앱 시작, 자동 전환, 메뉴 막대 메뉴, 로그 |
| `Audio.swift` | 출력 기기 목록과 출력을 열어 둔 앱 찾기 |
| `Meter.swift` | 앱별 소리 크기 측정과 권한 확인 |
| `Switcher.swift` | 음악을 언제 멈추고 이어 틀지 정하는 규칙과 자체 테스트 |
| `Bridge.swift` | 크롬 확장 프로그램과의 통신 |
| `Settings.swift` | 저장되는 설정, 설정 창, 테스트음 |
| `Info.plist` | 앱 정보와 권한 안내 문구 |
| `build.sh` | 빌드, 자체 테스트, 설치 |
| `extension/manifest.json` | 확장 프로그램 정보와 권한 |
| `extension/background.js` | YouTube Music 탭 재생과 멈춤, 다른 탭의 소리 감지 |

## 자체 테스트

전환 규칙만 시험합니다. 소리를 내거나 크롬을 쓰지 않습니다.

```bash
"$HOME/Applications/Non-Stop Sound.app/Contents/MacOS/NonStopSound" --self-test
```

상태 로그는 `~/Library/Logs/NonStopSound.log` 에 남습니다.
