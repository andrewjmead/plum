#!/bin/bash
# Installs Plum, or updates it to the newest build published from main, and opens it.
#
#   curl -fsSL https://raw.githubusercontent.com/andrewjmead/plum/main/Tools/update.sh | bash
#
# Does nothing when the newest build is already installed. To reinstall it anyway:
#
#   curl -fsSL https://raw.githubusercontent.com/andrewjmead/plum/main/Tools/update.sh | bash -s -- --force
set -euo pipefail

repo="andrewjmead/plum"
app="/Applications/Plum.app"

force=false
if [[ "${1:-}" == "--force" ]]; then force=true; fi

# Every build of main is a release tagged build-<number>, and that number is the app's
# CFBundleVersion. The "latest release" page redirects to its tag, which gives the number
# without an API call.
latest_url=$(curl -fsSLI -o /dev/null -w '%{url_effective}' "https://github.com/$repo/releases/latest")
latest=${latest_url##*/build-}
if ! [[ "$latest" =~ ^[0-9]+$ ]]; then
    echo "Could not find the newest Plum build (got $latest_url)." >&2
    exit 1
fi

installed=""
if [[ -f "$app/Contents/Info.plist" ]]; then
    installed=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$app/Contents/Info.plist" 2>/dev/null || true)
fi
if [[ "$installed" == "$latest" && "$force" == false ]]; then
    echo "Plum is up to date (build $latest)."
    exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

echo "Downloading Plum build $latest..."
curl -fsSL -o "$work/Plum.zip" "https://github.com/$repo/releases/download/build-$latest/Plum-macOS.zip"
ditto -x -k "$work/Plum.zip" "$work/new"
# A damaged download fails here, before the installed app is touched.
codesign --verify --deep "$work/new/Plum.app"

# Ask Plum to quit, so it saves its notes on the way out, and wait for it to go.
if pgrep -xq Plum; then
    osascript -e 'tell application "Plum" to quit' >/dev/null 2>&1 || true
    for _ in $(seq 1 50); do
        pgrep -xq Plum || break
        sleep 0.2
    done
    pkill -x Plum 2>/dev/null || true
fi

# Swap the apps, putting the old one back if the new one cannot be moved into place.
if [[ -e "$app" ]]; then mv "$app" "$work/old.app"; fi
if ! mv "$work/new/Plum.app" "$app"; then
    if [[ -e "$work/old.app" ]]; then mv "$work/old.app" "$app"; fi
    echo "Could not install Plum to $app." >&2
    exit 1
fi

open "$app"
if [[ "$installed" == "$latest" ]]; then
    echo "Reinstalled Plum build $latest."
elif [[ -n "$installed" ]]; then
    echo "Updated Plum from build $installed to build $latest."
else
    echo "Installed Plum build $latest."
fi
