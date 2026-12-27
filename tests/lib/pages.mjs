// 가짜 YouTube Music(localhost)과 소리 내는 다른 페이지(127.0.0.1)를 내주는 서버.
import http from "node:http";

// 약 -64 dB. 거의 들리지 않지만 크롬이 "소리 남"으로 치는 크기보다는 크다.
function wav(seconds) {
  const rate = 8000, count = seconds * rate, data = Buffer.alloc(44 + count * 2);
  data.write("RIFF", 0); data.writeUInt32LE(36 + count * 2, 4); data.write("WAVEfmt ", 8); data.writeUInt32LE(16, 16);
  data.writeUInt16LE(1, 20); data.writeUInt16LE(1, 22); data.writeUInt32LE(rate, 24); data.writeUInt32LE(rate * 2, 28);
  data.writeUInt16LE(2, 32); data.writeUInt16LE(16, 34); data.write("data", 36); data.writeUInt32LE(count * 2, 40);
  for (let i = 0; i < count; i++) data.writeInt16LE(Math.trunc(Math.sin(i / 4) * 20), 44 + i * 2);
  return data;
}

// 확장이 읽는 것만 흉내 낸다: video, movie_player의 함수, 재생 목록의 첫 곡 버튼, "계속 듣는지" 창.
const music = `<!doctype html><title>music</title>
<video></video><div id="movie_player"></div><ytmusic-player-queue></ytmusic-player-queue>
<ytmusic-you-there-renderer style="display:none">?</ytmusic-you-there-renderer>
<script>
  const video = document.querySelector("video"), player = document.getElementById("movie_player");
  const songs = ["a", "b", "c"];
  let current = 0, state = -1;
  let gap = 300;             // 다음 곡으로 넘어가기까지의 시간
  let blocked = false;       // 크롬이 자동 재생을 막은 것처럼
  let broken = false;        // 틀자마자 끝나는 곡
  let short = false;         // 3초짜리 곡
  const realPlay = video.play.bind(video);
  video.play = () => blocked ? Promise.reject(new DOMException("blocked", "NotAllowedError")) : realPlay();
  const go = () => video.play().catch(() => {});
  function load(index, play) {
    current = index; state = -1;
    video.src = (short ? "/short.wav?" : "/long.wav?") + songs[index];
    if (play) go();
  }
  video.addEventListener("playing", () => { state = 1; if (broken) video.currentTime = video.duration; });
  video.addEventListener("pause", () => { if (!video.ended && state !== -1) state = 2; });
  video.addEventListener("ended", () => { state = 0; if (current + 1 < songs.length) setTimeout(() => load(current + 1, true), gap); });
  Object.assign(player, {
    getVideoData: () => ({ video_id: songs[current], title: "곡 " + songs[current] }), getPlayerState: () => state,
    getPlaylistId: () => "list", playVideo: go, pauseVideo: () => video.pause(),
  });
  songs.forEach((song, index) => {
    const item = document.createElement("ytmusic-player-queue-item"), button = document.createElement("ytmusic-play-button-renderer");
    button.onclick = () => load(index, true);
    item.append(button);
    document.querySelector("ytmusic-player-queue").append(item);
  });
  const press = () => { video.paused ? go() : video.pause(); };      // 사용자가 재생 버튼을 누름
  const nearEnd = () => { video.currentTime = video.duration - 0.6; };
  const ask = (on) => { document.querySelector("ytmusic-you-there-renderer").style.display = on ? "block" : "none"; };
  const look = () => ({ paused: video.paused, song: songs[current], time: video.currentTime });
  load(0, false);
</script>`;
const other = `<!doctype html><title>other</title><audio loop src="/long.wav"></audio>`;

export async function servePages() {
  const github = { status: 200, body: "", delay: 0, requests: [], files: {} };
  const sounds = { long: wav(60), short: wav(3) };
  const server = http.createServer((request, response) => {
    if (request.url.startsWith("/repos/")) {
      github.requests.push({ url: request.url, headers: request.headers });
      const { status, body, delay, location } = github;
      return setTimeout(() => { response.writeHead(status, { "content-type": "application/json", ...(location && { location }) }); response.end(body); }, delay);
    }
    if (request.url.includes("/releases/download/")) {
      const file = github.files[request.url.split("/").slice(-2).join("/")];
      if (!file) { response.writeHead(404); return response.end(); }
      response.writeHead(200, { "content-type": "application/octet-stream", "content-length": file.pretend ?? file.length });
      return file.pretend ? response.write(Buffer.alloc(4096)) : response.end(file);
    }
    const sound = sounds[/^\/(long|short)\.wav/.exec(request.url)?.[1]];
    if (!sound) {
      response.setHeader("content-type", "text/html; charset=utf-8");
      return response.end(request.headers.host.startsWith("localhost") ? music : other);
    }
    const range = /bytes=(\d+)-(\d*)/.exec(request.headers.range ?? "");
    const from = range ? Number(range[1]) : 0, to = range?.[2] ? Number(range[2]) : sound.length - 1;
    response.writeHead(range ? 206 : 200, { "content-type": "audio/wav", "accept-ranges": "bytes", "content-length": to - from + 1,
      ...(range && { "content-range": `bytes ${from}-${to}/${sound.length}` }) });
    response.end(sound.subarray(from, to + 1));
  });
  await new Promise((resolve) => server.listen(0, resolve));
  return { github, port: server.address().port, close: () => { server.closeAllConnections(); server.close(); } };
}
