<p align="center"><img src="Support/icon-1024.png" width="160" alt="X66 Music Sync icon"></p>

# X66 Music Sync

Native macOS music sync for the **ATTACK SHARK X66** keyboard. The keys light up as a 16-band
spectrum that follows whatever your Mac is playing: Spotify, Apple Music, YouTube, games, anything.

The official driver is Windows-only. It runs under Wine, but its music mode never reacts there,
because it listens to audio through WASAPI loopback capture, which Wine does not provide on macOS.
This app does the same job natively: it reads system audio through a Core Audio process tap and
sends the keyboard the same HID packets the Windows driver sends.

## Features

- Lighting tab with the whole X66 drawn on screen:
  - User lighting: click keys to paint them, with exact `#RRGGBB` and RGB values; reads the layout
    your keys show when the app opens, and checks every key after writing it to the keyboard
  - The 19 built-in effects with their color, Colorful, brightness, speed and direction controls
  - Album Artwork mode: the whole keyboard takes the main color of the song's cover, from any player
    that shows up in macOS Now Playing
  - Live mirror over USB: the on-screen keyboard shows what your keys show, several times a second
  - Saved layouts: save user lighting under a name, switch between layouts, delete them, and import or export
    them as `.json` files (the same format as `x66sync colors read`)
- Music-reactive lighting with the driver's color styles: Green/Yellow/Red, Rainbow, Reverse
  Rainbow, Gradient, Spectrum Cycle, White, plus Album Artwork, which uses the cover's colors over
  USB and the nearest built-in color over 2.4G. Over 2.4G the keyboard draws the bars itself, and its
  firmware shows Spectrum Cycle as plain red (the Windows driver sends the same code)
- Background color and brightness, sensitivity control
- Settings window plus a menu bar icon; settings are remembered
- Leaves your saved keyboard lighting alone: when sync stops, the keyboard returns to its own profile
- Reconnects on its own when the keyboard is unplugged, replugged or wakes up
- Universal app (Apple Silicon and Intel), macOS 15 or later

## Roadmap

The goal is to replace the whole Windows driver, one feature at a time.

| Feature | Status |
| --- | --- |
| Music sync | Done |
| Lighting modes: built-in effects with color, brightness, speed and direction | Done |
| User lighting: per-key colors on an on-screen keyboard | Done |
| Key remapping on the top and Fn layers | Planned |
| Macros | Planned |
| System settings: sleep time, key response time, Win/Alt+F4/Alt+Tab lock, resets | Planned |
| Profiles with import and export | Planned |
| Lighting settings over the 2.4G dongle | Done (no live mirror or color read-back) |

## Install

1. Download `X66-Music-Sync-<version>.zip` from [Releases](../../releases) and unzip it.
2. Move **X66 Music Sync.app** to Applications.
3. The app is not notarized, so the first launch is blocked. Right-click the app and choose
   **Open**, or run `xattr -dr com.apple.quarantine "/Applications/X66 Music Sync.app"`.
4. Allow **System Audio Recording** when macOS asks. It is listed later under System Settings >
   Privacy & Security > Screen & System Audio Recording.
5. Connect the keyboard by USB cable and play some music.

## Connections

| Connection | Status |
| --- | --- |
| USB cable (`0C45:8006`) | Working |
| 2.4G dongle (`0C45:FEFE`) | Music sync and lighting settings working; reading colors back needs USB |
| Bluetooth | Not possible: over Bluetooth the keyboard exposes no lighting channel (tested, see below) |

## Build from source

```
zsh make-app.sh             # builds dist/X66 Music Sync.app and a release zip
zsh make-app.sh --install   # also copies the app to ~/Applications
```

Needs Xcode 16 or later. The binary also works from a terminal: `x66sync probe`, `x66sync test`,
`x66sync run --rhythm rainbow`, `x66sync colors read <file>`, `x66sync effect breath --color 00FF00`. Audio captured from a terminal needs the terminal's own permission.

The icon is drawn by `Support/make-icon.swift`.

## Why not Bluetooth

Over Bluetooth (`X66 5.0-1`, same `0C45:FEFE` ids as the dongle) the HID descriptor only has key, media and
pointer inputs plus the 8-bit keyboard LED output: there is no vendor report to carry colours. The only other
writable spot is the vendor GATT characteristic `FEE0`/`FEE1`. It accepts writes, but neither the dongle's music
packet nor the USB lighting frames sent through it change the keys. The official Windows driver offers only USB
and 2.4G for the same reason.

## How it works

The protocol was worked out by disassembling the Windows driver (DeviceDriver.exe 1.0.0.5) for
interoperability. No code or assets from the driver are included here.

USB uses the vendor HID collection `FF13` with 64-byte feature reports (report id 0):

| Step | Report | Notes |
| --- | --- | --- |
| Begin frame | `04 20 00 00 00 00 00 00 08` | Read a feature report back; byte 3 = `01` is the ack |
| Key colors | 512 bytes as 8 feature reports | `[light_index, R, G, B]` per key |
| End frame | `04 02` | Ack as above |

The keyboard draws streamed frames on top of its current mode and goes back to its saved profile
shortly after the stream stops.

The 2.4G dongle takes a 32-byte output report on interface 3 (`MI_03`, the 32-byte vendor
interface): `0B 1C 00 fore back amp h0..h20 … sum`. `fore` is the color style (1 G/Y/R, 2 rainbow,
3 reverse rainbow, 4 gradient, 5 cycle, 6 white; the driver also lists 7 red, 8 orange, 9 yellow,
10 blue, 11 green, 100 ambilight), `amp` defaults to 100, `h` are column heights 0–6, and the last
byte is the 8-bit sum of the first 31. The dongle firmware draws the bars itself. The packet has no
RGB values, and in our tests code 100 stopped drawing bars after a second or two.

Lighting goes through the same report, with the same checksum: `05 10 00` + the 16-byte effect record
`mode R G B 0 0 0 0 colorful brightness speed direction 0 0 AA 55`. User lighting sends that record with
mode `80`, then 576 bytes of `[light_index, R, G, B]` as 21 packets of `14 length index` + up to 28 bytes.

Album artwork comes from the private MediaRemote framework, which recent macOS versions only answer for
Apple's own programs, so a small helper runs inside `/usr/bin/perl`. A macOS update could break it.

## Disclaimer

An independent project, not affiliated with or endorsed by ATTACK SHARK. Use at your own risk.

## License

MIT
