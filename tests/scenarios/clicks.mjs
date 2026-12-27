// 줄의 글자뿐 아니라 빈 곳을 눌러도 동작하는지. 시험용 앱의 창이 잠깐 앞에 뜬다.
export default async (t) => {
  await t.playing();
  t.signal("page-sounds");
  t.signal("watch-ui");
  await t.sleep(1500);
  const now = () => t.log().split("\n").filter((l) => l.includes("시험 화면")).at(-1) ?? "";
  const open = (yes) => t.until(() => now().includes(`펼침 ${yes}`), 2500);
  const row = "앱별 세부 설정";

  t.signal("click", `${row}|0.97`);
  t.ok(await open(true), "세부 설정 줄의 오른쪽 끝을 눌러도 펼쳐진다");
  t.signal("click", `${row}|0.5`);
  t.ok(await open(false), "가운데 빈 곳을 누르면 접힌다");
  t.signal("click", `${row}|0.12`);
  t.ok(await open(true), "글자를 눌러도 펼쳐진다");
  t.signal("click", `${row}|0.02`);
  t.ok(await open(false), "꺾쇠를 눌러도 접힌다");

  // 초점이 그 줄에 올 때까지 Tab으로 옮긴다. 다른 곳에서 리턴을 누르면 경고음이 날 수 있다.
  const press = async (key) => { t.signal("key", key); await t.sleep(700); };
  const focused = () => now().endsWith(`초점 AXButton:${row}`);
  for (let i = 0; i < 12 && !focused(); i++) await press("tab");
  t.ok(focused(), "Tab으로 그 줄까지 옮겨 간다");
  if (focused()) {
    await press("return");
    t.ok(await open(true), "리턴으로 펼친다");
    await press("space");
    t.ok(await open(false), "스페이스로 접는다");
  }

  t.ok(!now().includes("정보 창 true"), "정보 창은 아직 열리지 않았다");
  t.signal("click", "Non-Stop Sound 정보|0.95");
  t.ok(await t.until(() => now().includes("정보 창 true"), 2500), "왼쪽 아래 줄의 빈 곳을 눌러 정보 창을 연다");
  t.signal("close-about");

  t.signal("choose-devices");
  t.signal("page-devices");
  await t.sleep(1200);
  const count = () => Number(/고른 기기 (\d+)/.exec(now())?.[1]);
  const before = count();
  t.signal("click", "|0.95");
  t.ok(await t.until(() => count() !== before, 2500), "기기 이름 오른쪽의 빈 곳을 눌러도 골라진다");

  t.signal("page-general");
  await t.sleep(1200);
  t.signal("click", "노을 LP|0.05");
  t.ok(await t.until(() => now().includes("아이콘 2-sunset-lp.png"), 2500), "아이콘 칸의 가장자리를 눌러도 골라진다");
};
