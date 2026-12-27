<!--
This page exists in five languages: README.md (Korean), docs/README.en.md, docs/README.ja.md, docs/README.zh-TW.md, docs/README.es.md
When you change one, change the others in the same commit. The words in the picture are in docs/story/<language>.json; run node docs/story/build.mjs to redraw it.
-->
<p align="center"><a href="../README.md">한국어</a> · <b>English</b> · <a href="README.ja.md">日本語</a> · <a href="README.zh-TW.md">繁體中文</a> · <a href="README.es.md">Español</a></p>

<p align="center"><img src="../icons/1-cat.png" width="180" alt="A cat wearing headphones, the Non-Stop Sound logo"></p>

<h1 align="center">Non-Stop Sound</h1>

<p align="center"><b>Play a video and your music pauses. When the video ends, your music picks up again.</b><br>A Mac menu bar app that pauses and resumes YouTube Music in Chrome for you</p>

<p align="center"><a href="https://github.com/Amylo-jh/non-stop-sound/releases/latest"><b>Download the latest version</b></a><br>macOS 14.4 or later · Google Chrome 116 or later · Free and open source</p>

> **The app itself is in Korean only for now.** This guide shows each Korean label with its meaning.

## Quick install

**1. Open the app**

1. Download `NonStopSound-<version>.zip` from the [latest release](https://github.com/Amylo-jh/non-stop-sound/releases/latest) and open it. You don't need the `.sig` file.
2. Move **Non-Stop Sound** to your **Applications** folder and open it. It won't work from anywhere else.
3. macOS blocks it the first time. Click **Done**, not **Move to Trash**.
4. Open **System Settings > Privacy & Security**, scroll down and click **Open Anyway**. macOS asks for your Mac password.

**2. Connect Chrome**

1. Enter `chrome://extensions` in Chrome's address bar and turn on **Developer mode** at the top right.
2. In the app window, click **확장 프로그램 폴더 보기** (Show extension folder). Drag the `NonStopSound-extension` folder it shows onto that Chrome page. Within about 30 seconds the app says **연결됨** (Connected).

**3. Start**

1. In the app window, pick the device you listen on, such as your headphones, and click **시작하기** (Start).
2. When macOS asks, allow **System Audio Recording**. Then click **다시 켜기** (Relaunch) under **연결 및 권한** (Connection and permissions) in the app. It only measures how loud other apps are and never saves any sound.

> **Why does macOS block it?** The app isn't notarized by Apple, which requires a paid Apple Developer Program membership. If that worries you, you can build it from source instead. Please don't turn off macOS security features. For the same reason, **you have to allow System Audio Recording again each time you install a new version.** The app reminds you when it opens.
>
> Tested on Apple silicon Macs. Not yet tested on an Intel Mac.

🐱 This app is 100% vibe-coded, so it can be a little clumsy at times. Give it a casual try, and if something seems off, let me know in [Issues](https://github.com/Amylo-jh/non-stop-sound/issues)!

## Why I made this

<p align="center"><img src="story/en.png" width="680" alt="You are browsing with music on and play a cat video. Until now you had to pause the music yourself and start it again when the video ended. With Non-Stop Sound the music pauses by itself and picks up again when the video ends."></p>

I was scrolling Twitter with music on when a cat video showed up. I hit play, but the music kept going, so I paused it myself and watched the video again from the start. When it ended, I had to start the music again myself, too.

It's the same when someone shares a cat Short on Discord. The video starts the moment I click it, but the music drowns it out, so I pause, watch and press play all over again. If I forget, it takes me a while to notice how quiet it is. Browsing just stopped being fun.

So I made an app that does the pausing and playing for me.

## How to use it

Open YouTube Music in Chrome and play a song. That's it. Carry on as usual.

| When | What happens |
|---|---|
| You play a video in another Chrome tab | The music pauses, then resumes when the sound stops |
| Another app makes a sound | The music pauses if it lasts longer than 1 second, then resumes when it stops |
| You pause the music yourself | It stays paused until you play it again |
| Your playlist ends | It starts over. You can have it stop and tell you instead |
| You listen on a device you didn't pick | Nothing |
| You want a break from it | Turn it off for 30 minutes or 1 hour from the menu bar icon |

Everything else, such as ignoring an app or choosing how loud a sound has to be, is under **설정…** (Settings) in the menu bar icon.

**Not working?** Open **연결 및 권한** (Connection and permissions) in the app window. It shows what's wrong, with buttons to fix it. If the music pauses for other tabs but not for other apps, the audio recording permission is the usual cause.

## Details

Click a topic to open it.

<details>
<summary><b>The app window</b></summary>

| Page | What you can do |
|---|---|
| 재생 (Playback) | See the current state and why, play the music again, choose what happens when a playlist ends, set the color of menu bar notices, turn automatic switching on or off, take a break, open YouTube Music |
| 기기 (Devices) | Pick the devices to keep music going on, play a test sound |
| 앱 소리 (App sounds) | Set the sensitivity and hear an example, see which apps are making sound, adjust each app (level, sensitivity, duration) |
| 연결 및 권한 (Connection and permissions) | See what's wrong, with buttons to fix it. An exclamation mark appears in the list when something needs your attention |
| 로그 (Log) | Watch recent entries live, open them in a separate window, export them, save them to a file |
| 일반 (General) | Open at login, updates, 10 app icons to choose from, version, guide, quit |

**Non-Stop Sound 정보** (About) at the bottom left opens the About window. While the window is open, the menus at the top of the screen offer the same features.

</details>

<details>
<summary><b>Sounds from other apps and sensitivity</b></summary>

The music pauses when another app's sound reaches a set level (-70 to -20 dB, -60 dB by default) and lasts for a set time. You can choose 1, 3, 5 or 10 seconds. The default is 1 second, or 3 seconds for Windows App. Under **앱 소리** (App sounds), **앱별 세부 설정** (Settings for each app) lets you adjust or ignore individual apps.

- Once a sound passes the level, it counts as continuing until it gets 12 dB quieter. This keeps the music from flickering on and off during the quiet parts of speech. It never extends to sounds below the default of -60 dB.
- **예시 듣기** (Hear an example) plays a sound whose loudest moment matches the level, on your current output device. If music is playing, it pauses briefly and then resumes. How loud it seems depends on your Mac's volume.
- If you play the music yourself after another app paused it, it keeps playing until that app has been quiet for more than 5 seconds. This doesn't apply to other Chrome tabs.
- For other Chrome tabs the app only knows whether they make sound, so sensitivity doesn't apply to them.
- Without the **System Audio Recording** permission the app can't measure loudness. It then doesn't pause for other apps, and the menu bar icon shows a warning.

</details>

<details>
<summary><b>When the music stays paused</b></summary>

If the music stops without the app asking it to, the app assumes you paused it and won't restart it after other sounds come and go. The menu bar explains why for 5 seconds, then a pause icon stays.

To resume, play it in YouTube Music, click **음악 다시 재생** (Play music again) in the menu or on the Playback page, or turn automatic switching off and on.

If no song follows within about 4 seconds of the last one ending, the app treats the playlist as finished and does what you chose under **플레이리스트가 끝나면** (When the playlist ends) on the Playback page.

- **처음부터 다시 재생** (Start over, the default): plays from the first song, or the last one if it can't find the first. If something else is making sound, it waits. If playback doesn't start within 10 seconds, or ends right away three times in a row, the app says it couldn't play again and stays paused.
- **멈추고 알려 주기** (Stop and tell me): tells you and stays paused, as when you pause it yourself.

These don't count as you pausing, so the music resumes:

- The app paused it because of another sound
- It stopped while a song was changing or loading
- It stopped within 3 seconds before or after the output device changed
- YouTube Music asked whether you're still listening
- Chrome blocked autoplay

</details>

<details>
<summary><b>Updates</b></summary>

Choose on the **일반** (General) page. The app checks once a day or once a week.

- **새 버전이 있으면 알림** (Tell me about new versions, the default): tells you once in the menu bar, then offers **설치** (Install), **변경 내용 보기** (See what changed) and **이 버전 건너뛰기** (Skip this version) in the menu and on the General page.
- **자동으로 설치** (Install automatically): installs and relaunches the app at a time when you aren't listening to something else and the app window is closed.
- **확인하지 않음** (Don't check): checks only when you click **지금 확인** (Check now).

The app installs a download only after verifying its signature with a public key built into the app, and goes back to your old version if the new one doesn't open. Your settings stay. The app also replaces the Chrome extension and has it reload.

**macOS withdraws the System Audio Recording permission with every update.** Without notarization and a developer certificate, each version looks like a different app. Until you allow it again, the music won't pause for other apps. Go to **System Settings > Privacy & Security > Screen & System Audio Recording** and turn on Non-Stop Sound in the **System Audio Recording Only** list. If it's already on, turn it off and on. Then click **다시 켜기** (Relaunch) in the app.

</details>

<details>
<summary><b>Permissions and privacy</b></summary>

| What | Why |
|---|---|
| macOS System Audio Recording | Measures how loud other apps are. Only the peak level is used. Sound is never saved or sent |
| Chrome: access to `music.youtube.com`, scripting | Plays and pauses the music tab and finds out why it stopped |
| Chrome: native messaging | Lets the extension talk to the app on this Mac |
| Chrome: storage, alarms | Remembers the address of the last song inside Chrome and retries a lost connection every 30 seconds |

- The app and the extension talk to each other only within this Mac.
- The app goes online only for updates. It asks GitHub for the latest version and downloads the file when installing. It sends only the repository name and the version to download, never your settings, logs, or current app or macOS version. As with any connection, GitHub can see your IP address. With **확인하지 않음** (Don't check), the app never goes online by itself.
- For other tabs it sees only whether they make sound. It has no permission to read their addresses or titles.
- The title of the current song is shown in the app but never saved.
- The app's settings keep the names and IDs of the output devices you picked, and the names and rules of apps that have made sound.

</details>

<details>
<summary><b>Log</b></summary>

The bottom of the Log page shows the last 300 lines live, and **로그 보기** (View log) opens everything in a separate window. Up to 1 MB is kept in memory only and disappears when you quit the app.

If you turn on **로그를 파일로 저장** (Save log to a file), it is also saved to `NonStopSound.log` in the folder you choose. Past the size you set (1, 5 or 20 MB), the oldest lines are removed. The default folder is `~/Library/Logs/NonStopSound`.

The log records when each app's sound starts and ends, its level and length, why the music paused or resumed, commands sent to the music tab and their results, and changes to permissions and connections. It never records song titles or tab information. Each app gets at most 10 lines a minute, and the rest are summed up as a count.

</details>

<details>
<summary><b>Known limits</b></summary>

- It only controls YouTube Music in Google Chrome. Sound from other browsers is treated like sound from any other app.
- If you add the extension to several Chrome profiles, only the first one to connect works.
- The app judges whether you paused the music or the playlist ended from the state of the YouTube Music page. This can go wrong if the site changes. Automated tests use a mock page, not the real site.
- Sensitivity can't be applied to other Chrome tabs. Even a very quiet sound can pause the music.
- It is built to run on Intel Macs too, but hasn't been tested on one.
- The app's screens and log are in Korean only.

</details>

<details>
<summary><b>Build from source</b></summary>

You need Apple's command line tools (`xcode-select --install`). Quit the app first if it's running.

```bash
./build.sh
```

If the self-tests pass, this installs to the two places below, replacing what was there.

- `~/Applications/Non-Stop Sound.app`
- `~/Applications/NonStopSound-extension`

To build and run the self-tests without installing, use `./build.sh --check`.

</details>

## Contributing

Building, testing and the source layout are covered in [CONTRIBUTING.md](../CONTRIBUTING.md), and changes in each version in [CHANGELOG.md](../CHANGELOG.md). Both are in Korean. This translation hasn't been checked by a native speaker, so corrections are welcome.

Released under the [MIT License](../LICENSE), including the pictures and icons.
