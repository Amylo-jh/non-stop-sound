// README의 그림을 언어별로 만든다: node docs/story/build.mjs [언어…]
// 글은 이 폴더의 언어.json에 있다. 새 언어는 ko.json을 복사해 옮기면 된다. 줄바꿈은 \n.
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";

const here = import.meta.dirname;
const chrome = process.env.CHROME ?? "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const WIDTH = 1200, HEIGHT = 1490;
const languages = readdirSync(here).filter((f) => f.endsWith(".json")).map((f) => f.slice(0, -5));
const wanted = process.argv.length > 2 ? process.argv.slice(2) : languages;
const keys = Object.keys(JSON.parse(readFileSync(join(here, "ko.json"), "utf8")));

const INK = "#40305E", MUSIC = "#7A5CF0", VIDEO = "#F0803C";

// 기본 앱 아이콘(icons/source/1-cat.svg)의 고양이. 표정만 바꾼다.
const faces = {
  happy: `<path d="M374 590q42 42 84 0M566 590q42 42 84 0"/>`,
  annoyed: `<path d="M376 566l74 30-74 30M648 566l-74 30 74 30"/>`,
  bored: `<path d="M372 584h88M564 584h88"/><path d="M400 588v22M592 588v22" stroke-width="34"/>`,
  watching: `<path d="M420 584v24M612 584v24" stroke-width="42"/>`,
};
const cat = (face, x, y, size) => `<g transform="translate(${x} ${y}) scale(${size / 660}) translate(-182 -190)">
<path d="M276 540L286 238Q292 188 334 216L500 390ZM748 540L738 238Q732 188 690 216L524 390Z" fill="#FBE4C4" stroke="#EFD0A2" stroke-width="10" stroke-linejoin="round"/>
<path d="M318 400L322 270L420 372ZM706 400L702 270L604 372Z" fill="#F7A3A8"/>
<ellipse cx="512" cy="588" rx="262" ry="222" fill="url(#fur)"/>
<path d="M248 580C240 410 372 352 512 352S784 410 776 580" fill="none" stroke="#2A2257" stroke-width="50" stroke-linecap="round"/>
<rect x="186" y="488" width="118" height="206" rx="56" fill="#372D70"/><rect x="720" y="488" width="118" height="206" rx="56" fill="#372D70"/>
<rect x="272" y="506" width="50" height="170" rx="25" fill="#F67FA5"/><rect x="702" y="506" width="50" height="170" rx="25" fill="#F67FA5"/>
<g fill="none" stroke="${INK}" stroke-width="24" stroke-linecap="round" stroke-linejoin="round">${faces[face]}</g>
<ellipse cx="380" cy="672" rx="38" ry="22" fill="#FF9DA5" opacity=".65"/><ellipse cx="644" cy="672" rx="38" ry="22" fill="#FF9DA5" opacity=".65"/>
<path d="M490 648h44q8 0 3 8l-18 20q-7 7-14 0l-18-20q-5-8 3-8z" fill="#E56D88"/>
<path d="${face === "annoyed" || face === "bored" ? "M476 722q36 -26 72 0" : "M512 680q-4 34-40 28M512 680q4 34 40 28"}" fill="none" stroke="${INK}" stroke-width="14" stroke-linecap="round"/></g>`;

const note = (x, y, s = 1, turn = 0) => `<g transform="translate(${x} ${y}) rotate(${turn}) scale(${s})" fill="${MUSIC}"><ellipse cx="0" cy="34" rx="11" ry="8.5" transform="rotate(-18 0 34)"/><ellipse cx="32" cy="28" rx="11" ry="8.5" transform="rotate(-18 32 28)"/><path d="M6 33V0L42 -8V27H37V5L11 11V33Z"/></g>`;
const waves = (x, y) => `<g fill="none" stroke="${VIDEO}" stroke-width="8" stroke-linecap="round"><path d="M${x} ${y - 16}q-14 16 0 32M${x - 20} ${y - 30}q-26 30 0 60M${x - 40} ${y - 44}q-38 44 0 88"/></g>`;

