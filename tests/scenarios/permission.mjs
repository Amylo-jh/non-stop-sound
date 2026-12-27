// 소리 측정 권한 없이 켜졌을 때의 안내와, 앱을 다시 켜는 버튼.
export default async (t) => {
  const made = [];
  const shot = async (name, ...signals) => { signals.forEach((s) => t.signal(s)); await t.sleep(1000); made.push(await t.shot(name)); };
  const starts = () => t.secondLog().split("앱 시작").length - 1;
  const ui = () => t.secondLog().split("\n").filter((l) => l.includes("시험 화면")).at(-1) ?? "";

  t.signal("watch-ui");
  t.ok(await t.until(() => t.log().includes("창 false"), 3000), "로그인할 때 켜졌으면 창을 열지 않는다");
  await shot("status-denied-light", "light", "page-status", "size-760x560");
  await shot("status-denied-light-small", "size-640x440");
  await shot("status-denied-dark-small", "dark");
  await shot("status-denied-dark", "size-760x560");

  t.signal("by-hand");
  t.signal("page-status");
  await t.sleep(800);
  t.signal("click", "다시 켜기|0.5");
  t.ok(await t.until(() => starts() === 1, 12000) && t.log().includes("앱 다시 켜기"), "다시 켜기를 누르면 앱이 끝나고 새로 켜진다");
  t.ok(await t.until(() => ui().includes("창 true, 화면 status"), 4000), "직접 켰는데 권한이 없으면 연결 및 권한 화면을 연다");

  t.signal("close-window");
  await t.sleep(2500);
  t.ok(ui().includes("창 false"), "닫으면 다시 열지 않는다");

  t.signal("granted");
  t.signal("page-playback");
  await t.sleep(1200);
  t.clear("granted");
  t.signal("page-status");
  await t.sleep(1500);
  t.signal("granted");
  t.signal("restart");
  t.ok(await t.until(() => t.secondLog().includes("앱 시작") && ui().includes("창 false"), 12000), "권한이 있으면 창을 열지 않는다");
  t.ok(made.every(Boolean), `그림 ${made.length}장을 build/screens에 남긴다`);
};
