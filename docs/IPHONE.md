# Reel Inbox on an iPhone

Apple only lets iPhone apps be built on a Mac. GitHub can lend you one, so a Windows PC is enough.
**This route has not been tried yet.** The app itself is tested on Android; expect to fix small things.

## 1. Build it

1. Make a free account at github.com and a repository. Upload this project to it.
2. Open **Actions > Build iPhone app > Run workflow**. A private repository has a monthly limit of free
   minutes, and Mac minutes count for more than others.
3. When it is done, open the run and download **ReelInbox-iPhone**. Unzip it to get `ReelInbox.ipa`.

## 2. Install it

With a free Apple account, an app installed this way works for **7 days** and then has to be refreshed.
A paid Apple Developer membership lasts a year and is needed for TestFlight and the App Store.

1. On the PC, install iTunes and iCloud from Apple's website (not the Microsoft Store versions), and
   Sideloadly from sideloadly.io. It is not made by Apple and asks for an Apple account, so use a spare one.
2. Connect the iPhone by cable, choose `ReelInbox.ipa` in Sideloadly, and start.
3. On the iPhone: Settings > General > VPN & Device Management > trust your account. Then Settings >
   Privacy & Security > Developer Mode > on.

## 3. Add it to the Share menu

In Apple's Shortcuts app, make a new shortcut:

1. Name it **Reel Inbox** and turn on **Show in Share Sheet** in its details.
2. Add the action **Open URLs**. Type `reelinbox://add?text=` and directly after it pick **Shortcut Input**.

Without the shortcut, copy the reel's link and use the **+** button in the app.

## Without building anything

Download the reel or make a screen recording, open Google's Gemini app, tap **+**, choose the video, and ask
for a summary. Google allows free accounts videos of up to 5 minutes in total.
