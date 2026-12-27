![Tamarind: clean developer caches, projects and Docker, and control your Mac from the menu bar](docs/banner.png)

**English** | [Türkçe](README-tr.md)

# Tamarind

A macOS app that cleans developer caches, project folders and Docker leftovers, with quick system controls that are also in the menu bar.

There is no signed release to download yet; build it from source as described under [Development](#development).

## Controls

- **Switches:** dark mode, keep awake (with a timer), hide desktop icons, mute
- **Quick modes:** Present, Focus and Keyboard Cleaning, which locks all input until Control + Esc is held for 3 seconds
- **Actions:** screen saver, empty Trash

Dark mode and emptying the Trash ask for Automation access, keyboard cleaning for Accessibility access, each on first use.

## Cleanup

- **Caches** (npm, Bun, Cargo, Go, Homebrew, Xcode and others) are deleted permanently; the tools recreate them.
- **Projects** (`node_modules`, `target`, `.next`, `dist`, `.venv`, `Pods`) go to the Trash, and only from folders you add.
- **Docker** build cache, unused images and stopped containers are removed through the local engine. Volumes are never touched.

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

Once:

1. Create a **Developer ID Application** certificate.
2. Run `xcrun notarytool store-credentials tamarind`.
3. Run Sparkle's `generate_keys`, put the public key in `App/Config/Tamarind.xcconfig`, and back up the private key.

For every release, raise both versions in `App/Config/Tamarind.xcconfig`, then:

```bash
TEAM_ID=ABCDE12345 NOTARY_PROFILE=tamarind scripts/release.sh
```

## License

[MIT](LICENSE)
