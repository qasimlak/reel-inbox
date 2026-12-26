# Reel Inbox

[![Checks](https://github.com/qasimlak/reel-inbox/actions/workflows/checks.yml/badge.svg)](https://github.com/qasimlak/reel-inbox/actions/workflows/checks.yml)

For the reels you save and never open again. Share one to the app and it writes down the summary, the steps or the
recipe, so you can actually use it.

![Home, a reel, a cooking step and the kitchen page](docs/screens.png)

- **Step by step.** One step fills the screen and plays the part of the reel that shows it. Timers included.
- **Kitchen.** Take a photo of your fridge and see which of your saved recipes you can cook.
- **Shopping list.** Scale a recipe to any number of people and add what is missing.
- **Did it work?** Note how it went. Over time you see whose reels are worth your time.
- **Is it true?** What the maker is selling, what the reel leaves out, and which of your other reels disagree.
- Questions, reminders, search, folders and backup. English and Urdu.

It works with Instagram and YouTube links. For TikTok and Facebook you add the video yourself.

## Try it

There is no ready download yet, so you build it. You need [Flutter](https://docs.flutter.dev/get-started/install) and
an Android phone or emulator.

```
git clone https://github.com/qasimlak/reel-inbox.git
cd reel-inbox/phone-app
flutter run
```

The app asks for your own Gemini key, which is free from Google. Then share a reel from Instagram and pick
**Reel Inbox**.

- **iPhone:** the code is there, but nobody has run it on one yet. See [docs/IPHONE.md](docs/IPHONE.md).
- **With a PC:** there is also a Windows part that uses Whisper and Claude instead of Gemini. See
  [docs/PC.md](docs/PC.md).

## Before you use it

- With a free key, Google may use what you send to improve its products, and people may read it. Google asks for users
  of 18 or older.
- Instagram's terms do not allow automated collection without its permission, and the app fetches the reel you share.
  Build with `--dart-define=OWN_VIDEOS_ONLY=true` and it takes nothing from Instagram: you share the video instead.
- Some reels cannot be fetched, often because of their music. Save those in Instagram and share the video.
- "Is it true?" is what Gemini knows. It does not look things up on the web.

This project is not connected to Instagram, Meta, Google or Anthropic.

## Contributing

Help is welcome, also if it is your first time. Start with [CONTRIBUTING.md](CONTRIBUTING.md) and the
[good first issues](https://github.com/qasimlak/reel-inbox/labels/good%20first%20issue).

- [How it is built](docs/ARCHITECTURE.md): which file does what
- [What comes next](docs/ROADMAP.md)

## License

[AGPL-3.0](LICENSE). You can use, change and share it. If you pass on a changed version or run it as a service, its
code has to be open too. The Roboto Condensed font has its own [license](phone-app/assets/fonts/LICENSE.txt).
