# Plum

A fast, clean, menu-bar-only 7-note scratchpad for macOS — inspired by Tot, rebuilt from scratch in native AppKit + SwiftUI, with an iPhone app in the same repository and iCloud sync between them.

## Highlights

- **Menu Bar Only (No Dock Icon):** Runs purely as a menu bar utility (`LSUIElement = true`) while opening a real, moveable, resizable standalone window — never pinned awkwardly to the menu bar. Double-click the window's top or bottom edge to hide it.
- **Two Global Keyboard Shortcuts (Customizable in Settings):**
  - **Bring to Front / Send to Back:** `⌃⌥Space` (default) — pops Plum to the front on your active Space, or hides it and returns focus straight back to your previous app.
  - **Float Mode (Always on Top):** `⌃⌥F` (default, plus `⌘⇧F` when focused) — keeps Plum above all other windows, or lets it go back among them.
- **Optional Corner Mode (off by default):** Plum rests in a corner of the screen with an even 10pt margin, like a Picture in Picture window. Drag it by the top or bottom edge and throw it toward another corner, and it glides there. Throw it off the screen past the corner it is resting in and it hides, ready to come back in that corner. Turn it on in Settings, the `…` menu, or the menu bar icon's right-click menu. Two more global shortcuts, **Rotate Clockwise** and **Rotate Counterclockwise**, move it to the next corner from any app while it is on top (focused, or showing with Float Mode on). They have no default keys: record your own under Settings → Global Shortcuts.
- **Liquid Glass, Chromeless UI:**
  - Full-bleed translucent tinted glass window relying on macOS system window radii and blur — no header bar, no footer clutter, and no awkward left-side close button.
  - Centered 40pt floating Liquid Glass bottom dock with 7 flat colored dots (solid dot for notes with content, hollow ring for empty notes, concentric raised glass droplet around the active dot).
  - Aligned 40×40 circular bottom-right `…` glass button housing **First Empty Note**, **Clear Current Note**, **Copy Current Note**, **Float Mode**, **Corner Mode**, **Settings…**, and **Close** in a native macOS menu. The menu bar icon's right-click menu is laid out the same way, with **Toggle Plum** in place of the note actions and **Quit Plum** in place of Close.
  - **Interface Size** in Settings draws the dock and the `…` button at Normal size or a slightly smaller Small.
  - Soft top and bottom scroll fades and full Light & Dark Mode support across all 7 curated color palettes.
- **Instant Note Switching:** All 7 native `NSTextView` editors stay pre-warmed in memory — switching via dots or `⌘1`–`⌘7` is instantaneous and preserves cursor position, scroll offset, and per-note undo history.
- **Rich Text Tinted to Each Note:** `⌘⇧H` headings tint in the active note's accent color and adapt live to Light/Dark mode and font preferences. **Tint Headings** (on by default) and **Tint Bold Text** (off by default) in Settings choose which of the two take the color. Text copied from one note pastes into another with every style intact, and into other apps with its styles but none of the note's colors. Includes smart paste and optional smart lists: `- ` or `* ` becomes `• `, and a line that starts with `1. ` begins a numbered list that Return continues.
- **An iPhone App That Mirrors the Mac App:** The `PlumiOS` target has the same seven notes, dock, `…` menu, styles, smart lists, and settings, with a format bar above the keyboard in place of keyboard shortcuts (Heading, Bold, List, Link, Undo, and Redo; hold List to choose between a numbered and a bulleted list) and sideways swipes between notes. It is not distributed yet; build it from Xcode. The data models, color palettes, rich-text storage, local persistence, and Apple `CKSyncEngine` sync live in the Swift package `Packages/PlumCore`, and the editor styling and bottom bar in `PlumShared`, which both apps compile.

---

## Install and Update

