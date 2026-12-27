// 시나리오 하나를 돌린다. run.mjs가 시나리오마다 따로 띄운다: node scenario.mjs 이름 저장소 임시폴더
import { execFileSync, spawn } from "node:child_process";
import { generateKeyPairSync, sign } from "node:crypto";
import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { launchChrome, sleep } from "./chrome.mjs";
import { servePages } from "./pages.mjs";

const [name, root, temp] = process.argv.slice(2);
const base = `${temp}/${name}`, app = `${base}/Test.app`, id = `local.nonstopsound.test.${name}`;
let failed = 0, stopping = false, child, chrome, pages;

const read = () => existsSync(`${base}/log.txt`) ? readFileSync(`${base}/log.txt`, "utf8") : "";
const ok = (passed, label) => { console.log(`${passed ? "ok  " : "FAIL"} ${name}: ${label}`); if (!passed) failed++; };

async function until(check, ms) {
  for (const end = Date.now() + ms; Date.now() < end; await sleep(150)) if (await check()) return true;
  return Boolean(await check());
}

/** 확장을 시험용 주소와 앱 이름에 맞춰 복사한다. from을 주지 않으면 저장소의 확장이다. */
function copyExtension(folder, { version, from = `${root}/extension` } = {}) {
  mkdirSync(folder, { recursive: true });
  const change = (text, a, b) => { if (!text.includes(a)) throw new Error(`background.js에서 찾지 못함: ${a}`); return text.replace(a, b); };
  let code = readFileSync(`${from}/background.js`, "utf8");
  code = change(code, '"local.nonstopsound"', '"local.nonstopsound.test"');
  code = change(code, '"https://music.youtube.com/*"', '"http://localhost/*"');
  if (code.includes("const CALLS")) code = change(code, '"https://meet.google.com/*"', '"http://call.localhost/*"');
  writeFileSync(`${folder}/background.js`, code);
  const manifest = JSON.parse(readFileSync(`${from}/manifest.json`, "utf8"));
  manifest.host_permissions = manifest.host_permissions.length > 1 ? ["http://localhost/*", "http://call.localhost/*"] : ["http://localhost/*"];
  if (version) manifest.version = version;
  if (manifest.default_locale) cpSync(`${from}/_locales`, `${folder}/_locales`, { recursive: true });
  if (manifest.icons) cpSync(`${from}/icons`, `${folder}/icons`, { recursive: true });
  writeFileSync(`${folder}/manifest.json`, JSON.stringify(manifest));
}

const key = generateKeyPairSync("ed25519");
const publicKey = key.publicKey.export({ type: "spki", format: "der" }).subarray(-32).toString("base64");
const signed = (archive, by = key) => Buffer.from(sign(null, archive, by.privateKey).toString("base64") + "\n");

/** 지금 도는 시험용 앱으로 새 버전의 압축 파일을 만든다. change(앱 폴더)로 서명하기 전에 고칠 수 있다. */
function makeUpdate(version, change = () => {}) {
  const folder = `${base}/make`, made = `${folder}/Non-Stop Sound.app`;
  rmSync(folder, { recursive: true, force: true });
  mkdirSync(folder, { recursive: true });
  execFileSync("ditto", [app, made]);
  execFileSync("plutil", ["-replace", "CFBundleShortVersionString", "-string", version, `${made}/Contents/Info.plist`]);
  change(made);
  execFileSync("codesign", ["--force", "--sign", "-", made], { stdio: "ignore" });
  execFileSync("ditto", ["-c", "-k", "--norsrc", "--noextattr", "--noacl", "--keepParent", made, `${folder}/a.zip`]);
  return readFileSync(`${folder}/a.zip`);
}

const defaults = (...args) => execFileSync("defaults", args, { stdio: "ignore" });

