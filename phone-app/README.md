# Reel Inbox phone app

Flutter app that receives reels from the Share menu and reads them with Gemini, or shows what the PC made of them.
The full list of parts is in `docs/ARCHITECTURE.md`.

- `lib/phone.dart`: reading and keeping reels on this phone
- `lib/pc.dart`: pairing, the waiting list, and every conversation with the PC
- `lib/incoming.dart` and `MainActivity.kt`: text shared from other apps
- `lib/screens/`: what you see
- `lib/look.dart`: every colour and shape
- `lib/colour.dart`: the colour a reel gets from its picture
- `lib/widgets/`: rows, buttons, tabs, covers, the clip of a step and the character

Test with `flutter test`. Build with `Build phone app.cmd`.
