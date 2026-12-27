// 로그 화면의 최근 기록이 실시간으로 보이는지, 위로 올려 보는 동안 달아나지 않는지.
export default async (t) => {
  const made = [];
  const shot = async (name, ...signals) => { signals.forEach((s) => t.signal(s)); await t.sleep(1000); made.push(await t.shot(name)); };
  const now = () => t.read("preview.txt");
  const sees = (...texts) => t.until(() => texts.every((text) => now().includes(text)), 3000);
  const height = () => Number(/높이 (\d+)/.exec(now())?.[1]);

  t.signal("watch-preview");
  t.signal("light");
  t.signal("page-log");
  t.ok(await sees("있음 true", "최신 true", "따라감 true"), "로그 화면에 최근 기록이 보인다");
  t.signal("lines-1");
  t.ok(await t.until(() => t.log().includes("시험 줄 하나"), 3000) && await sees("최신 true", "따라감 true"), "새 줄이 바로 나타난다");
  t.signal("lines-400");
  t.ok(await sees("줄 300,", "최신 true", "따라감 true", "바닥 true"), "최근 300줄만 둔다");

  t.signal("size-760x560");
  await shot("log-light", "log-file");
  t.ok(await t.until(() => t.read("logs/NonStopSound.log").includes("시험 줄 400"), 3000), "파일로 저장을 켜면 시험용 폴더에만 쓴다");
  const normal = height();
  t.ok(await sees("바닥 true"), "창 크기를 바꿔도 맨 아래에 머문다");
  await shot("log-light-small", "size-640x440");
  t.ok(height() >= 130 && now().includes("바닥 true"), "창이 가장 작아도 최근 기록이 보이고 맨 아래에 머문다");
  await shot("log-dark-small", "dark");
  await shot("log-dark", "size-760x560");
  await shot("log-dark-tall", "size-760x1250");
  t.ok(height() > normal + 500, "창을 키우면 함께 늘어난다");
  t.signal("size-760x560");
  await t.sleep(1200);          // 크기가 바뀌면 맨 아래로 다시 맞추므로, 끝난 뒤에 올린다

  t.signal("scroll-top");
  t.ok(await sees("따라감 false", "바닥 false"), "위로 올리면 따라가지 않는다");
  t.signal("lines-1");
  await t.sleep(1000);
  t.ok(await sees("최신 true", "따라감 false", "바닥 false"), "새 줄이 와도 보던 곳에 머문다");
  await shot("log-scrolled-light", "light");
  t.signal("click", "맨 아래로|0.5");
  t.ok(await sees("따라감 true", "바닥 true"), "맨 아래로를 누르면 다시 따라간다");

  t.signal("close-window");
  await t.sleep(800);
  t.signal("lines-1");
  t.ok(await sees("최신 false"), "창을 닫으면 화면을 고치지 않는다");
  t.signal("page-log");
  t.ok(await sees("최신 true", "따라감 true"), "창을 다시 열면 그동안의 기록이 보인다");
  t.signal("page-general");
  t.ok(await sees("있음 false"), "다른 화면에서는 최근 기록을 만들지 않는다");
  made.push(await t.shot("log-empty", "empty"));
  t.ok(made.every(Boolean), `그림 ${made.length}장을 build/screens에 남긴다`);
};
