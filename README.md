<p align="center"><img src="icon/icon-1024.png" width="128" alt="WhyApp icon"></p>

# WhyApp

**Why send a voice message when you could have typed it?** WhyApp reads them for you.

WhyApp is WhatsApp on your Mac, with a transcript under every voice message.

![WhyApp showing transcripts under voice messages](docs/screenshot.png)

Click the transcript link under a voice message and the text appears right in the bubble, styled like WhatsApp. Transcription runs on your Mac with the speech engine built into macOS: no account, no server, no model to download.

## What it does

- A transcript link under every voice message, received or sent, in WhatsApp's own colors (light and dark).
- On-device transcription with Apple's `SpeechAnalyzer`. French and English are tried by confidence, plus your Mac's preferred languages, so mixed-language chats just work. Filler words like "uh" are removed.
- About 25 MB for the app itself, about 10 MB while transcribing, nothing running in the background.
- A real Mac app: Dock icon, macOS notifications, unread badge, file uploads, downloads to `~/Downloads`, microphone for voice notes. Closing the window keeps you connected.
- Autocomplete that writes like you: a grey suggestion after the cursor, **Tab** to accept, **Esc** to hide. It learns from your own messages (your history on first launch, then every message you send, from the Mac or your phone) and keeps them in `~/Library/Application Support/WhyApp/style.json`, on your Mac only.
- Drag and drop files onto a chat without the flickering drop zone WhatsApp Web shows in WebKit.

## How it works

WhyApp is a small native shell (Swift, AppKit) around the **official WhatsApp Web**, loaded in a `WKWebView`. Nothing about WhatsApp is modified or reimplemented:

1. `Resources/inject.js` watches the open chat for voice messages and adds the transcript line under the player.
2. On click, it asks WhatsApp Web's own download manager for the decrypted audio of that message.
3. The audio goes to the native side, which transcribes it with `SpeechTranscriber` and sends the text back.

You log in once by scanning a QR code, exactly like WhatsApp Web in a browser. Your messages never leave your Mac.

## Requirements

- macOS 26 or later (for `SpeechAnalyzer`)
- Swift 6.2 or later (Xcode or the Command Line Tools)

## Build and install

```sh
git clone https://github.com/Mossab28/whyapp.git
cd whyapp
./build.sh
```

`build.sh` compiles the app and installs it to `/Applications/WhyApp.app`. It signs ad hoc by default; set `SIGN_ID` to your own signing identity to keep macOS permissions (like the microphone) across rebuilds.

To check transcription without the UI:

```sh
/Applications/WhyApp.app/Contents/MacOS/WhyApp --transcribe voice.opus
```

## Notes

- WhyApp is an unofficial project, not affiliated with or endorsed by WhatsApp or Meta. WhatsApp is a trademark of its owner.
- It relies on WhatsApp Web internals that can change at any time. If the transcript line disappears after a WhatsApp update, open an issue.
- Features WhatsApp Web does not support in Safari are not available here either.

## License

[PolyForm Noncommercial 1.0.0](LICENSE.md). Free to use, modify and share for any noncommercial purpose. Commercial use is not permitted without permission.

Required Notice: Copyright (c) 2026 Moss'Ab (https://github.com/Mossab28)
