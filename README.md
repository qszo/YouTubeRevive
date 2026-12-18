# YouTubeRevive (ARMv6) – Make old YouTube actually work

Functional revival of the stock YouTube.app for iPhone 2G / 3G / iPod touch 1G (iOS 3.1.x).

## What it does

- Hooks `NSURL` + `NSURLConnection`
- Detects video IDs and tries to resolve progressive 360p MP4
- Rewrites dead Google/YouTube hosts to a TubeRepair-style translation backend
- Ships a default preferences plist
- Logs with `[YouTubeRevive]`

This follows the classic TubeFixer / TubeRepair approach (the only realistic path on ARMv6).

## Fix for the GitHub Actions error you saw

`macos-14` was retired by GitHub on 2 November 2026.  
The workflow now uses `macos-15`.

## Build

1. Push to GitHub
2. Actions → “Build YouTubeRevive .deb”
3. Download the artifact

Or locally:
```bash
export THEOS=~/theos
make package FINALPACKAGE=1
```

## On device

1. Install **TLSFix** (required)
2. Install the `.deb`
3. Make sure the original iOS 3.1.3 `YouTube.app` is present
4. Open YouTube and check syslog

### Preferences

The package installs a default plist at:

`/var/mobile/Library/Preferences/com.legacy.youtuberevive.plist`

You can edit it (or recreate it) to change the backend:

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

## Next steps for best results

1. Class-dump the YouTube binary you attached
2. Replace the generic NSURL hooks with the exact methods the app uses for video URLs and feeds
3. Point the backend at a working translation server (or improve the on-device progressive path)

## References

- TubeFixer / TubeRepair
- Preloading/TubeReplacer
- TLSFix (ObscureMosquito / nfzerox)
