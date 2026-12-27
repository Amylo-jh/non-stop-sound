// Non-Stop Sound 앱이 1초마다 보내는 지시(want)를 YouTube Music 탭에 적용하고 상태를 돌려준다.
// 다른 탭은 "소리가 나는지"만 본다. 주소나 내용은 읽을 권한이 없다.
const HOST = "local.nonstopsound";
const MUSIC = "https://music.youtube.com/*";

let port = null;
let want = "none";          // play | pause | none
let musicTabId = null;
let lastRestore = 0;
let running = false;
let again = false;

function connect() {
  if (port) return;
  const p = chrome.runtime.connectNative(HOST);
  port = p;
  p.onMessage.addListener((message) => { want = message.want; step(); });
  p.onDisconnect.addListener(() => {
    void chrome.runtime.lastError;   // 앱이 꺼져 있으면 정상
    if (port === p) port = null;
  });
}

// 한 번에 하나씩만 실행하고, 그사이 들어온 요청은 한 번으로 합친다.
async function step() {
  if (running) { again = true; return; }
  running = true;
  try {
    do {
      again = false;
      const state = await apply();
      port?.postMessage(state);
    } while (again);
  } catch (error) {
    console.warn(error);
  } finally {
    running = false;
  }
}

async function apply() {
  const music = await chrome.tabs.query({ url: MUSIC });
  const musicIds = new Set(music.map((t) => t.id));
  const audible = await chrome.tabs.query({ audible: true });
  const others = audible.some((t) => !musicIds.has(t.id) && !t.mutedInfo?.muted);

  const state = { others, open: false, hasSong: false, paused: true, blocked: false, title: "" };
  const tab = pick(music);
  if (!tab) return state;
  state.open = true;
  if (tab.id !== musicTabId) {
    musicTabId = tab.id;
    await chrome.tabs.update(tab.id, { autoDiscardable: false });
  }
  if (tab.discarded) {
    if (want === "play") await chrome.tabs.reload(tab.id);
    return state;
  }
  if (tab.status !== "complete") return state;

  const [{ result }] = await chrome.scripting.executeScript({
    target: { tabId: tab.id }, world: "MAIN", func: control, args: [want],
  });
  if (!result) return state;
  const { url, ...player } = result;
  Object.assign(state, player);

  if (state.hasSong) {
    const { last } = await chrome.storage.local.get("last");
    if (last !== url) await chrome.storage.local.set({ last: url });
  } else if (want === "play" && Date.now() - lastRestore > 30000) {
    // 새로 연 창이라 고른 곡이 없으면 마지막으로 듣던 곡을 연다.
    const { last } = await chrome.storage.local.get("last");
    if (last) {
      lastRestore = Date.now();
      await chrome.tabs.update(tab.id, { url: last });
    }
  }
  return state;
}

function pick(tabs) {
  const current = tabs.find((t) => t.id === musicTabId);
  const playing = tabs.find((t) => t.audible);
  return current?.audible ? current : playing ?? current ?? tabs[0];
}

// YouTube Music 페이지 안에서 실행된다.
async function control(want) {
  const video = document.querySelector("video");
  const player = document.getElementById("movie_player");
  const data = player?.getVideoData?.() ?? {};
  const list = player?.getPlaylistId?.() || new URL(location.href).searchParams.get("list");
  const hasSong = Boolean(video && data.video_id && (video.currentSrc || video.src));
  let blocked = false;
  if (hasSong && want === "play" && video.paused) {
    player.playVideo?.();
    const result = await Promise.race([
      video.play().then(() => "ok", (e) => e.name),
      new Promise((resolve) => setTimeout(resolve, 500, "waiting")),
    ]);
    blocked = result === "NotAllowedError";
  } else if (hasSong && want === "pause" && !video.paused) {
    player.pauseVideo?.();
    video.pause();
  }
  const url = new URL("https://music.youtube.com/watch");
  url.searchParams.set("v", data.video_id ?? "");
  if (list) url.searchParams.set("list", list);
  return { hasSong, paused: !video || video.paused, blocked, title: data.title ?? "", url: url.href };
}

chrome.tabs.onUpdated.addListener((_id, change) => {
  if (change.audible === undefined && change.mutedInfo === undefined) return;
  connect();
  step();
});
chrome.alarms.onAlarm.addListener(connect);
chrome.runtime.onInstalled.addListener(connect);
chrome.runtime.onStartup.addListener(connect);
chrome.alarms.create("connect", { periodInMinutes: 0.5 });
connect();
