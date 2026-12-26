# Contributing

Small changes are great: a fixed typo, a clearer text, one bug. For something bigger, open an issue first so we can agree
on it before you spend time on it.

## Set up

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.44 or newer for the phone app. Only the PC part needs
[uv](https://docs.astral.sh/uv/).

1. Fork the repository and clone your fork.
2. `cd phone-app` and `flutter run`, with a phone connected or an emulator open.
3. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) has a table of which file does what.

The tests do not need a Gemini key. To try the app itself you use your own.

## Send a change

1. Make a branch and change one thing.
2. Run the checks:

   ```
   cd phone-app
   dart format --line-length 100 lib test
   flutter analyze
   flutter test
   ```

   If you changed the PC part: `cd pc-app` and `uv run pytest`.
3. Open a pull request. For anything visible, add a screenshot.

GitHub runs the same checks on every pull request.

## Good to know

- Every text on a phone screen goes through `context.t('...')` and needs its Urdu in `urdu.dart`. If you do not know
  Urdu, leave it out and say so in the pull request. One test will fail and name the missing text; it can be added before merging.
- The look is meant to stay calm: large titles, space, and one colour per page. Colours are in `look.dart`.
- Never put a key, a token or somebody's reel in an issue, a test or a commit.
- An installed copy of the app was signed with somebody's own key. If Android refuses your build, save a backup in the
  app's settings, remove the app and install yours.

## License

Your contribution is published under the [AGPL-3.0](LICENSE), like the rest. By sending it you also allow the owner of
this repository to offer it under other terms, for example in an app store. You keep the rights to your own work.
