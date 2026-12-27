// 업데이트를 가짜 GitHub에서 찾아 받고, 앱을 실제로 바꿔 다시 켠다. 잘못된 파일은 받지 않고, 켜지지 않으면 되돌린다.
import { execFileSync } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";

export default async (t) => {
  const music = await t.playing();
  const made = [];
  const shot = async (name, from) => { await t.sleep(1000); made.push(await t.shot(name, from)); };
  const now = () => t.read("update.txt");
  const sees = (text, ms = 6000) => t.until(() => now().includes(text), ms);
  const old = t.plist("CFBundleShortVersionString");
  const about = (more) => t.about({ github: "https://github.com/example", repository: "example/app", ...more });
  about();
  t.signal("watch-update");

  t.release("9.0.0", Buffer.from("x"));
  t.signal("update-due");
  await t.sleep(2500);
  t.ok(t.requests().length === 0, "확인하지 않음이면 GitHub에 묻지 않는다");
  t.signal("update-notify");
  t.ok(await sees("찾음 9.0.0") && t.requests().length === 1, "알림이면 때가 됐을 때 한 번 묻는다");
  t.ok(now().includes("메뉴 설치/변경 내용 보기/이 버전 건너뛰기") && now().includes("막대 새 버전 9.0.0"), "메뉴 막대와 메뉴에 새 버전을 알린다");
  await t.sleep(2500);
  t.ok(t.requests().length === 1, "다음 때까지 다시 묻지 않는다");

  t.signal("light"); t.signal("page-general"); t.signal("size-760x560");
  await shot("update-found-light");
  t.signal("size-640x440"); t.signal("dark");
  await shot("update-found-dark-small");

  const refuses = async (archive, signature, wanted, label, version = "9.0.0") => {
    t.release(version, archive, signature);
    t.signal("update-go");
    const right = await sees(wanted);
    t.ok(right && t.plist("CFBundleShortVersionString") === old, label);
    if (!right) console.log(now());
    await t.sleep(500);
  };
  const good = t.makeUpdate("9.0.0", (app) => t.copyExtension(`${app}/Contents/Resources/extension`, { version: "9.0" }));
  await refuses(good, t.signed(good, t.otherKey()), "서명이 맞지", "다른 키로 서명한 파일은 받지 않는다");
  await refuses(good, null, "아직 없습니다", "서명 파일이 없으면 받지 않는다");
  const changed = Buffer.from(good); changed[1000] ^= 1;
  await refuses(changed, t.signed(good), "서명이 맞지", "한 글자라도 바뀌면 받지 않는다");
  await refuses(good.subarray(0, 200000), undefined, "내용이 올바르지", "잘린 압축 파일은 풀지 않는다");
  await refuses({ pretend: 70_000_000 }, t.signed(good), "너무 큽니다", "너무 큰 파일은 받지 않는다");
  await refuses(t.makeUpdate("0.5"), undefined, "새로운 버전이 아닙니다", "낮은 버전으로 바꾸지 않는다");
  await refuses(t.makeUpdate("9.0.0", (app) => execFileSync("plutil", ["-replace", "CFBundleIdentifier", "-string", "com.example.other", `${app}/Contents/Info.plist`])),
    undefined, "다른 앱이", "다른 앱은 받지 않는다");
  const trick = (code) => { execFileSync("/usr/bin/python3", ["-c", `import zipfile,sys\nz=zipfile.ZipFile(sys.argv[1],"a")\n${code}\nz.close()`, `${t.base}/make/a.zip`]); return readFileSync(`${t.base}/make/a.zip`); };
  t.makeUpdate("9.0.0");
  await refuses(trick('z.writestr("Non-Stop Sound.app/../../escaped.txt","x")'), undefined, "내용이 올바르지", "밖으로 나가는 경로가 있으면 풀지 않는다");
  t.makeUpdate("9.0.0");
  await refuses(trick('i=zipfile.ZipInfo("Non-Stop Sound.app/Contents/link"); i.create_system=3; i.external_attr=0o120777<<16; z.writestr(i,"/etc")'),
    undefined, "내용이 올바르지", "링크가 있으면 풀지 않는다");
  await refuses(t.makeUpdate("9.0.0", (app) => execFileSync("plutil", ["-replace", "LSMinimumSystemVersion", "-string", "99.0", `${app}/Contents/Info.plist`])),
    undefined, "macOS 99.0", "이 macOS에서 돌지 않는 버전은 받지 않는다");
  t.signal("light"); t.signal("size-760x560");
  await shot("update-failed-light");

  t.signal("update-skip");
  t.ok(await sees("찾음 없음"), "이 버전 건너뛰기");
  t.signal("update-due");
  await t.sleep(2500);
  t.ok(now().includes("찾음 없음"), "건너뛴 버전은 다시 알리지 않는다");
  t.signal("update-check");
  t.ok(await sees("찾음 9.0.0"), "직접 확인하면 다시 보인다");

  // 켜지자마자 끝나는 버전
  await music.press();
  await t.until(t.held, 4000);
  t.release("9.0.0", t.makeUpdate("9.0.0", (app) => writeFileSync(`${app}/Contents/MacOS/NonStopSound`, readFileSync("/usr/bin/false"))));
  t.signal("update-go");
  t.ok(await t.until(() => t.secondLog().includes("업데이트 되돌림: 9.0.0"), 30000) && t.plist("CFBundleShortVersionString") === old,
    "새 버전이 켜지지 않으면 쓰던 버전으로 되돌리고 다시 켠다");
  t.ok(t.secondLog().includes(`앱 시작 ${old}`) && t.secondLog().includes("멈춰 둔 채로 이어감"), "직접 멈춘 음악은 앱이 다시 켜져도 멈춰 둔다");
  t.ok(await sees("되돌렸습니다"), "되돌린 것을 알린다");

  t.release("9.0.0", good);
  t.signal("update-go");
  t.ok(await t.until(() => t.secondLog().includes("앱 시작 9.0.0"), 20000) && t.plist("CFBundleShortVersionString") === "9.0.0", "설치를 누르면 새 버전으로 바꾸고 다시 켠다");
  t.ok(await t.until(() => t.secondLog().includes("확장 프로그램 버전: 9.0"), 45000), "확장 프로그램도 새 버전으로 바뀐다");
  t.ok(await music.paused(), "그동안에도 멈춰 둔 음악은 틀지 않는다");
  t.ok(await sees("찾음 없음") && now().includes("방식 notify"), "설정이 그대로이고 새 버전 표시는 사라진다");

  // 이번에는 open으로 켜진 앱이 스스로 바꾼다. 터미널의 권한이 섞이지 않는다.
  t.signal("other", "0.5");
  await music.press();
  await t.sleep(1500);
  t.release("9.1.0", t.makeUpdate("9.1.0"));
  t.signal("replay");
  t.signal("update-install");
  t.signal("page-general");
  await shot("update-auto-light");
  t.signal("update-due");
  t.ok(await sees("찾음 9.1.0") && !await t.until(() => t.secondLog().includes("앱 시작 9.1.0"), 5000), "자동으로 설치해도 창을 보고 있는 동안에는 기다린다");
  t.signal("close-window");
  t.clear("other");
  t.ok(await t.until(() => t.secondLog().includes("앱 시작 9.1.0"), 30000) && t.plist("CFBundleShortVersionString") === "9.1.0", "조용할 때 스스로 설치하고 다시 켠다");
  t.ok(existsSync(`${t.app}/Contents/MacOS/NonStopSound`) && await t.until(() => { try { execFileSync("pgrep", ["-f", `finish-update.*${t.app}`]); return false; } catch { return true; } }, 8000), "바꾸는 일을 맡은 쪽도 끝난다");

  t.signal("lost-permission"); t.signal("light"); t.signal("page-status"); t.signal("size-760x560");
  await shot("status-updated-light");
  about(); t.signal("open-about");
  t.release("9.2.0", Buffer.from("x"));
  t.signal("update-check");
  await sees("찾음 9.2.0");
  t.signal("update-notify");
  await shot("about-update-light", "about");
  t.ok(made.every(Boolean), `그림 ${made.length}장을 build/screens에 남긴다`);
};
