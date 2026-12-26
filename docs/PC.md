# Reel Inbox with your PC

The PC turns the speech into text with Whisper and hands it to Claude. Use this if you have a Claude plan, want the
pictures read every time, or have an iPhone. Phone and PC must be on the same Wi-Fi.

## Set it up once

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

## Every day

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
