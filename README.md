# YouTubeRevive (ARMv6) – Make old YouTube actually work

Functional revival of the stock YouTube.app for:

- iPhone 2G / 3G
- iPod touch 1st gen
- iOS 3.1.x – early 4.x

## What this does (not a useless skeleton)

1. Hooks **NSURL** and **NSURLConnection** so every network request the YouTube app makes is examined.
2. Detects video IDs and tries to resolve a **progressive 360p MP4** (the format the ancient player can play).
3. Rewrites dead Google / YouTube API hosts to a living **TubeRepair-style translation backend**.
4. Supports a custom backend URL via a simple preferences plist.
5. Logs everything with the tag `[YouTubeRevive]` so you can debug on device.

This is the classic TubeFixer / TubeRepair strategy, updated and made ready for ARMv6 devices in 2026.

## Why not full TubeReplacer?

TubeReplacer’s full on-device Innertube + SABR + POToken + adaptive pipeline is too heavy and uses too many modern Objective-C features for 128–256 MB ARMv6 devices running iOS 3. The translation-backend + progressive rewrite approach is the realistic way to get playable video + channels.

## Requirements

- Jailbroken ARMv6 device (iOS 3.1+)
- MobileSubstrate
- **TLSFix** (mandatory for modern HTTPS)
- Stock YouTube.app from iOS 3.1.3

## Build the .deb

### GitHub Actions
1. Push this repo to GitHub
2. Actions → “Build YouTubeRevive .deb”
3. Download the artifact

### Local
```bash
export THEOS=~/theos
make package FINALPACKAGE=1
```

## First run

1. Install the .deb
2. Install TLSFix + modern roots
3. Open YouTube
4. Check syslog for `[YouTubeRevive]` messages

### Optional config

`/var/mobile/Library/Preferences/com.legacy.youtuberevive.plist`

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CustomBackendURL</key>
	<string>https://your-server.example.com</string>
	<key>PreferDirectProgressive</key>
	<true/>
</dict>
</plist>
```

## Making it rock-solid (next work)

1. Class-dump the YouTube binary you have and replace the generic NSURL hooks with the exact methods the app uses for playback URLs and feeds.
2. Point `kDefaultBackend` (or the plist) at a working translation server, or improve the on-device progressive resolver.
3. Add minimal feed / channel response rewriting so the UI shows real data.
4. Keep allocations tiny – these phones have almost no RAM.

## References

- TubeFixer / TubeRepair (original redirect idea)
- Preloading/TubeReplacer (modern client & stream knowledge)
- TLSFix by ObscureMosquito / nfzerox
