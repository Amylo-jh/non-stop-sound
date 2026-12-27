# Translation guide

[한국어](GUIDE.ko.md)

Every text the app shows is in this folder, one file per language. You don't need to know how to code.

| File | Language | Checked by a native speaker |
|---|---|---|
| `ko.json` | Korean | Yes |
| `en.json` | English. Also used when another language lacks a text | Not yet |
| `ja.json` | Japanese | Not yet |
| `zh-Hant.json` | Traditional Chinese | Not yet |
| `es.json` | Spanish | Not yet |

## Fix a phrase

All you need is a GitHub account and a web browser.

1. Open one of the files above and click the pencil button at the top right.
2. Find the text. Searching the page (⌘F or Ctrl+F) for the words you saw in the app works well.
3. Change only the text in the quotes on the right. Leave the name on the left as it is.
4. Click **Commit changes…** and follow the steps to open a pull request. An automatic check reports back in about a minute.

```json
"connected": "Connected",
 ↑ keep this   ↑ change this
```

There are four rules.

- **Don't translate what's in braces.** The app puts a name or number where `{app}` or `{count}` is. You can move it within the sentence.
- **Keep the quotes and the comma at the end of the line.** Inside a text, write a double quote as `\"` and a line break as `\n`.
- **Keep it short.** Buttons and the list on the left have little room. The `_about` line in each group says where its texts appear.
- **Leave names alone**: Non-Stop Sound, YouTube Music, Google Chrome, Spotify, GitHub, macOS, Finder and the call apps. Write the names of macOS settings exactly as macOS shows them in your language.

If your language changes with the number, use several forms. They may be named `zero`, `one`, `two`, `few`, `many` and `other`, and `other` is required.

```json
"seconds": { "one": "{count} second", "other": "{count} seconds" }
```

## Add a language

1. Copy the contents of `en.json` into a new file in this folder named after the language code, such as `fr.json` for French or `pt-BR.json` for Brazilian Portuguese. On a Mac, `python3 tools/translations.py new fr` does this too.
2. In `_language` at the top, write the language's own name (`Français`). The language list shows it as you write it.
3. Translate the texts. Set `_reviewed` to `true` once a native speaker has checked all of them.

That's all. No code changes are needed. The explanations macOS shows when it asks for a permission and the description of the Chrome extension come from the same file. You don't have to translate the README.

## Check and preview

With a copy of the repository, run the check. It reports missing texts, changed braces and broken syntax with the file, name or line number.

```bash
python3 tools/translations.py
```

On a Mac, you can see every page in every language as a picture. This doesn't touch the installed app. The pictures are saved in `build/screens` as `lang-<language>-<page>.png`. [CONTRIBUTING.md](../CONTRIBUTING.md) (in Korean) lists what you need.

```bash
node tests/run.mjs languages
```

No Mac? Just send the pull request, and the screens will be checked for you.
