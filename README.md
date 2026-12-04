# Tessera

A grid window manager for modern Macs. Press a hot key, drag across a grid, and the
focused window snaps to that part of the screen. Or skip the grid and use your own
keyboard shortcuts for the placements you use every day.

- **Grid overlay** — ⌘↓ opens a translucent panel over the focused window's display.
  Drag across cells to place the window; a live preview shows where it will land.
  Change the grid size (1–16 × 1–16) right from the panel.
- **Shortcuts** — save as many placements as you like, each on its own grid, each with an
  optional global hot key. They show in the overlay and the menu bar too.
- **Window gaps** — optional spacing between windows and around the screen edges.
- **Multiple displays** — windows are placed on the display they're on; repeat a shortcut to
  move the window to the next display.
- **Divvy import** — brings over your Divvy shortcuts and grid hot key.
- **Menu bar app** — no Dock icon; opens at login if you want it to.

Requires macOS 14 or later on Apple silicon.

## Install

Download the latest `Tessera-<version>-arm64.dmg` from
[Releases](https://github.com/nathancoleman/tessera/releases), open it and drag Tessera
to Applications. On first launch, allow Tessera in
**System Settings → Privacy & Security → Accessibility**; it needs that to move other
apps' windows.

## Default shortcuts

On first launch Tessera imports your shortcuts and grid hot key from Divvy if it finds
them (also available later under **Settings → Shortcuts → More → Import from Divvy**).
Otherwise it starts with these, on a 6×6 grid:

| Placement   | Hot key |
| ----------- | ------- |
| Show grid   | ⌘↓      |
| Full Screen | ⌘↑      |
| Left        | ⌘←      |
| Right       | ⌘→      |
| Center      | ⌘1      |

Press a shortcut again when the window is already in place to send it to the next
display. Edit, reorder or add shortcuts in **Settings → Shortcuts**.

To turn on launch at login from a script:

```sh
open -a Tessera --args --launch-at-login
```

## Build

```sh
make test      # unit tests
make run       # build build/Tessera.app and open it
make dmg       # build/Tessera-<version>-arm64.dmg
```

`scripts/build-app.sh` signs with the team's Developer ID Application certificate when it
is in your keychain, then an Apple Development certificate, then ad-hoc. macOS ties the
Accessibility permission to the signature, so a rebuilt ad-hoc app may need to be
re-allowed.

## Releases

Publishing a GitHub release runs [`.github/workflows/release.yml`](.github/workflows/release.yml):
it tests, builds for Apple silicon, signs with Developer ID (team `QB3VJ55WM8`), notarizes,
staples, and attaches the DMG to the release. It needs these repository secrets:

| Secret | What it is |
| ------ | ---------- |
| `DEVELOPER_ID_CERT_P12_BASE64` | Developer ID Application certificate + private key exported as .p12, base64-encoded |
| `DEVELOPER_ID_CERT_PASSWORD` | The .p12 export password |
| `NOTARY_KEY_P8_BASE64` | App Store Connect API key (.p8), base64-encoded |
| `NOTARY_KEY_ID` | That key's ID |
| `NOTARY_ISSUER_ID` | The issuer ID shown above the keys list |

```sh
base64 -i DeveloperID.p12 | gh secret set DEVELOPER_ID_CERT_P12_BASE64
gh secret set DEVELOPER_ID_CERT_PASSWORD
base64 -i AuthKey_XXXXXXXXXX.p8 | gh secret set NOTARY_KEY_P8_BASE64
gh secret set NOTARY_KEY_ID
gh secret set NOTARY_ISSUER_ID
```

## License

MIT
