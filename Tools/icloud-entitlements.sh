#!/bin/bash
# Checks the Developer ID provisioning profile that lets Plum use iCloud, and writes the
# entitlements Plum.app is signed with. The build workflow runs it before signing.
#
#   Tools/icloud-entitlements.sh <profile> <entitlements-output>
#
# macOS refuses to launch an app that claims an entitlement its profile does not allow, so a
# profile that cannot cover Plum's entitlements stops the build here.
set -euo pipefail

profile="$1"
output="$2"
bundle_id="com.grabplum.app"
container="iCloud.com.grabplum.app"

payload=$(mktemp)
trap 'rm -f "$payload"' EXIT
security cms -D -i "$profile" -o "$payload"

value() { /usr/libexec/PlistBuddy -c "Print :$1" "$payload" 2>/dev/null || true; }
fail() {
    echo "::error::The provisioning profile $1. Create a Developer ID profile for $bundle_id with iCloud (CloudKit, $container) and Push Notifications."
    exit 1
}

team=$(value "TeamIdentifier:0")
[[ -n "$team" ]] || fail "names no team"
[[ "$(value ProvisionsAllDevices)" == "true" ]] || fail "is not a Developer ID profile"
[[ "$(value "Entitlements:com.apple.application-identifier")" == "$team.$bundle_id" ]] || fail "is not for $bundle_id"
value "Entitlements:com.apple.developer.icloud-container-identifiers" | grep -qx "[[:space:]]*$container" || fail "does not include the container $container"
[[ -n "$(value "Entitlements:com.apple.developer.icloud-services")" ]] || fail "does not allow CloudKit"
[[ -n "$(value "Entitlements:com.apple.developer.aps-environment")" ]] || fail "does not allow push notifications"

# A profile only covers apps signed with a certificate it was made for.
identities=$(security find-identity -p codesigning)
certificate_count=$(plutil -extract DeveloperCertificates raw -o - "$payload" 2>/dev/null || echo 0)
matches_identity=false
for ((i = 0; i < certificate_count; i++)); do
    sha1=$(plutil -extract "DeveloperCertificates.$i" raw -o - "$payload" | base64 --decode | shasum -a 1 | cut -d' ' -f1 | tr a-f A-F)
    if grep -q "$sha1" <<<"$identities"; then
        matches_identity=true
    fi
done
$matches_identity || fail "was not made for the Developer ID certificate this build signs with"

sed "s/TEAM_ID/$team/g" "$(dirname "$0")/../PlumApp/Resources/Plum.entitlements" > "$output"
plutil -lint "$output"
