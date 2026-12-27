#!/usr/bin/env python3
"""번역 파일을 확인하고 앱과 크롬 확장에 넣는다. Checks the translation files and puts them into the app and the extension.

    python3 tools/translations.py                확인 / check everything
    python3 tools/translations.py new fr         영어를 복사해 새 언어 시작 / start a new language from English
    python3 tools/translations.py build 폴더     build.sh가 쓴다 / used by build.sh
"""
import json, os, plistlib, re, shutil, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FOLDER = ROOT / "translations"
SOURCE = "en"                       # 다른 언어와 비교하는 기준. 없는 글을 대신하는 것도 영어다
PLURALS = {"zero", "one", "two", "few", "many", "other"}
# 번역하지 않는 이름
NAMES = {"Non-Stop Sound", "YouTube Music", "Google Chrome", "Spotify", "GitHub", "github.com/", "MB", "macOS"}
CHROME = {"zh-Hant": "zh_TW", "zh-Hans": "zh_CN", "pt": "pt_PT", "en": "en"}
CHROME_CODES = set("""ar am bg bn ca cs da de el en en_AU en_GB en_US es es_419 et fa fi fil fr gu he hi hr hu id it ja kn ko lt lv ml mr
ms nl no pl pt_BR pt_PT ro ru sk sl sr sv sw ta te th tr uk vi zh_CN zh_TW""".split())

problems = []


def problem(where, korean, english):
    problems.append(f"✗ {where}\n    {korean}\n    {english}")


class Repeated(Exception):
    pass


def pairs(items):
    found = {}
    for key, value in items:
        if key in found:
            raise Repeated(key)
        found[key] = value
    return found


def line_of(text, key):
    return next((n for n, line in enumerate(text.splitlines(), 1) if f'"{key}"' in line), 1)


def read(path):
    """파일을 읽어 {"묶음.이름": 글}로 편다. 문법이 틀리면 몇째 줄인지 알리고 None."""
    text = path.read_text(encoding="utf-8")
    try:
        data = json.loads(text, object_pairs_hook=pairs)
    except json.JSONDecodeError as e:
        line = text.splitlines()[e.lineno - 1].strip() if text.splitlines() else ""
        problem(f"{path.name}:{e.lineno}", f"문법이 틀렸습니다. 이 줄이나 바로 윗줄의 쉼표와 따옴표를 확인해 주세요: {line[:80]}",
                "Broken syntax. Check the commas and quotes on this line and the one above it.")
        return None
    except Repeated as e:
        problem(path.name, f'"{e}"가 같은 묶음에 두 번 있습니다.', f'"{e}" appears twice in the same group.')
        return None
    texts = {}
    for group, content in data.items():
        if group.startswith("_"):
            continue
        if not isinstance(content, dict):
            problem(f"{path.name}:{line_of(text, group)}", f'"{group}"는 중괄호로 묶은 글들이어야 합니다.', f'"{group}" should be a group of texts in braces.')
            continue
        for key, value in content.items():
            if key.startswith("_"):
                continue
            name = f"{group}.{key}"
            forms = value if isinstance(value, dict) else {"other": value}
            if not all(isinstance(v, str) and v.strip() for v in forms.values()) or not forms:
                problem(f"{path.name} {name}", "글이 비어 있습니다.", "The text is empty.")
                continue
            if isinstance(value, dict) and (not set(value) <= PLURALS or "other" not in value):
                problem(f"{path.name} {name}", f'수에 따른 글의 이름은 {", ".join(sorted(PLURALS))}만 쓸 수 있고 other는 꼭 있어야 합니다.',
                        f'Plural forms may only be named {", ".join(sorted(PLURALS))}, and "other" is required.')
                continue
            texts[name] = value
    if not data.get("_language"):
        problem(path.name, '맨 위의 "_language"에 그 언어의 이름을 그 언어로 적어 주세요.', 'Write the language’s own name in "_language" at the top.')
    return {"name": data.get("_language", ""), "reviewed": data.get("_reviewed", False), "texts": texts}


def holes(value):
    """글에 든 {이름}들. 수에 따라 글이 여럿이면 갈래마다."""
    forms = value.values() if isinstance(value, dict) else [value]
    return [set(re.findall(r"\{([^{}]*)\}", text)) for text in forms]


def compare(code, texts, source):
    file = f"{code}.json"
    for name in sorted(set(source) - set(texts)):
        problem(f"{file} {name}", f"번역이 없습니다. 영어: {show(source[name])}", "This text is missing. Copy it from en.json and translate it.")
    for name in sorted(set(texts) - set(source)):
        problem(f"{file} {name}", "en.json에 없는 이름입니다. 이름을 바꿨거나 잘못 적었는지 확인해 주세요.", "This name isn’t in en.json. Names must not be changed or translated.")
    for name in sorted(set(texts) & set(source)):
        want = set().union(*holes(source[name]))
        for have in holes(texts[name]):
            # one 갈래에서는 수를 글자로 쓸 수 있다.
            missing = want - have - ({"count"} if isinstance(texts[name], dict) else set())
            if missing or have - want:
                problem(f"{file} {name}", f"중괄호 안의 이름이 영어와 다릅니다. 있어야 할 것: {braces(want)}, 지금: {braces(have)}",
                        "The names in braces must be the same as in English. Move them freely, but don’t translate them.")
        if isinstance(texts[name], dict) and "count" not in want:
            problem(f"{file} {name}", "{count}가 없는 글은 수에 따라 나눌 수 없습니다.", "Only texts with {count} can have plural forms.")


