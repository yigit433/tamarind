![Tamarind: clean developer caches, projects and Docker, and control your Mac from the menu bar](docs/banner.png)

**English** | [Türkçe](README-tr.md)

# Tamarind

A macOS app that cleans developer caches, project folders and Docker leftovers, with quick system controls that are also in the menu bar.

## Install

Download the zip from the [latest release](https://github.com/yigit433/tamarind/releases/latest), open it and move Tamarind to Applications. It needs macOS 14 or later and runs on Apple silicon and Intel.

Tamarind is not notarized by Apple. The first time you open it, macOS blocks it: go to System Settings → Privacy & Security and choose **Open Anyway**. Later versions install from inside the app.

## Controls

- **Switches:** dark mode, keep awake (with a timer), hide desktop icons, mute
- **Quick modes:** Present, Focus and Keyboard Cleaning, which locks all input until Control + Esc is held for 3 seconds
- **Actions:** screen saver, empty Trash

Dark mode and emptying the Trash ask for Automation access, keyboard cleaning for Accessibility access, each on first use.

## Cleanup

- **Caches** (npm, Bun, Cargo, Go, Homebrew, Xcode and others) are deleted permanently; the tools recreate them.
- **Projects** (`node_modules`, `target`, `.next`, `dist`, `.venv`, `Pods`) go to the Trash, and only from folders you add. A filter shows those untouched for 90 days.
- **Docker** build cache, unused images and stopped containers are removed through the local engine. Volumes are never touched.

When free space drops below a limit you choose, a notification says how much can be cleaned. It needs Tamarind to be running, so Settings can also open it at login.

Every item is checked against a safety policy when planned and again right before it is cleaned.
A log is kept in `~/Library/Application Support/Tamarind/history.jsonl`.

## Development

Requires macOS 14 and Xcode 27.

```bash
swift test
open App/Tamarind.xcodeproj
```

`swift run tamarind-scan --plan --projects ~/code` prints the plan without a way to run it.
Debug builds of the app use the folder in `TAMARIND_HOME` instead of your home, for trying a cleanup safely.

## Release

Once, create the key that updates are verified with, put the printed public key in `App/Config/Tamarind.xcconfig`, and back up the private key:

```bash
generate_keys --account tamarind-updates
```

`generate_keys` is in Sparkle's `bin` folder. Without the private key, no further updates can be released.

For every release, raise both versions in `App/Config/Tamarind.xcconfig`, then build it and publish `build/release/VERSION` as the GitHub release `vVERSION`:

```bash
scripts/release.sh
```

This signs with an Apple Development certificate. With a Developer ID certificate and a saved notary profile, `NOTARY_PROFILE=tamarind scripts/release.sh` also notarizes.

## License

[MIT](LICENSE)
