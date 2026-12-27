// 자동 전환 단축키. 진짜 키보드를 누를 수는 없어, macOS가 앱에 보내는 것과 같은 이벤트를 보낸다.
export default async (t) => {
  const state = () => t.read("state.txt"), power = () => t.settings().enabled;
  t.signal("watch-state");
  t.ok(await t.until(() => state().includes("단축키 false ⌃⌥⌘N"), 3000), "쓰던 사람에게는 꺼진 채로 둔다");
  t.signal("hotkey-on");
  t.ok(await t.until(() => state().includes("단축키 true ⌃⌥⌘N 없음"), 3000), "켜면 권한 없이 macOS에 등록된다");
  t.signal("hotkey-press");
  t.ok(await t.until(() => t.log().includes("단축키로 자동 전환을 끔") && state().includes("자동 전환 꺼짐"), 3000) && power() === false, "누르면 꺼지고 메뉴 막대에 알린다");
  t.signal("hotkey-press");
  t.ok(await t.until(() => t.log().includes("단축키로 자동 전환을 켬"), 3000) && power() === true, "다시 누르면 켜진다");
  t.signal("front-yes"); t.signal("light"); t.signal("size-640x1250"); t.signal("page-general");
  await t.sleep(900);
  t.signal("hotkey-record", "8|m");
  t.ok(await t.until(() => state().includes("둘 이상의 보조 키"), 3000), "⌘C 같은 것은 받지 않는다");
  await t.shot("shortcut-refused-light");
  t.signal("hotkey-record", "49|m");
  await t.sleep(800);
  t.signal("hotkey-record", "system");
  t.ok(await t.until(() => state().includes("이미 쓰는 단축키"), 3000), "macOS가 쓰는 단축키는 받지 않는다");
  t.signal("hotkey-record", "35|co");
  t.ok(await t.until(() => state().includes("단축키 true ⌃⌥P 없음"), 3000), "다른 것으로 바꾼다");
  t.signal("close-window");
  await t.until(() => state().includes("확인 중 false"), 3000);
  const before = t.count("단축키로 자동 전환을 끔");
  t.signal("hotkey-press");
  t.ok(await t.until(() => t.count("단축키로 자동 전환을 끔") === before + 1, 3000), "바꾼 뒤에도 동작한다");
};