def show(value):
    return value["other"] if isinstance(value, dict) else value


def braces(names):
    return " ".join(sorted("{" + n + "}" for n in names)) or "-"


def strings(source):
    """스위프트 소스의 글자 리터럴: (시작, 끝, 줄). 주석과 selfTest 안은 뺀다."""
    skipped, found, i = [], [], 0
    for m in re.finditer(r"static func selfTest\(\)", source):
        depth, j = 0, source.index("{", m.end())
        for j in range(j, len(source)):
            depth += {"{": 1, "}": -1}.get(source[j], 0)
            if depth == 0:
                break
        skipped.append((m.start(), j))

    def end(i):
        """i에서 시작하는 리터럴의 끝. 끼워 넣은 식 안의 따옴표도 센다."""
        mark = '"""' if source.startswith('"""', i) else '"'
        i += len(mark)
        while not source.startswith(mark, i):
            if source.startswith("\\(", i):
                depth, i = 1, i + 2
                while depth:
                    if source[i] == '"':
                        i = end(i)
                        continue
                    depth += {"(": 1, ")": -1}.get(source[i], 0)
                    i += 1
            else:
                i += 2 if source[i] == "\\" else 1
        return i + len(mark)

    while i < len(source):
        if source.startswith("//", i):
            i = source.find("\n", i) if source.find("\n", i) >= 0 else len(source)
        elif source[i] == '"':
            start, i = i, end(i)
            if not any(a <= start <= b for a, b in skipped):
                found.append((start, i, source.count("\n", 0, start) + 1))
        else:
            i += 1
    return found


# 화면에 보이는 것을 만드는 곳. 여기에 바로 적은 글은 번역할 수 없다.
VISIBLE = re.compile(r"(?:\b(?:Text|Button|Label|Toggle|Picker|Section|LabeledContent|Menu|Stepper|ColorPicker|ActionItem)\(|\.(?:label|submenu|help|accessibilityLabel|accessibilityValue)\("
                     r"|\b(?:title|withTitle|labelWithString|value|text):\s*|\b(?:messageText|informativeText|toolTip|title|prompt)\s*=\s*)$")
DEVELOPER = re.compile(r"print\(|fatalError\(|assertionFailure\(|NSLog\(|CommandLine")


def check_code(source):
    used = {n for n in source if n.startswith("system.")}
    for path in sorted((ROOT / "app").glob("*.swift")):
        code = path.read_text(encoding="utf-8")
        lines = code.splitlines()
        for start, stop, line in strings(code):
            text = code[start:stop]
            plain = re.sub(r"\\\((?:[^()]|\([^()]*\))*\)", "", text).strip('"')
            if DEVELOPER.search(lines[line - 1]):
                continue
            korean = re.search("[가-힣]", re.sub(r'L\("[^"]*"', "", text))
            seen = VISIBLE.search(code[max(0, start - 60):start]) and re.search("[A-Za-z]{2}", plain) and plain.strip() not in NAMES
            if korean or seen:
                problem(f"{path.name}:{line}", f"화면에 보일 글이 코드에 바로 적혀 있습니다: {text[:60]}",
                        'Visible text is written in the code. Add it to translations/ and use L("group.name").')
        for m in re.finditer(r'(?<![A-Za-z])L\("([^"\\]+)"(, \[((?:[^\[\]]|\[[^\[\]]*\])*)\])?', code):
            name, line = m.group(1), code.count("\n", 0, m.start()) + 1
            used.add(name)
            if name not in source:
                problem(f"{path.name}:{line}", f'"{name}"이 en.json에 없습니다.', f'"{name}" isn’t in en.json.')
                continue
            given, want = set(re.findall(r'(?:^|, )"(\w+)": ', m.group(3) or "")), set().union(*holes(source[name]))
            if given != want:
                problem(f"{path.name}:{line}", f"{name}에 넣는 값이 다릅니다. 글: {braces(want)}, 코드: {braces(given)}", "The values passed in the code don’t match the text.")
        for m in re.finditer(r'static let \w+[^\n{]*=[^\n{]*(?<![A-Za-z])L\(', code):
            problem(f"{path.name}:{code.count(chr(10), 0, m.start()) + 1}", "static let에 담은 글은 언어를 바꿔도 그대로 남습니다. static var로 계산해 주세요.",
                    "Text kept in a static let doesn’t follow a language change. Compute it in a static var.")
    for name in sorted(set(source) - used):
        problem(f"en.json {name}", "코드에서 쓰지 않는 글입니다. 모든 언어 파일에서 지워 주세요.", "Nothing uses this text. Remove it from every language file.")


