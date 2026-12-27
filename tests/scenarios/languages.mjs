// 모든 언어로 모든 화면을 가장 작은 창에 그린다. 잘린 글이 없는지는 그림을 보고 확인한다.
import { readdirSync } from "node:fs";
export default async (t) => {
  await t.playing();
  t.signal("other", "0.004"); t.signal("light"); t.signal("hotkey-on");
  t.about({ introduction: "", github: "https://github.com/example", repository: "example/app" });
  const made = [];
  for (const code of readdirSync(`${t.root}/translations`).filter((f) => f.endsWith(".json")).map((f) => f.slice(0, -5))) {
    t.signal("language", code);
    for (const page of ["playback", "devices", "sounds", "calls", "status", "log", "general"]) {
      t.signal("details"); t.signal("page-" + page); t.signal(page === "log" ? "size-640x440" : "size-640x1700");
      await t.sleep(800);
      made.push(await t.shot(`lang-${code}-${page}`));
    }
  }
  t.ok(made.every(Boolean), `그림 ${made.length}장을 build/screens에 남긴다`);
};
