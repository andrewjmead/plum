# Plum

A fast, clean, menu-bar-only 7-note scratchpad for macOS — inspired by Tot, rebuilt from scratch in native AppKit + SwiftUI with an iOS-ready CloudKit sync core.

## Highlights

- **Menu Bar Only (No Dock Icon):** Runs purely as a menu bar utility (`LSUIElement = true`) while opening a real, moveable, resizable standalone window — never pinned awkwardly to the menu bar.
- **Two Global Keyboard Shortcuts (Customizable in Settings):**
  - **Bring to Front / Send to Back:** `⌃⌥Space` (default) — pops Plum to the front on your active Space, or hides it and returns focus straight back to your previous app.
  - **Float / Unfloat (Always on Top):** `⌃⌥F` (default, plus `⌘⇧F` when focused) — instantly pins or unpins Plum above all other windows.
- **Optional Corner Mode (off by default):** Plum rests in a corner of the screen with an even 10pt margin, like a Picture in Picture window. Drag it by the top or bottom edge and throw it toward another corner, and it glides there.
- **Liquid Glass, Chromeless UI:**
  - Full-bleed translucent tinted glass window relying on macOS system window radii and blur — no header bar, no footer clutter, and no awkward left-side close button.
  - Centered 40pt floating Liquid Glass bottom dock with 7 flat colored dots (solid dot for notes with content, hollow ring for empty notes, concentric raised glass droplet around the active dot).
  - Aligned 40×40 circular bottom-right `…` glass button housing **First Empty Note**, **Clear Text**, **Copy Text**, **Float Window**, **Settings…**, and **Close** in a native macOS menu.
  - Soft top and bottom scroll fades and full Light & Dark Mode support across all 7 curated color palettes.
- **Instant Note Switching:** All 7 native `NSTextView` editors stay pre-warmed in memory — switching via dots or `⌘1`–`⌘7` is instantaneous and preserves cursor position, scroll offset, and per-note undo history.
- **Rich Text Tinted to Each Note:** `⌘B` bold and `⌘⇧H` headings automatically tint in the active note's accent color and adapt live to Light/Dark mode and font preferences. Includes smart paste and optional smart lists: `- ` or `* ` becomes `• `, and a line that starts with `1. ` begins a numbered list that Return continues.
- **Ready for Your Future iOS App:** All data models, color palettes, semantic rich-text storage, atomic local persistence, and Apple `CKSyncEngine` CloudKit sync live in the shared cross-platform Swift Package `Packages/PlumCore` (macOS 14+ & iOS 17+).

---

## Install and Update

One command installs Plum, or updates it to the newest build, and opens it:

```sh
curl -fsSL https://raw.githubusercontent.com/andrewjmead/plum/main/Tools/update.sh | bash
```

It downloads the newest build, quits Plum if it is running, replaces `/Applications/Plum.app`, and opens it again. When the newest build is already installed it says so and changes nothing. A build downloaded this way is not quarantined, so macOS opens it without a Gatekeeper prompt.

Once installed, Plum updates itself with [Sparkle](https://sparkle-project.org). Each time its window opens, and at most once every five minutes, it quietly looks for a newer build. When there is one, **Install Update…** appears in the `…` menu and opens Sparkle's update window, which downloads the build, installs it, and relaunches Plum. **Settings → Updates → Check for Updates…** looks right away.

Every push to `main` runs the **Build macOS App** GitHub Actions workflow on a Mac runner and publishes the result as a [GitHub release](https://github.com/andrewjmead/plum/releases) tagged `build-<number>`, with three files:

- **`Plum.dmg`** (drag `Plum.app` to Applications)
- **`Plum-macOS.zip`**
- **`appcast.xml`**, the update feed Plum reads from the newest release. The workflow signs it with the `SPARKLE_PRIVATE_KEY` repository secret, an EdDSA key whose public half is `SUPublicEDKey` in `Info.plist`. Plum installs only updates signed with that key.

> **Downloading in a Browser (Ad-Hoc Signed Build):** Builds are ad-hoc signed rather than Apple-notarized, so macOS Gatekeeper blocks a copy downloaded in a browser the first time it is opened. Right-click `Plum.app` → **Open** (or run `xattr -dr com.apple.quarantine /Applications/Plum.app`), then launch normally.

---

## Building Locally in Xcode (and Enabling iCloud Sync)

1. Install [XcodeGen](https://github.com/yonaskolb/XcodeGen) if you don't already have it:
   ```bash
   brew install xcodegen
   ```
2. Generate and open the Xcode project:
   ```bash
   xcodegen generate
   open Plum.xcodeproj
   ```
3. Press **⌘R** to build and run.

### Enabling iCloud Sync (Mac ↔ Future iOS App)

Out of the box, Plum detects whether iCloud entitlements are present and safely runs in **Local-First Mode** (`~/Library/Application Support/Plum/notes.json`) so ad-hoc builds work immediately without crashing.

Plum was first named Pip. The first time Plum runs on a Mac that had Pip, it copies Pip's notes (`~/Library/Application Support/Pip`) and settings (`com.pipnotes.app`) into its own, and leaves Pip's files as they are. JSON backups exported from Pip still import.

To turn on live **iCloud / CloudKit** sync across your Mac and future iOS app:
1. Open `Plum.xcodeproj` → select the **Plum** target → **Signing & Capabilities**.
2. Choose your **Apple Developer Team** and set a unique **Bundle Identifier** (e.g., `com.yourname.plum`).
3. Click **+ Capability → iCloud**, check **CloudKit**, and select/create a container (e.g., `iCloud.com.yourname.plum`). *(A reference entitlements template is included at `PlumApp/Resources/Plum-iCloud.entitlements`.)*
4. Build & run — `PlumCore`'s `CloudKitNoteSyncEngine` automatically detects the CloudKit entitlement and starts syncing all 7 fixed notes (`plum-note-0` through `plum-note-6`) in the private `PlumNotesZone`.

When you build the companion iOS app later, add `Packages/PlumCore` as a local Swift Package dependency and point the iOS target to the exact same iCloud container ID — syncing works automatically with zero schema changes.

---

## Keyboard Shortcuts

| Action | Shortcut |
| --- | --- |
| Bring to Front / Send to Back (Global) | `⌃⌥Space` *(customizable)* |
| Toggle Float Window (Global) | `⌃⌥F` *(customizable)* / `⌘⇧F` |
| Switch to Note 1–7 | `⌘1` – `⌘7` |
| Previous / Next Note | `⌘⇧[` / `⌘⇧]` (or `⌃⇧Tab` / `⌃Tab`) |
| First Empty Note (shakes the window when all 7 are used) | `⌘N` |
| Clear Text (undo with `⌘Z`) | `⌘⇧N` |
| Copy Text (the whole note) | `⌘⇧C` |
| Bold (Accent Tinted) | `⌘B` |
| Italic / Underline | `⌘I` / `⌘U` |
| Heading / Strikethrough / Inline Code | `⌘⇧H` / `⌘⇧X` / `⌘⇧K` |
| Add or Edit Link | `⌘K` |
| Paste Plain Text | `⌘⇧V` |
| Hide Window | `⌘W` |
| Settings | `⌘,` |

## License

Plum is released under the [MIT License](LICENSE).