// 노트북 화면 속 고양이 영상. state: found 누르기 전, playing 나오는 중, ended 끝남
const laptop = (state, x, y) => `<g transform="translate(${x} ${y})">
<rect width="260" height="176" rx="14" fill="${INK}"/><path d="M-22 176H282L268 194H-8Z" fill="#8F83AE"/>
<g clip-path="url(#screen)"><rect x="10" y="10" width="240" height="156" fill="#CFEBDD"/><rect x="10" y="122" width="240" height="44" fill="#A9D8BE"/>
<path d="M168 118q44 0 34 -44" fill="none" stroke="#E9944E" stroke-width="13" stroke-linecap="round"/>
<ellipse cx="140" cy="118" rx="42" ry="27" fill="#F4A460"/><path d="M76 78L80 42L102 60ZM130 78L126 42L104 60Z" fill="#F4A460"/><circle cx="103" cy="80" r="30" fill="#F4A460"/>
<path d="M92 77v5M114 77v5" stroke="${INK}" stroke-width="6" stroke-linecap="round"/><path d="M97 92q6 6 6 0q0 6 6 0" fill="none" stroke="${INK}" stroke-width="3" stroke-linecap="round"/>
<circle cx="58" cy="130" r="17" fill="#F0608F"/><path d="M44 126q14 -8 28 2M46 137q12 -10 26 -2" fill="none" stroke="#fff" stroke-width="2.5" opacity=".8"/>
${state === "ended" ? `<rect x="10" y="10" width="240" height="156" fill="#2A2257" opacity=".62"/><path d="M152 72a27 27 0 1 0 5 20" fill="none" stroke="#fff" stroke-width="8" stroke-linecap="round"/><path d="M160 52v26h-26z" fill="#fff"/>` : ""}
${state === "found" ? `<circle cx="130" cy="88" r="33" fill="#2A2257" opacity=".85"/><path d="M120 71v34l28 -17z" fill="#fff"/><path d="M146 104l42 17-18 7-7 18z" fill="#fff" stroke="${INK}" stroke-width="5" stroke-linejoin="round"/>`
  : `<rect x="22" y="150" width="216" height="6" rx="3" fill="#fff" opacity=".7"/><rect x="22" y="150" width="${state === "ended" ? 216 : 96}" height="6" rx="3" fill="${VIDEO}"/>`}</g></g>`;

// 음악이 나오는지 보이는 표시. hand가 있으면 사람이 직접 누른다.
const player = (playing, x, y, hand) => `<g transform="translate(${x} ${y})"><circle r="34" fill="${playing ? MUSIC : "#fff"}" stroke="${MUSIC}" stroke-width="6"/>
${playing ? `<path d="M-9 -15v30l25 -15z" fill="#fff"/>` : `<path d="M-8 -13v26M9 -13v26" stroke="${MUSIC}" stroke-width="9" stroke-linecap="round"/>`}
${hand ? `<path d="M12 12l52 21-23 9-9 23z" fill="${INK}" stroke="#fff" stroke-width="5" stroke-linejoin="round"/>` : ""}</g>`;

const scene = (width, body) => `<svg viewBox="0 0 ${width} 290" width="${width}" height="290">${body}</svg>`;
const scenes = {
  start: scene(510, cat("happy", 20, 55, 190) + note(20, 28, .9, -12) + note(100, 12, .7, 8) + note(188, 30, .9, 10) + laptop("found", 226, 62)),
  beforeVideo: scene(540, cat("annoyed", 14, 78, 180) + note(20, 34, 1, -14) + note(80, 14, .8, 6) + note(142, 32, 1, 12) + note(214, 90, .9, -8) + note(214, 196, .8, 10) + waves(244, 150) + laptop("playing", 254, 78) + player(false, 290, 44, true)),
  afterVideo: scene(540, cat("watching", 14, 78, 180) + waves(244, 150) + laptop("playing", 254, 78) + player(false, 104, 44)),
  beforeEnd: scene(540, cat("bored", 14, 78, 180) + `<g fill="#B9B0CC"><circle cx="206" cy="66" r="8"/><circle cx="232" cy="56" r="8"/><circle cx="258" cy="46" r="8"/></g>` + laptop("ended", 254, 78) + player(true, 104, 44, true)),
  afterEnd: scene(540, cat("happy", 14, 78, 180) + note(16, 30, .9, -14) + note(154, 26, .9, 8) + note(206, 66, .8, 14) + laptop("ended", 254, 78) + player(true, 104, 44)),
};

