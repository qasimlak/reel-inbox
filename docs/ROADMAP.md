# What comes next

## Not built yet

- **iPhone app.** iPhones share reels through Apple's Shortcuts app and use the inbox in the browser. That
  has no waiting list for when the PC is off, and each person sets the shortcut up by hand. The Flutter app also
  has iPhone code, but nobody has built or run it on an iPhone yet: see IPHONE.md. Appearing in the Share menu
  without a shortcut needs an Apple "Share Extension".
- **Sending to the PC in the background.** Shares made while the PC is off are sent when the phone app is next used.
- **Ringing timers.** The timer rings only while the screen with the steps is open.
- **A reality check with the web.** Google Search in the Gemini API is not part of the free plan. With a paid key it
  is one more line in `gemini.dart`, and the check could name its sources.
- **Use away from home with the PC.** The phone reaches the PC on the same Wi-Fi. A private network app such as
  Tailscale extends that. The phone alone, with Gemini, works anywhere.