async function start({ fresh = false } = {}) {
  // 유닉스 소켓 경로는 103바이트를 넘을 수 없다.
  const socket = `${base}/NonStopSound/bridge.sock`;
  if (Buffer.byteLength(socket) > 103) throw new Error(`임시 폴더 경로가 너무 깁니다. TMPDIR을 짧은 곳으로 정해 주세요: ${socket}`);
  mkdirSync(`${base}/Google/Chrome`, { recursive: true });
  cpSync(`${temp}/Contents`, `${app}/Contents`, { recursive: true });
  mkdirSync(`${app}/Contents/MacOS`, { recursive: true });
  cpSync(`${temp}/NonStopSound`, `${app}/Contents/MacOS/NonStopSound`);
  cpSync(`${root}/icons`, `${app}/Contents/Resources/icons`, { recursive: true });
  execFileSync("plutil", ["-replace", "CFBundleIdentifier", "-string", id, `${app}/Contents/Info.plist`]);
  // 이 맥의 가짜 GitHub에 http로 물을 수 있게 한다. 배포하는 앱에는 없다.
  execFileSync("plutil", ["-insert", "NSAppTransportSecurity", "-json", '{"NSAllowsLocalNetworking":true}', `${app}/Contents/Info.plist`]);
  execFileSync("codesign", ["--force", "--sign", "-", app], { stdio: "ignore" });
  copyExtension(`${base}/ext`);
  if (!fresh) for (const key of ["setupDone", "allDevices"]) defaults("write", id, key, "-bool", "true");
  defaults("write", id, "apps", "-dict", "com.google.Chrome", "Google Chrome", "com.apple.finder", "Finder", "com.example.closed", "꺼진 앱", "other", "다른 앱");
  defaults("write", id, "sensitivities", "-dict", "com.example.closed", "-float", "-35");
  defaults("write", id, "language", "ko");                        // 확인하는 글이 한국어다
  defaults("write", id, "updateMode", "never");                   // 업데이트를 시험하는 시나리오만 켠다
  defaults("write", id, "AppleKeyboardUIMode", "-int", "2");      // Tab으로 버튼까지 옮겨 간다
  child = spawn(`${app}/Contents/MacOS/NonStopSound`, ["--log-to", `${base}/log.txt`], { stdio: "ignore" });
  await sleep(800);
  pages = await servePages();
  chrome = await launchChrome(`${base}/Google/Chrome`);
}

async function stop(code) {
  if (stopping) return;
  stopping = true;
  await chrome?.close().catch(() => {});
  if (child && child.exitCode === null && child.signalCode === null) {
    const gone = new Promise((resolve) => child.once("exit", resolve));
    child.kill();
    await Promise.race([gone, sleep(3000)]);
    child.kill("SIGKILL");
  }
  // 앱이 스스로 다시 켠 것은 child가 아니다.
  try { execFileSync("pkill", ["-f", `${app}/Contents/MacOS/`]); await sleep(500); } catch {}
  pages?.close();
  try { defaults("delete", id); } catch {}
  await sleep(300);
  rmSync(`${homedir()}/Library/Preferences/${id}.plist`, { force: true });
  if (failed && code !== 130) console.log(`--- ${name} 앱 로그\n${read()}--- 다시 켠 뒤\n${t.secondLog()}`);
  process.exit(code ?? (failed ? 1 : 0));
}
for (const signal of ["SIGINT", "SIGTERM", "SIGHUP"]) process.on(signal, () => stop(130));

async function openMusic() {
  const tab = await chrome.open(`http://localhost:${pages.port}/`);
  await until(() => tab.eval('typeof look === "function"').catch(() => false), 6000);
  const look = () => tab.eval("look()");
  const run = (code) => tab.eval(`${code}; 1`, true);
  return {
    look, run,
    playing: async () => !(await look()).paused,
    paused: async () => (await look()).paused,
    plays: async (song) => { const now = await look(); return now.song === song && !now.paused; },
    press: () => run("press()"),
    /** 마지막 곡을 틀고 끝 가까이로 옮긴다. */
    finishList: async () => { await run("load(songs.length - 1, true)"); await sleep(1800); await run("nearEnd()"); },
  };
}

