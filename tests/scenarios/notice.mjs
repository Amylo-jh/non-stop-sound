// 메뉴 막대 알림. 시험용 앱의 아이콘이 메뉴 막대에 잠깐 보인다.
export default async (t) => {
  const music = await t.playing();
  const watch = async (ms) => {
    t.signal("watch-bar");
    await t.sleep(ms);
    t.clear("watch-bar");
    return t.log().split("\n").filter((l) => l.includes("시험 막대"));
  };
  await music.press();
  await t.until(t.held, 4000);
  const lines = await watch(3800);
  const widths = new Set(lines.map((l) => /너비 (\d+)/.exec(l)[1]));
  t.ok(lines.length > 5 && widths.size === 1 && lines.every((l) => l.includes("움직임 true")), "알리는 동안 너비가 그대로다");
  await t.sleep(2500);
  t.ok((await watch(900)).at(-1).includes("움직임 false, 틀 true"), "끝나면 타이머를 멈추고 시스템이 색을 입히는 그림으로 돌아간다");

  t.signal("replay");
  await t.until(music.playing, 4000);
  await t.sleep(1500);
  await music.press();
  await t.until(t.held, 4000);
  await t.sleep(700);
  await music.press();
  await t.until(() => !t.held(), 3000);
  await t.sleep(500);
  t.ok((await watch(600)).at(-1).includes("움직임 false, 틀 true"), "알리는 중에 음악을 틀면 바로 끝난다");

  const before = t.count("멈춰 둠");
  t.signal("notice");
  await t.sleep(600);
  t.ok((await watch(600)).at(-1).includes("움직임 true") && await music.playing() && t.count("멈춰 둠") === before, "미리 보기는 음악을 바꾸지 않는다");
};
