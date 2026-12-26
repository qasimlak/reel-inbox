# How it is built

```
Instagram > Share > phone-app  --internet-->  Gemini            (the phone alone)

Instagram > Share > phone-app  --Wi-Fi-->  pc-app/server  >  inbox (SQLite)
Instagram > Share > iPhone shortcut  ----->  /share          |
Instagram export file          --------->  sources/          |
                                                             v
                                            pipeline: download, speech, pictures, summary
                                                             |
                              Claude on the PC <  connector.py  |  notes.py > Google Drive
```

| Part | Where | Change it when |
|---|---|---|
| Phone screens (Flutter) | `phone-app/lib/screens` | what a screen shows or does changes |
| Phone colours, letters and shapes | `phone-app/lib/look.dart` | you want your own brand's look |
| The colour each reel gets from its picture | `phone-app/lib/colour.dart` | you want calmer or stronger reel pages |
| Phone languages | `phone-app/lib/urdu.dart`, `choices.dart` | a text changes, or you add a language |
| Phone folders | `phone-app/lib/folders.dart` | you want other folders |
| Phone food: amounts, timers, shopping list | `phone-app/lib/food.dart` | recipes are read or added up differently |
| Phone: how it went, the reality check's answer, whose reels work | `phone-app/lib/results.dart` | you want other results or another ranking |
| Phone: the moment of a step | `momentOf` in `phone-app/lib/reel.dart`, `widgets/clip.dart` | clips start or end at the wrong time |
| Phone links: which sites, who brings the video | `phone-app/lib/links.dart` | you add a site |
| Phone notifications and reminders | `phone-app/lib/alerts.dart` | when or how the app speaks up changes |
| Phone backup | `phone-app/lib/backup.dart` | you keep something new that must survive a new phone |
| Phone: background work, widget, screen on | `phone-app/lib/host.dart` and the Kotlin files beside `MainActivity.kt` | Android changes its rules |
| Phone buttons, rows, tabs, covers, character | `phone-app/lib/widgets` | something looks different on every screen |
| Phone: steps and code in a summary | `phone-app/lib/summary.dart` | summaries are laid out differently |
| Phone alone: the work | `phone-app/lib/phone.dart` | the order of work or what is kept changes |
| Phone alone: getting reels | `phone-app/lib/instagram.dart` | Instagram changes, or you switch to a licensed source |
| Phone alone: the AI | `phone-app/lib/gemini.dart` | you want another model, wording or AI |
| Phone alone: sound without pictures | `phone-app/lib/sound.dart` | a video format is not understood |
| Phone with the PC | `phone-app/lib/pc.dart` | the PC's answers change |
| Getting reels | `pc-app/reel_inbox/sources/instagram.py` | Instagram changes, or you switch to a licensed source |
| Reading exports | `sources/instagram_export.py` | Instagram changes its export files |
| Speech and pictures | `reading/media.py` | you want better or faster reading |
| Summaries | `summary.py` | you want other wording, categories or another AI |
| Claude connection | `connector.py` | you want to give Claude new abilities |
| iPhone sharing | `share` in `server/app.py`, steps in `server/web/connected.html` | Apple changes Shortcuts, or an iPhone app replaces it |
| Web page and phone access | `server/` | the PC page or access rules change |
| Storage | `store.py` | you need new fields |

On the phone, Gemini opens YouTube links itself. TikTok and Facebook links are kept, and the app asks for the video,
because it does not take videos from those sites.

On the PC, another video site is a new file in `sources/` that offers `find_links` and `download`, like
`instagram.py`, plus a line in `pipeline.py` and `server/app.py` to use it.

The screens only know `inbox.dart`. `phone.dart` and `pc.dart` are its two versions, so a third one, such as your
own server, needs no new screens.

## Rules worth keeping

- Every text on a phone screen goes through `context.t('...')` and has its Urdu in `urdu.dart`. A test finds the ones
  that are missing.
- Reading goes on in the background for about three minutes, the longest Android allows for this kind of work.
  What is left continues when the app is opened again.
- A page has one colour, and it comes from the picture of its reel. `phone-app/lib/colour.dart` finds it and
  `Look.world` makes the page from it. Tests check that words stay readable for every colour. The app around the
  reels is black and white with one accent colour. Large titles use Roboto Condensed (Apache licence, in
  `phone-app/assets/fonts/`).
- Videos are kept on the phone up to 500 MB, the oldest go first. A reel must stay useful without its video.
- What Gemini answers is checked before it is kept: numbers must point to a real ingredient, step or reel.
- Android may bring a reminder up to an hour late. Being exact would need one more permission.
- Each person uses their own Gemini key, kept in the phone's protected storage and sent only to Google. Never put
  a key of yours inside the app: anyone can take it out.
- A reel is a stranger's content. It is shown as plain text only, and summaries run with every Claude tool
  switched off, so a reel cannot make Claude do anything.
- Only the PC itself can open settings. Phones need the secret from the code. The iPhone share and home screen
  addresses contain that secret, so never log them or show them to anyone else.
- Shared reels are written to the phone first and sent second.

## Test and update

From `pc-app`: `uv run pytest`. From `phone-app`: `flutter test`, and
`flutter test test/more_test.dart --plain-name "version without downloads" --dart-define=OWN_VIDEOS_ONLY=true`.

- When Instagram downloads stop working, first update the downloader: `uv lock --upgrade-package yt-dlp`.
- After changing the phone app, raise `version` in `phone-app/pubspec.yaml`, run `Build phone app.cmd`, and install the
  new `ReelInbox.apk` over the old one. Reels stay, as long as it is signed with the same key. Until you make your own,
  that is `.android/debug.keystore` in your user folder: keep a copy, and never upload it.
- `flutter_local_notifications` stays on version 22 until the project moves to a newer Android build tool:
  version 23 needs Android platform 37, which the tool used now does not find.
- Storage has no upgrade steps yet. Before adding a column to `store.py`, add an `ALTER TABLE` for people who
  already have an inbox.
