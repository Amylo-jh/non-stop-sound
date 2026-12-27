// Non-Stop Sound 앱이 1초마다 보내는 지시(want)를 YouTube Music 탭에 적용하고 상태를 돌려준다.
// 다른 탭은 "소리가 나는지"만 본다. 통화 사이트는 그 주소의 탭이 열려 있는지만 확인하고, 그 안에서 아무것도 실행하지 않는다.
// 그 밖의 탭은 주소나 내용을 읽을 권한이 없다.
// 멈춘 음악을 다시 틀지는 앱이 정한다. 여기서는 왜 멈췄는지만 알리고, 앱이 start를 보낸 때에만 한 번 튼다.
const HOST = "local.nonstopsound";
const MUSIC = "https://music.youtube.com/*";
const CALLS = ["https://meet.google.com/*", "https://teams.microsoft.com/*", "https://teams.live.com/*", "https://app.zoom.us/*", "https://discord.com/*"];

let port = null;
const VERSION = chrome.runtime.getManifest().version;
let want = "none";          // play | pause | none
let start = false;          // 멈춰 있는 음악을 틀라는 지시. 한 번 쓰면 사라진다.
let musicTabId = null;
let lastRestore = 0;
let running = false;
let again = false;

function connect() {
  if (port) return;
  const p = chrome.runtime.connectNative(HOST);
  port = p;
  p.onMessage.addListener((message) => {
    // 폴더에 새 버전이 설치됐다. 끌어다 놓은 확장은 다시 읽어야 바뀐다.
    if (message.reload) return chrome.runtime.reload();
    want = message.want;
    if (message.start) start = true;
    if (want !== "play") start = false;
    step();
  });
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
  const starting = start;
  start = false;
  const music = await chrome.tabs.query({ url: MUSIC });
  const musicIds = new Set(music.map((t) => t.id));
  const audible = await chrome.tabs.query({ audible: true });
  const others = audible.some((t) => !musicIds.has(t.id) && !t.mutedInfo?.muted);

  // 앱이 Spotify를 이어 틀 때는 음악 탭도 다른 소리다.
  const musicSounds = music.some((t) => t.audible && !t.mutedInfo?.muted);
  const call = (await chrome.tabs.query({ url: CALLS })).length > 0;

  const state = { others, musicSounds, call, open: false, hasSong: false, paused: true, blocked: false, title: "",
    version: VERSION, stop: "unknown" };
  const tab = pick(music);
  if (!tab) return state;
  state.open = true;
  if (tab.id !== musicTabId) {
    musicTabId = tab.id;
    await chrome.tabs.update(tab.id, { autoDiscardable: false });
  }
  if (tab.discarded) {
    if (starting) await chrome.tabs.reload(tab.id);
    return state;
  }
  state.stop = "changing";
  if (tab.status !== "complete") return state;

  const [{ result }] = await chrome.scripting.executeScript({
    target: { tabId: tab.id }, world: "MAIN", func: control, args: [want, starting],
  });
  if (!result) return state;
  const { url, ...player } = result;
  Object.assign(state, player);

  if (state.hasSong) {
    const { last } = await chrome.storage.local.get("last");
    if (last !== url) await chrome.storage.local.set({ last: url });
  } else if (starting && Date.now() - lastRestore > 30000) {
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
async function control(want, starting) {
  // 페이지가 살아 있는 동안 기억한다. heard: 마지막으로 재생을 본 곡, us: 우리가 멈췄는지, first: 첫 곡부터 틀어 봤는지,
  // restarted: 끝난 플레이리스트를 첫 곡(first)과 마지막 곡(last) 중 어디부터 다시 틀었는지
  const memory = window.__nonStopSound ??= { heard: null, us: false, first: false };
  const video = document.querySelector("video");
  const player = document.getElementById("movie_player");
  const data = player?.getVideoData?.() ?? {};
  const list = player?.getPlaylistId?.() || new URL(location.href).searchParams.get("list");
  const hasSong = Boolean(video && data.video_id && (video.currentSrc || video.src));
  const over = () => video.ended || player?.getPlayerState?.() === 0;

  // 건너뛰거나 재생하지 못한 곡과 구분하려고, 끝난 곡이 실제로 끝까지 나왔는지 본다.
  const finished = () => {
    let sum = 0;
    for (let i = 0; i < video.played.length; i++) sum += video.played.end(i) - video.played.start(i);
    return video.duration > 0 && sum >= video.duration * 0.9;
  };

  if (hasSong && !video.paused) Object.assign(memory, { heard: data.video_id, us: false, first: false });
  if (hasSong && over() && !starting) memory.restarted = null;      // 다음에 또 끝날 때까지 남겨 앱이 놓치지 않게 한다
  let blocked = false;
  if (hasSong && want === "play" && starting && video.paused) {
    // 끝난 플레이리스트는 첫 곡부터 다시 튼다. 그래도 그대로면 마지막 곡이라도 튼다.
    const first = over() && !memory.first &&
      document.querySelector("ytmusic-player-queue ytmusic-player-queue-item ytmusic-play-button-renderer");
    if (over()) memory.restarted = first ? "first" : "last";
    if (first) {
      memory.first = true;
      first.click();
      await new Promise((resolve) => setTimeout(resolve, 500));
    } else {
      player.playVideo?.();
      const result = await Promise.race([
        video.play().then(() => "ok", (e) => e.name),
        new Promise((resolve) => setTimeout(resolve, 500, "waiting")),
      ]);
      blocked = result === "NotAllowedError";
    }
  } else if (hasSong && want === "pause" && !video.paused) {
    memory.us = true;
    player.pauseVideo?.();
    video.pause();
  }

  const url = new URL("https://music.youtube.com/watch");
  url.searchParams.set("v", data.video_id ?? "");
  if (list) url.searchParams.set("list", list);
  return { hasSong, paused: !video || video.paused, blocked, stop: why(), finished: hasSong && over() && finished(),
    restarted: memory.restarted ?? null, title: data.title ?? "", url: url.href };

  function why() {
    if (document.querySelector("ytmusic-you-there-renderer")?.checkVisibility()) return "asking";
    if (memory.us) return "us";
    if (hasSong && over()) return "ended";
    if (!memory.heard) return "unknown";
    const state = player?.getPlayerState?.() ?? 2;      // 2: 일시정지, 3: 버퍼링, -1과 5: 아직 시작 전
    return hasSong && data.video_id === memory.heard && state === 2 && !video.seeking ? "paused" : "changing";
  }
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
