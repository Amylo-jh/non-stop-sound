// tools/translations.py가 틀린 번역을 알아채는지, 저장소를 임시 폴더에 복사해 일부러 망가뜨려 본다.
import { spawnSync } from "node:child_process";
import { cpSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname } from "node:path";
import { fileURLToPath } from "node:url";

const root = dirname(dirname(fileURLToPath(import.meta.url))), temp = mkdtempSync(`${tmpdir()}/nss-words-`);
let failed = 0;

/** 파일 하나를 고친 사본에서 확인을 돌린다. words가 모두 나오면 통과다. */
function broken(label, file, change, ...words) {
  const copy = `${temp}/copy`;
  rmSync(copy, { recursive: true, force: true });
  mkdirSync(copy);
  for (const name of readdirSync(root)) if (/^(translations|tools|app|docs|README.*)$/.test(name)) cpSync(`${root}/${name}`, `${copy}/${name}`, { recursive: true });
  const before = readFileSync(`${copy}/${file}`, "utf8"), after = change(before);
  if (before === after) throw new Error(`고치지 못함: ${label}`);
  writeFileSync(`${copy}/${file}`, after);
  const run = spawnSync("python3", ["tools/translations.py"], { cwd: copy, encoding: "utf8" });
  const passed = words.length ? run.status === 1 && words.every((w) => run.stdout.includes(w)) : run.status === 0;
  console.log(`${passed ? "ok  " : "FAIL"} 번역 확인: ${label}`);
  if (!passed) { failed++; console.log(run.stdout + run.stderr); }
}
const es = "translations/es.json";
try {
  broken("쉼표를 빠뜨리면 몇째 줄인지 알려 준다", es, (s) => s.replace('"_reviewed": false,', '"_reviewed": false'), "es.json:", "문법이 틀렸습니다");
  broken("빠진 글", es, (s) => s.replace(/ +"tone": .*\n/, ""), "es.json devices.tone", "번역이 없습니다");
  broken("이름까지 번역한 글", es, (s) => s.replace('"tone":', '"tono":'), "devices.tono", "devices.tone");
  broken("번역한 자리표시자", es, (s) => s.replace("{device} (en uso)", "{dispositivo} (en uso)"), "devices.menu_current", "{dispositivo}");
  broken("두 번 적은 글", es, (s) => s.replace('"tone":', '"tone": "x",\n    "tone":'), '"tone"가 같은 묶음에 두 번');
  broken("other가 없는 복수형", es, (s) => s.replace('"other": "{count} segundos"', '"many": "{count} segundos"'), "common.seconds", "other");
  broken("코드에 바로 적은 한국어", "app/Pages.swift", (s) => s.replace('L("playback.auto")', '"자동 전환"'), "Pages.swift:", "바로 적혀");
  broken("코드에 바로 적은 영어", "app/Pages.swift", (s) => s.replace('Toggle(L("playback.auto")', 'Toggle("Auto pause"'), "Pages.swift:", "Auto pause");
  broken("없는 이름", "app/Pages.swift", (s) => s.replace('L("playback.auto")', 'L("playback.atuo")'), "playback.atuo", "en.json에 없습니다");
  broken("언어를 바꿔도 남는 글", "app/Hold.swift", (s) => s.replace('static var label: String { L("playback.queue_end") }', 'static let label = L("playback.queue_end")'), "Hold.swift:", "static let");
  broken("한 언어의 README만 고침", "docs/README.es.md", (s) => s + "\n## Otra cosa\n", "README.es.md", "모든 언어를 같이");
  broken("새 언어는 파일만 더하면 된다", "translations/en.json", (s) => { writeFileSync(`${temp}/copy/translations/fr.json`, s.replace("English", "Français")); return s + "\n"; });
} finally { rmSync(temp, { recursive: true, force: true }); }
process.exit(failed ? 1 : 0);
