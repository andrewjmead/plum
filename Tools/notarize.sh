#!/bin/bash
# Sends a zip or disk image to Apple's notary service and waits for the verdict. The build
# workflow runs it for Plum.app and again for Plum.dmg.
#
#   Tools/notarize.sh <file>
#
# Needs an App Store Connect team API key in APPLE_API_KEY_PATH (the .p8 file),
# APPLE_API_KEY_ID, and APPLE_API_ISSUER_ID.
set -euo pipefail

file="$1"
key=(--key "$APPLE_API_KEY_PATH" --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER_ID")

result=$(xcrun notarytool submit "$file" "${key[@]}" --wait --output-format json)
echo "$result"

# notarytool exits with 0 for a submission Apple rejected, so the verdict is read from its answer.
status=$(plutil -extract status raw -o - - <<<"$result")
if [[ "$status" != "Accepted" ]]; then
    # Apple's log names each file it objected to and why.
    id=$(plutil -extract id raw -o - - <<<"$result")
    xcrun notarytool log "$id" "${key[@]}" || true
    echo "::error::Apple did not notarize $file (status: $status)."
    exit 1
fi