const page = (language, t) => `<!doctype html><html lang="${language}"><meta charset="utf-8"><style>
*{box-sizing:border-box;margin:0}html,body{width:${WIDTH}px;height:${HEIGHT}px;background:transparent}
body{font-family:-apple-system,system-ui,sans-serif;color:${INK};font-weight:600;font-size:33px;line-height:1.36;word-break:keep-all;text-align:center}
main{height:100%;background:#FFF9F1;border-radius:44px;padding:32px;display:grid;grid-template-columns:1fr 1fr;grid-template-rows:310px 72px 440px 440px 1fr;gap:20px 24px}
p{white-space:pre-line}svg{display:block;margin:0 auto}
.start{grid-column:1/3;display:flex;align-items:center;justify-content:center;gap:24px;background:#EEE9FF;border-radius:30px;text-align:left}.start svg{margin:0;flex:none}.start p{font-size:32px}
h2{font-size:38px;line-height:72px;border-radius:36px;color:#fff;font-weight:800}h2.b{background:#8C829F}h2.a{background:${MUSIC}}
.panel{border-radius:30px;padding-top:12px}.b.panel{background:#EFEBF1}.a.panel{background:#FFE9DC}.panel p{margin-top:12px}
.end{align-self:center;font-size:35px;font-weight:800}.end.b{color:#756A89}.end.a{color:#6344E0}
</style><svg width="0" height="0" style="position:absolute"><defs><linearGradient id="fur" x1="0" y1="0" x2="0" y2="1"><stop stop-color="#FFF4E2"/><stop offset="1" stop-color="#F6D3A6"/></linearGradient><clipPath id="screen"><rect x="10" y="10" width="240" height="156" rx="6"/></clipPath></defs></svg>
<main><div class="start">${scenes.start}<p>${t.start}</p></div><h2 class="b">${t.before}</h2><h2 class="a">${t.after}</h2>
${["Video", "End"].map((part) => ["before", "after"].map((side) => `<div class="panel ${side[0]}">${scenes[side + part]}<p>${t[side + part]}</p></div>`).join("")).join("")}
<p class="end b">${t.beforeResult}</p><p class="end a">${t.afterResult}</p></main></html>`;

const work = mkdtempSync(join(tmpdir(), "story-"));
try {
  for (const language of wanted) {
    const text = JSON.parse(readFileSync(join(here, `${language}.json`), "utf8"));
    const wrong = [...keys.filter((k) => !text[k]), ...Object.keys(text).filter((k) => !keys.includes(k))];
    if (wrong.length) throw new Error(`${language}.json: 빠졌거나 모르는 이름 ${wrong.join(", ")}`);
    for (const key of keys) text[key] = text[key].replaceAll("&", "&amp;").replaceAll("<", "&lt;");
    const html = join(work, `${language}.html`);
    writeFileSync(html, page(language, text));
    execFileSync(chrome, ["--headless", `--user-data-dir=${join(work, "profile")}`, "--no-first-run", "--hide-scrollbars", "--default-background-color=00000000",
      "--force-device-scale-factor=1.5", `--window-size=${WIDTH},${HEIGHT}`, `--screenshot=${join(here, `${language}.png`)}`, pathToFileURL(html).href], { stdio: "ignore", timeout: 60000 });
    console.log(`docs/story/${language}.png`);
  }
} finally { rmSync(work, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 }); }
