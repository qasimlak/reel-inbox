# Reel Inbox

Share an Instagram reel from your phone and get something you can use: a summary, the steps with the moment of the
video that shows each one, or a recipe with its shopping list. It also remembers what worked for you, and tells you
when a reel leaves something out. There are two ways:

| | On the phone alone | With your PC |
|---|---|---|
| Who reads it | Gemini, with your own free key | Whisper on your PC, then Claude |
| Pictures | Only if you ask | Always |
| Works away from home | Yes | No |
| Android | App | App |
| iPhone | [Has to be built first](docs/IPHONE.md) | Browser and a shortcut |

## The phone alone

1. Install `phone-app/ReelInbox.apk` on an Android phone. It is not in the repository:
   [build it first](#change-and-upgrade-it).
2. Tap **Get a free key from Google**, make a key, paste it, and tap **Start**.
3. In Instagram, tap **Share**, choose **Reel Inbox**, and say what you want from it. You go back to Instagram, and a
   notification tells you when the summary is ready. Allow notifications the first time it asks.

What you can do with a reel:

- **Did it work?** When you mark a reel as done, say how it went and what you will change next time. The note comes
  back when you do it again, and **You** shows whose reels work for you.
- **Kitchen:** take a photo of your fridge. The app finds which of your own saved recipes fit, what is missing, and
  what can replace it.
- **Is it true?** shows what the maker gains, what the reel leaves out, and which of your other reels say the
  opposite. It is Gemini's own knowledge, without the web.
- **Cook** or **Step by step** shows one step at a time and plays the part of the video that belongs to it, with timers.
- **Ingredients** for any number of people. Add what is missing to the **shopping list** and send it on WhatsApp.
- **Ask** a question about it, or tap **Remind me**.
- Find it again by searching or by folder. Hold a reel, or tap its three dots, to finish or delete it.
- **YouTube** links work the same way. For **TikTok** and **Facebook** the app keeps the link and asks for the video.
- **You > Settings** has the language (English or Urdu), the backup and the room that videos take. Add the **widget**
  from your phone's home screen.

Good to know:

- **Look at the pictures too** is off. Turn it on for code or text on screen.
- Instagram keeps back some reels, often because of their music. Download those in Instagram, then share the
  video from your gallery to Reel Inbox, or tap **Choose the video**.
- **Send to Claude or Gemini** passes the text to that app, if you want to go on there.
- Instagram's terms do not allow collecting from it automatically without its permission, and the app fetches the reel
  you share. To stay clear of that, build it with `--dart-define=OWN_VIDEOS_ONLY=true`: it then takes nothing from
  Instagram, and you share the video yourself.
- With a free key, Google may use what you send to improve its products, and people may read it. Google's terms
  ask for users of 18 or older, and say the Gemini API is for "professional or business purposes".

## With your PC (set up once)

1. **PC:** double-click `Start Reel Inbox.cmd`. The first start downloads its parts and takes a few
   minutes. If Windows asks about the network, allow **private networks**. Windows must also treat your home
   network as private: Settings > Network & internet > your connection > **Private network**. If it says
   Public, your phone cannot connect.
2. **Claude on this PC:** run `claude auth login`, then double-click `Connect Claude.cmd`.
3. **Phone:** on the PC page open **Settings** and scan the code with the phone's camera. The phone must be
   on the Wi-Fi of the same router as the PC. Then follow the page that opens:
   - **Android:** install the app, go back to that page, and tap **Connect the app**. The app then uses the
     PC instead of Gemini.
   - **iPhone:** add the inbox to your home screen, then add Reel Inbox to the Share menu with Apple's
     Shortcuts app. The page has the steps and the address to paste.

## Every day with the PC

- In Instagram, tap **Share**, choose **Reel Inbox** (it may be under More), and say what you want done.
- **On the PC**, ask Claude: "What is in my reel inbox?" or "Build the QR code reel."
- **On Android**, open a reel in the app and tap **Send to Claude or Gemini**, then choose the app.
- **On iPhone**, open the inbox, tap **Copy for Claude**, and paste it into the Claude app.

If the PC is off, reels shared on Android wait on the phone. They are sent the next time you open the app or
share another reel while the PC is reachable. On iPhone nothing waits: you see an error, so share it again later.

## Saves and likes

Instagram does not let apps see these live. It can export them, once or on a daily schedule:

1. Instagram > Accounts Center > Your information and permissions > Export your information.
2. Choose **JSON**, and only **Saved** and **Likes**.
3. Either download the file and choose it in Settings, or send it to Google Drive every day and enter
   that synced folder in Settings. Google Drive for desktop must be running.

The newest 10 are prepared after each import. The rest wait under **Saves and likes** until you ask.

## Claude on the phone through Google Drive (optional)

Enter a synced Google Drive folder under **Notes folder** in Settings. Every finished reel is also saved
there as a text file, which Claude can find through its Google Drive connector.

## Good to know

- Your reels stay in `.reel-inbox` in your user folder. Speech is turned into text on your own PC.
- The caption, speech and pictures go to Claude when it writes a summary or when you ask it about a reel.
- The app never logs in to Instagram. Private reels and photo posts need a screen recording or screenshot.
- Automatic summaries use your Claude plan. You can switch them off in Settings.

## Change and upgrade it

You need [Flutter](https://docs.flutter.dev/get-started/install) with the Android tools, and
[uv](https://docs.astral.sh/uv/) for the PC part.

1. Get the project: `git clone` it, or download it as a ZIP.
2. Try the phone app on a connected phone or an emulator: `flutter run` in `phone-app`.
3. Change it. [The list of parts](docs/ARCHITECTURE.md) says which file does what.
4. Check it: `flutter analyze` and `flutter test` in `phone-app`, `uv run pytest` in `pc-app`.
5. Raise `version` in `phone-app/pubspec.yaml`, run `Build phone app.cmd`, and install the new `ReelInbox.apk` over
   the old one. Your reels stay.

Step 5 only works with the same signing key. Until you make your own, that is `.android/debug.keystore` in your user
folder. Keep a copy of it somewhere safe and never upload it: with another key, Android refuses the update, and
removing the old app deletes its reels. Save a copy in Settings first.

There is no key, password or reel in this project. Gemini keys live only on each person's phone.

More: [how it is built and upgraded](docs/ARCHITECTURE.md), [what comes next](docs/ROADMAP.md).