Download **[Plum.dmg](https://github.com/andrewjmead/plum/releases/latest/download/Plum.dmg)**, open it, and drag `Plum.app` to Applications. Plum is signed with an Apple Developer ID and notarized by Apple, so macOS opens it without a Gatekeeper warning.

Once installed, Plum updates itself with [Sparkle](https://sparkle-project.org). Each time its window opens, and at most once every five minutes, it quietly looks for a newer version. When there is one, **Install Update…** appears in the `…` menu and the menu bar icon's right-click menu, and opens Sparkle's update window, which downloads it, installs it, and relaunches Plum. **Settings → Updates → Check for Updates…** looks right away.

Plum's version is a single number that counts up, such as 31, then 32. Every push to `main` runs the **Build macOS App** GitHub Actions workflow on a Mac runner and publishes the result as a [GitHub release](https://github.com/andrewjmead/plum/releases) tagged `v<number>`, with three files:

- **`Plum.dmg`**, the download above.
- **`Plum-macOS.zip`**, the same app as the archive Sparkle installs updates from.
- **`appcast.xml`**, the update feed Plum reads from the newest release. Plum installs only updates signed with the EdDSA key whose public half is `SUPublicEDKey` in `Info.plist`.

The workflow reads its signing material from repository secrets:

| Secret | What it holds |
| --- | --- |
| `DEVELOPER_ID_P12_BASE64` | A Developer ID Application certificate with its private key, exported as a `.p12` file and base64-encoded |
| `DEVELOPER_ID_P12_PASSWORD` | The password of that `.p12` file |
| `APPLE_API_KEY_ID`, `APPLE_API_ISSUER_ID`, `APPLE_API_PRIVATE_KEY` | An App Store Connect team API key, for Apple's notary service: its key ID, its issuer ID, and the contents of its `.p8` file |
| `SPARKLE_PRIVATE_KEY` | The private half of the EdDSA key that signs updates |
| `DEVELOPER_ID_PROFILE_BASE64` | Optional. A Developer ID provisioning profile for `com.grabplum.app` with iCloud (CloudKit) and Push Notifications, base64-encoded. With it, the release syncs with iCloud; without it, the release keeps its notes on the Mac |

Pull requests cannot read these secrets, so their builds are ad-hoc signed and are not published.

---

## Building Locally in Xcode

1. Install [XcodeGen](https://github.com/yonaskolb/XcodeGen) if you don't already have it:
   ```bash
   brew install xcodegen
   ```
2. Generate and open the Xcode project:
   ```bash
   xcodegen generate
   open Plum.xcodeproj
   ```
3. Choose the **Plum** scheme for the Mac app or **PlumiOS** for the iPhone app, and press **⌘R** to build and run.

Plum was first named Pip. The first time Plum runs on a Mac that had Pip, it copies Pip's notes (`~/Library/Application Support/Pip`) and settings (`com.pipnotes.app`) into its own, and leaves Pip's files as they are. JSON backups exported from Pip still import.

### iCloud Sync

Plum always keeps its notes on the device (`~/Library/Application Support/Plum/notes.json` on a Mac). A copy of Plum that is signed for iCloud also syncs the 7 notes through the private database of the signed-in iCloud account, as the records `plum-note-0` to `plum-note-6` in the zone `PlumNotesZone` of the container `iCloud.com.grabplum.app`. When two devices changed the same note, the later edit wins. Plum does not wait for iCloud's own schedule: it uploads a note about a second after you stop typing and again as the notes leave the screen, and while the notes are on screen it asks iCloud for changes every 10 seconds. **Settings → Sync & Data** shows whether sync is on, when iCloud last answered, or what went wrong.

- **Mac releases** sync when the build workflow has the `DEVELOPER_ID_PROFILE_BASE64` secret. It embeds that profile in `Plum.app` and signs with `PlumApp/Resources/Plum.entitlements`, after `Tools/icloud-entitlements.sh` has checked that the profile allows them.
- **The iPhone app** (the `PlumiOS` target) is signed with `PlumiOS/Resources/Plum.entitlements`.
- **A build you run from Xcode without a team**, or any ad-hoc signed Mac build, has no iCloud entitlement and keeps its notes on the device.

The container's schema is `Tools/cloudkit-schema.ckdb`. Released builds use the container's Production environment, which accepts the record type `PlumNote` only once that schema has been imported into Development and deployed to Production in [CloudKit Console](https://icloud.developer.apple.com).

---

## Keyboard Shortcuts

| Action | Shortcut |
| --- | --- |
| Bring to Front / Send to Back (Global) | `⌃⌥Space` *(customizable)* |
| Toggle Float Mode (Global) | `⌃⌥F` *(customizable)* / `⌘⇧F` |
| Rotate Clockwise / Counterclockwise in Corner Mode (Global) | none *(record your own in Settings)* |
| Switch to Note 1–7 | `⌘1` – `⌘7` |
| Previous / Next Note | `⌘⇧[` / `⌘⇧]` (or `⌃⇧Tab` / `⌃Tab`) |
| First Empty Note (shakes the window when all 7 are used) | `⌘N` |
| Clear Current Note (undo with `⌘Z`) | `⌘⇧N` |
| Copy Current Note | `⌘⇧C` |
| Bold | `⌘B` |
| Italic / Underline | `⌘I` / `⌘U` |
| Heading / Strikethrough / Inline Code | `⌘⇧H` / `⌘⇧X` / `⌘⇧K` |
| Add or Edit Link | `⌘K` |
| Paste Plain Text | `⌘⇧V` |
| Hide Window | `⌘W` (or double-click the window's top or bottom edge) |
| Settings | `⌘,` |

Every shortcut listed in Settings can be changed, reset, or removed. To remove one, hover its field and click the ×, or click the field and press Delete.

## License

Plum is released under the [MIT License](LICENSE).
