// 단축키 눌러 보기. 단축키 칸이 보이는 동안에는 표시만 하고, 떠나면 바로 원래대로 동작해야 한다.
export default async (t) => {
  const state = () => t.read("state.txt"), sees = (text) => t.until(() => state().includes(text), 4000);
  const toggles = () => t.count("단축키로 자동 전환을");
  /** 누르면 표시만 되는지. */
  const shows = async (label) => {
    const before = toggles();
    t.signal("hotkey-press");
    const lit = await sees("표시 true"), back = await sees("표시 false");
    t.ok(lit && back && toggles() === before, label);
  };
  /** 누르면 자동 전환이 바뀌는지. */
  const works = async (label) => {
    const before = toggles();
    t.signal("hotkey-press");
    t.ok(await t.until(() => toggles() === before + 1, 3000) && state().includes("표시 false"), label);
  };
  t.signal("watch-state"); t.signal("front-yes"); t.signal("light"); t.signal("size-640x1250"); t.signal("page-general");
  await t.sleep(1200);
  await t.shot("hotkey-off-light");
  t.signal("hotkey-on");
  t.ok(await sees("등록 ⌃⌥⌘N, 확인 중 true"), "일반 화면에서 켜면 눌러 볼 수 있다");
  await t.shot("hotkey-try-light");
  t.signal("hotkey-press");
  await sees("표시 true");
  await t.shot("hotkey-lit-light");
  await sees("표시 false");
  await shows("표시만 하고 자동 전환은 바꾸지 않는다");
  await shows("바로 다시 눌러 볼 수 있다");

  t.signal("page-devices");
  await sees("확인 중 false");
  await works("다른 화면으로 가면 원래대로 동작한다");
  t.signal("page-general");
  await sees("확인 중 true");
  await shows("돌아오면 다시 표시만 한다");
  t.ok(await t.until(() => state().includes("도움말 false"), 1000), "눌린 뒤에는 도움말이 없다");
  t.signal("front-no");
  await sees("확인 중 false");
  await works("다른 앱이 앞에 있으면 원래대로 동작한다");
  t.signal("front-yes");
  t.ok(await sees("확인 중 true") && await t.until(() => state().includes("도움말 true"), 13000), "한참 눌리지 않으면 도움말을 보인다");
  await t.shot("hotkey-hint-light");
  await shows("도움말이 나온 뒤에도 눌러 볼 수 있다");

  t.signal("size-640x440");
  await t.sleep(900);
  t.signal("scroll-bottom");
  await sees("확인 중 false");
  await works("스크롤해서 보이지 않으면 원래대로 동작한다");
  t.signal("size-640x1250");
  await sees("확인 중 true");

  t.signal("hotkey-record", "8|m");
  t.ok(await sees("기다림 true"), "새 단축키를 기다린다");
  t.signal("front-no");
  t.ok(await sees("등록 ⌃⌥⌘N") && await sees("기다림 false"), "기다리다가 다른 앱으로 가면 쓰던 단축키를 되살린다");
  await works("그 단축키가 동작한다");
  t.signal("front-yes");
  t.signal("minimize");
  await sees("확인 중 false");
  await works("창을 최소화하면 원래대로 동작한다");
  t.signal("page-general");
  await sees("확인 중 true");
  t.signal("close-window");
  await sees("확인 중 false");
  await works("창을 닫으면 원래대로 동작한다");

  // 첫 설정에서 고르는 중인 단축키
  t.signal("front-yes");
  t.signal("guide");
  await sees("안내 true 0");
  t.signal("step", "6");
  await sees("확인 중 true");
  t.signal("hotkey-record", "35|co");
  t.ok(await sees("등록 ⌃⌥P, 확인 중 true"), "첫 설정에서 고른 것을 바로 등록해 본다");
  await shows("첫 설정에서도 표시만 한다");
  await t.shot("hotkey-guide-light");
  t.signal("step", "7");
  t.ok(await sees("등록 ⌃⌥⌘N, 확인 중 false"), "다른 단계에서는 쓰던 단축키로 돌아간다");
  await works("그동안에도 쓰던 단축키는 동작한다");
  t.signal("close-window");
  t.ok(await sees("안내 false") && await sees("단축키 true ⌃⌥⌘N") && state().includes("등록 ⌃⌥⌘N"), "끝내지 않고 닫으면 쓰던 단축키로 되돌린다");
  await works("닫은 뒤에도 동작한다");
};