const t = {
  base, root, ok, until, sleep, copyExtension,
  log: read,
  /** 앱을 다시 켠 뒤의 로그. */
  secondLog: () => existsSync(`${base}/log2.txt`) ? readFileSync(`${base}/log2.txt`, "utf8") : "",
  /** 앱이 남긴 시험용 파일의 내용. 없으면 빈 글이다. */
  read: (file) => existsSync(`${base}/${file}`) ? readFileSync(`${base}/${file}`, "utf8") : "",
  count: (text) => read().split(text).length - 1,
  /** 앱에 시험 신호를 보낸다. tests/app/hooks.swift가 읽는다. */
  signal: (file, text = "") => writeFileSync(`${base}/${file}`, text),
  clear: (file) => rmSync(`${base}/${file}`, { force: true }),
  load: (folder = `${base}/ext`) => chrome.loadExtension(folder),
  openMusic,
  /** 아무 주소나 여는 탭. */
  open: (host) => chrome.open(`http://${host}:${pages.port}/`),
  /** 확장을 넣고 음악 탭을 연 뒤, 앱이 음악을 틀 때까지 기다린다. */
  playing: async () => {
    await t.load();
    const music = await openMusic();
    if (!await until(music.playing, 12000)) throw new Error("앱이 음악을 틀지 않았습니다");
    await sleep(1300);
    return music;
  },
  /** 소리 내는 다른 탭. */
  openOther: async () => {
    const tab = await chrome.open(`http://127.0.0.1:${pages.port}/`);
    await sleep(300);
    await tab.eval('document.querySelector("audio").play().then(() => 1)', true);
    return tab;
  },
  /** 정보 창에 보일 값. 최신 버전은 가짜 GitHub에 묻는다. */
  about: (values = {}) => t.signal("about", JSON.stringify({ api: `http://127.0.0.1:${pages.port}`, key: publicKey, ...values })),
  /** 앱이 갑자기 꺼진 것처럼 끝내고, 다시 켠다. */
  crash: () => { try { execFileSync("pkill", ["-9", "-f", `${app}/Contents/MacOS/NonStopSound --log-to`]); } catch {} },
  reopen: () => {
    rmSync(`${base}/log2.txt`, { force: true });
    execFileSync("open", ["-g", app, "--args", "--log-to", `${base}/log2.txt`]);
  },
  /** 저장된 설정 전부. 창 위치처럼 macOS가 적는 것은 뺀다. */
  settings: () => {
    const all = JSON.parse(execFileSync("python3", ["-c", "import plistlib,sys,json; print(json.dumps(plistlib.loads(sys.stdin.buffer.read()), default=str, sort_keys=True))"],
      { input: execFileSync("defaults", ["export", id, "-"]) }));
    return Object.fromEntries(Object.entries(all).filter(([key]) => !/^(NS|SU)/.test(key)));
  },
  app, makeUpdate, signed, otherKey: () => generateKeyPairSync("ed25519"),
  /** 가짜 GitHub 릴리스에 파일을 올린다. signature를 null로 주면 서명 파일이 없다. */
  release: (version, archive, signature = signed(archive)) => {
    const name = `v${version}/NonStopSound-${version}.zip`;
    pages.github.files = { [name]: archive, ...(signature && { [`${name}.sig`]: signature }) };
    t.github({ body: JSON.stringify({ tag_name: `v${version}` }) });
  },
  plist: (name) => execFileSync("plutil", ["-extract", name, "raw", `${app}/Contents/Info.plist`]).toString().trim(),
  /** 가짜 GitHub의 다음 답 { status, body, delay, location }과 지금까지 받은 요청들. */
  github: (answer) => Object.assign(pages.github, { status: 200, body: "", delay: 0, location: undefined }, answer),
  requests: () => pages.github.requests,
  held: () => { const log = read(); return log.lastIndexOf("음악을 멈춰 둠") > log.lastIndexOf("멈춰 두기 끝"); },
  staysPaused: async (music, ms) => {
    for (const end = Date.now() + ms; Date.now() < end; await sleep(100)) if (await music.playing()) return false;
    return true;
  },
  /** 확장과 앱을 잇는 프로세스를 끝내 연결을 끊는다. */
  cutConnection: () => execFileSync("pkill", ["-f", `${app}/.*chrome-extension`]),
  /** 창을 그림으로 저장소의 build/screens에 남긴다. */
  shot: async (file, from = "window") => {
    t.signal(from === "frames" ? from : `shot-${from}`);
    const got = await until(() => existsSync(`${base}/${from}.png`), 4000);
    mkdirSync(`${root}/build/screens`, { recursive: true });
    if (got) { cpSync(`${base}/${from}.png`, `${root}/build/screens/${file}.png`); rmSync(`${base}/${from}.png`); }
    return got;
  },
};

try {
  const scenario = await import(`../scenarios/${name}.mjs`);
  await start(scenario);           // fresh를 내보내면 처음 켠 사람처럼 시작한다
  await scenario.default(t);
} catch (error) {
  if (!stopping) ok(false, String(error.stack));
}
await stop();
