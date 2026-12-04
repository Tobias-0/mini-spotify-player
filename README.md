# Mini Spotify Player

A tiny, always-on-top Spotify controller for macOS. It sits in a corner of your screen showing the current song and album art, with previous / play-pause / next buttons, so you don't have to open the full Spotify app.

- Frosted-glass bar that floats above all windows and every desktop/Space
- Drag it anywhere — it snaps to the nearest screen corner when you let go
- Global shortcuts: **⌘.** next song, **⌘,** previous song
- Appears when Spotify opens and hides when it quits
- No Dock icon, no Spotify login or API key — it talks to the Spotify desktop app directly
- Universal (Apple Silicon + Intel), macOS 12 Monterey or later

## Install

### Option 1: Download

1. Download `Mini-Spotify-Player.zip` from the [latest release](../../releases/latest) and unzip it.
2. Move **Mini Spotify Player.app** into your **Applications** folder.
3. The app isn't notarized by Apple, so the first launch is blocked. Allow it once:
   - Double-click the app, close the warning, then go to **System Settings → Privacy & Security** and click **Open Anyway**, or
   - run in Terminal: `xattr -dr com.apple.quarantine "/Applications/Mini Spotify Player.app"`
4. When asked whether it can control Spotify, click **OK**.

### Option 2: Build from source

Requires Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/Tobias-0/mini-spotify-player.git
cd mini-spotify-player
./build.sh
open "Mini Spotify Player.app"
```

## Usage

| Action | How |
|---|---|
| Play / pause, previous, next | Click the buttons |
| Next / previous song from any app | **⌘.** / **⌘,** |
| Open Spotify | Double-click the widget |
| Move | Drag — it snaps to the nearest corner |
| Open Spotify, toggle always-on-top, quit | Right-click the widget |

**Note:** while the widget is showing, ⌘. and ⌘, are captured system-wide, so apps won't receive them (⌘, normally opens Settings). Change them in `main.swift` (`HotKeys.register`) and rebuild if that's a problem.

**Start at login** (so it can appear whenever Spotify opens): System Settings → General → Login Items → **+** → Mini Spotify Player.

## Troubleshooting

- **Buttons do nothing / shows "Not playing":** check System Settings → Privacy & Security → Automation → Mini Spotify Player → Spotify is on.
- Requires the Spotify **desktop app** (not the web player).

## License

MIT — not affiliated with or endorsed by Spotify.
