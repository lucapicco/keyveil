# Keyveil

**Grab a cloth, your Mac won't notice.**

Keyveil is a small, free Mac app that puts your MacBook in cleaning mode: the screen goes black and the keyboard and trackpad ignore every touch, so you can wipe them without waking anything up or triggering shortcuts. When you're done, hold the two keys you chose for 3 seconds and everything is back as it was.

Two modes:

- **Screen and keyboard** — the built-in display goes black at zero brightness, and keyboard, trackpad and mouse are locked.
- **Keyboard only** — keyboard and trackpad are locked while the screen stays usable, for example to keep watching a video.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/images/window-dark.jpg">
    <img src=".github/images/window-light.jpg" width="480" alt="Keyveil window: choose Screen and keyboard or Keyboard only, the keys that wake the Mac, and Start cleaning">
  </picture>
</p>
<p align="center">
  <img src=".github/images/countdown.jpg" width="320" alt="Before cleaning: a countdown while the dots fade to black">
  <img src=".github/images/unlock.jpg" width="320" alt="To get back: hold left and right Command until the countdown ends">
</p>
<p align="center"><sub>Shown in Italian. The app is also available in English.</sub></p>

## Privacy

- Keyveil never records, stores or sends keystrokes. It only looks at the modifier keys to recognise the exit combination. See [`InputBlocker.swift`](Sources/Keyveil/InputBlocker.swift).
- It doesn't connect to the internet: no accounts, analytics or ads.
- It needs one permission (Accessibility, called *Device Control and Data Access* on macOS 27), only to block input. You can remove it at any time in System Settings.

## Requirements

- A MacBook with Apple silicon and macOS 14 or later.
- The lid open and no external display connected.

## Install

1. Download `Keyveil.dmg` from the [latest release](../../releases/latest) and drag Keyveil to Applications.
2. The first time you open it, macOS says it can't verify the app: click **Done**, then go to **System Settings › Privacy & Security** and click **Open Anyway**. This is because Keyveil is an independent project without a paid Apple developer membership.
3. In Keyveil click **Allow access** and turn Keyveil on in the Settings page that opens.

Each release lists the SHA-256 checksum of the DMG, so you can check the file you downloaded.

## Safety nets

- If Keyveil stops responding, after 5 seconds it restores brightness, backlight and pointer and quits.
- If it quits unexpectedly, a small guardian process restores the brightness.
- If the Mac sleeps, locks or switches user during a session, the session ends and everything is restored.
- Holding the power button still turns the Mac off: that is a hardware safeguard no app can block.

## Known limits

- Screen and keyboard brightness use private Apple frameworks (DisplayServices, CoreBrightness). They work on macOS 27 but may break with future macOS updates.
- Caps Lock can still turn on its light, and macOS may let keystrokes through while a password field is focused.
- Blocking works per category (all keyboards, all pointers), not per device.

## Build from source

Keyveil uses Swift Package Manager and only Apple frameworks; the Command Line Tools are enough (no Xcode needed).

```sh
swift build                    # compile only
./scripts/build-app.sh         # build/Keyveil.app, ad-hoc signed for this Mac
./scripts/make-dmg.sh          # build/Keyveil.dmg for distribution, with its SHA-256
```

`build-app.sh` signs ad-hoc with the hardened runtime. The local build is identified by its bundle id, so the permission survives rebuilds; `--publish` (used by `make-dmg.sh`) ties the signature to the exact binary.

## About

Keyveil is a personal project by [Luca Picco](https://www.lucapicco.com), a UX designer, maintained in my spare time. If it's useful to you, you can [buy me a coffee](https://ko-fi.com/lucapicco).

Keyveil is not affiliated with Apple. Mac and MacBook are trademarks of Apple Inc.

## License

[GPL-3.0](LICENSE). You can use, study, modify and share Keyveil; if you distribute it, modified or not, you must share the full source code under the same license.
