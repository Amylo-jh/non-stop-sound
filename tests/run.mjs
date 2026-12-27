#!/usr/bin/env node
// 끝에서 끝까지 시험한다. 시험용 앱과 버릴 크롬 프로필만 쓰고, 설치된 앱과 개발자의 크롬은 건드리지 않는다.
//   node tests/run.mjs               전부
//   node tests/run.mjs owner queue   고른 것만
//   node tests/run.mjs --list        이름 보기
// 환경 변수: CHROME(크롬 실행 파일), JOBS(동시에 띄울 크롬 수, 기본값 4)
import { execFileSync, spawn } from "node:child_process";
import { mkdtempSync, readdirSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { findChrome } from "./lib/chrome.mjs";
import { buildTestApp } from "./lib/testapp.mjs";

const here = dirname(fileURLToPath(import.meta.url)), root = dirname(here);
const all = readdirSync(`${here}/scenarios`).filter((f) => f.endsWith(".mjs")).map((f) => f.slice(0, -4));
const names = process.argv.slice(2);
if (names.includes("--list")) { console.log(all.join("\n")); process.exit(0); }
const unknown = names.filter((n) => !all.includes(n));
if (unknown.length) { console.error(`없는 시나리오: ${unknown.join(", ")}\n있는 것: ${all.join(", ")}`); process.exit(2); }

const jobs = Math.max(1, Number(process.env.JOBS) || 4);
const temp = mkdtempSync(`${tmpdir()}/nss-`);
const running = new Set();
let interrupted = false;
process.on("exit", () => rmSync(temp, { recursive: true, force: true }));
for (const signal of ["SIGINT", "SIGTERM", "SIGHUP"]) process.on(signal, () => {
  if (interrupted) return;
  interrupted = true;
  console.log("\n그만두고 정리합니다…");
  for (const child of running) child.kill("SIGTERM");
  if (!running.size) process.exit(130);
});

try {
  findChrome();
  console.log("시험용 앱을 만드는 중…");
  buildTestApp(root, temp);
} catch (error) {
  console.error(`시험용 앱을 만들지 못했습니다.\n${error.message}`);
  process.exit(1);
}

// 번역 확인은 앱을 띄우지 않으므로 먼저 한다.
try { execFileSync(process.execPath, [`${here}/translations.mjs`], { stdio: "inherit" }); } catch { process.exit(1); }

const queue = names.length ? [...new Set(names)] : all;
const passed = [], failed = [];
let checks = 0;
const started = Date.now();
async function work() {
  for (let name; !interrupted && (name = queue.shift());) {
    let output = "";
    const child = spawn(process.execPath, [`${here}/lib/scenario.mjs`, name, root, temp], { stdio: ["ignore", "pipe", "pipe"] });
    running.add(child);
    for (const stream of [child.stdout, child.stderr]) stream.on("data", (data) => { output += data; });
    const code = await new Promise((resolve) => child.once("close", resolve));
    running.delete(child);
    checks += output.split("\n").filter((l) => l.startsWith("ok  ")).length;
    (code === 0 ? passed : failed).push(name);
    if (!interrupted) console.log(output.trimEnd());
  }
}
await Promise.all(Array.from({ length: jobs }, work));
if (interrupted) process.exit(130);
console.log(`\n시나리오 ${passed.length}개 통과, ${failed.length}개 실패 (확인 ${checks}개, ${Math.round((Date.now() - started) / 1000)}초)`);
if (failed.length) console.log(`실패: ${failed.join(", ")}`);
process.exit(failed.length ? 1 : 0);