def check_readmes():
    """언어마다 README가 있으면 제목, 그림, 코드 블록의 수가 같은지 본다. 한 언어만 고친 것을 알아채려는 것이다."""
    files = [ROOT / "README.md", *sorted((ROOT / "docs").glob("README.*.md"))]
    def shape(path):
        text = path.read_text(encoding="utf-8")
        blocks = len(re.findall(r"^```", text, re.M))
        text = re.sub(r"^```.*?^```", "", text, flags=re.M | re.S)
        return tuple(len(re.findall(p, text, re.M)) for p in (r"^#{1,6} ", r"!\[|<img ")) + (blocks,)
    shapes = {f.name: shape(f) for f in files}
    if len(set(shapes.values())) > 1:
        listing = ", ".join(f"{n} {s}" for n, s in shapes.items())
        problem("README", f"언어마다 제목, 그림, 코드 블록의 수가 다릅니다. 모든 언어를 같이 고쳐 주세요: {listing}",
                "The READMEs differ in headings, pictures or code blocks. Change every language together.")


def load():
    return {path.stem: read(path) for path in sorted(FOLDER.glob("*.json"))}


def check():
    languages = load()
    source = languages.get(SOURCE)
    if source:
        for code, language in languages.items():
            if language and code != SOURCE:
                compare(code, language["texts"], source["texts"])
        compare(SOURCE, source["texts"], source["texts"])
        check_code(source["texts"])
    check_readmes()
    if problems:
        print("\n".join(problems))
        print(f"\n고칠 것 {len(problems)}개. 방법은 translations/GUIDE.ko.md에 있습니다. / {len(problems)} to fix. See translations/GUIDE.md.")
        return 1
    print(f"번역 확인 통과: {len(source['texts'])}개, {', '.join(languages)}")
    waiting = [f"{c} ({l['name']})" for c, l in languages.items() if not l["reviewed"]]
    if waiting:
        print("원어민 확인을 기다리는 언어 / waiting for a native speaker: " + ", ".join(waiting))
    return 0


def write_extension(folder, languages):
    """크롬 확장의 _locales. 크롬이 모르는 언어는 영어로 보인다."""
    locales = Path(folder) / "_locales"
    shutil.rmtree(locales, ignore_errors=True)
    for code, language in languages.items():
        name = CHROME.get(code, code.replace("-", "_"))
        if name not in CHROME_CODES:
            continue
        (locales / name).mkdir(parents=True)
        text = {"description": {"message": show(language["texts"].get("system.extension", languages[SOURCE]["texts"]["system.extension"]))}}
        (locales / name / "messages.json").write_text(json.dumps(text, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def build(contents):
    """앱의 Contents 폴더에 글, 권한을 물을 때의 설명, 언어 목록을 넣는다."""
    languages = load()
    if problems:
        print("\n".join(problems), file=sys.stderr)
        return 1
    contents = Path(contents)
    texts = contents / "Resources/translations"
    texts.mkdir(parents=True, exist_ok=True)
    english = languages[SOURCE]["texts"]
    for code, language in languages.items():
        shutil.copy(FOLDER / f"{code}.json", texts)
        folder = contents / "Resources" / f"{code}.lproj"
        folder.mkdir(exist_ok=True)
        own = language["texts"]
        with open(folder / "InfoPlist.strings", "wb") as f:
            plistlib.dump({"NSAudioCaptureUsageDescription": own.get("system.audio_permission", english["system.audio_permission"]),
                           "NSAppleEventsUsageDescription": own.get("system.automation_permission", english["system.automation_permission"])}, f)
    info = contents / "Info.plist"
    plist = plistlib.loads(info.read_bytes())
    plist["CFBundleLocalizations"] = list(languages)
    plist["NSAudioCaptureUsageDescription"] = english["system.audio_permission"]
    plist["NSAppleEventsUsageDescription"] = english["system.automation_permission"]
    info.write_bytes(plistlib.dumps(plist))
    write_extension(ROOT / "extension", languages)
    return 0


def new(code):
    path = FOLDER / f"{code}.json"
    if path.exists():
        print(f"이미 있습니다 / already exists: {path.name}")
        return 1
    text = (FOLDER / f"{SOURCE}.json").read_text(encoding="utf-8")
    path.write_text(re.sub(r'"_reviewed": \w+', '"_reviewed": false', text), encoding="utf-8")
    print(f"만들었습니다. translations/{path.name}의 _language와 글을 번역해 주세요. / Created. Translate _language and the texts in it.")
    return 0


if __name__ == "__main__":
    os.chdir(ROOT)
    arguments = sys.argv[1:]
    if not arguments:
        sys.exit(check())
    if len(arguments) == 2 and arguments[0] in ("new", "build"):
        sys.exit({"new": new, "build": build}[arguments[0]](arguments[1]))
    if arguments == ["extension"]:
        write_extension(ROOT / "extension", load())
        sys.exit(0)
    sys.exit(__doc__)
