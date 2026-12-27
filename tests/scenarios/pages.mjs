// 화면을 build/screens에 그림으로 남긴다. 눈으로 보기 위한 것이라 그림이 만들어졌는지만 확인한다.
// 창을 파일로 그리는 방식 때문에 왼쪽 목록의 고른 칸이 검게 나올 수 있다. 실제 창은 그렇지 않다.
export default async (t) => {
  await t.playing();
  const made = [];
  const shot = async (name, ...signals) => {
    signals.forEach((s) => t.signal(s));
    await t.sleep(900);
    made.push(await t.shot(name));
  };
  t.signal("other", "0.004");
  t.signal("granted");
  t.signal("main-30");
  await shot("sounds-light", "light", "page-sounds", "size-760x560");
  await shot("sounds-dark-small", "dark", "size-640x440");
  await shot("sounds-open-dark", "details", "own-40", "size-760x1250");
  t.signal("other", "0.03");
  await shot("sounds-open-light", "light");
  await shot("sounds-open-light-small", "size-640x440");
  t.clear("granted");
  await t.sleep(1200);
  await shot("sounds-denied-light", "size-760x560");
  await shot("general-light", "light", "page-general", "size-760x560");
  await shot("general-light-small", "size-640x440");
  await shot("general-dark-small", "dark");
  await shot("general-dark", "size-760x1250");
  await shot("devices-light", "light", "page-devices", "size-760x560");
  await shot("playback-light", "page-playback", "size-760x1250");
  await shot("playback-dark", "dark");
  await shot("status-dark", "page-status");
  made.push(await t.shot("notice", "frames"));
  t.ok(made.every(Boolean), `그림 ${made.length}장을 build/screens에 남긴다`);
};
