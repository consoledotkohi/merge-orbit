#!/bin/bash
set -euo pipefail
[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_ENVIRONMENT:-}" == github-hosted &&
   "${GITHUB_REF:-}" == refs/heads/main && "${GITHUB_EVENT_NAME:-}" == workflow_dispatch ]] || exit 1
: "${TEAM_ID:?}" "${BUILD_NUMBER:?}" "${RUNNER_TEMP:?}" "${DISTRIBUTION_P12:?}" "${P12_PASSWORD:?}" "${APPSTORE_PROFILE:?}"
[[ "$BUILD_NUMBER" =~ ^[1-9][0-9]*$ && "$TEAM_ID" =~ ^[A-Z0-9]{10}$ ]]
umask 077
work=$(mktemp -d "$RUNNER_TEMP/sign.XXXXXXXX")
keychain="$work/signing.keychain-db"
profile_dir="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
installed=""
cleanup() {
    security delete-keychain "$keychain" 2>/dev/null || true
    if [[ -n "$installed" ]]; then rm -f "$installed"; fi
    rm -rf "$work"
}
trap cleanup EXIT
printf '%s' "$APPSTORE_PROFILE" | base64 -D > "$work/app.mobileprovision"
security cms -D -i "$work/app.mobileprovision" > "$work/profile.plist"
PROFILE_UUID=$(python3 - "$work/profile.plist" <<'PY'
import datetime, os, plistlib, sys, uuid
with open(sys.argv[1], "rb") as f:
    profile = plistlib.load(f)
team = os.environ["TEAM_ID"]
entitlements = profile["Entitlements"]
if (profile["TeamIdentifier"] != [team] or
    entitlements["application-identifier"] != team + ".com.mergeorbit.app" or
    entitlements.get("get-task-allow") or profile.get("ProvisionsAllDevices") or
    "ProvisionedDevices" in profile or
    profile["ExpirationDate"] <= datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None)):
    sys.exit("Expected a valid App Store distribution profile for Merge Orbit.")
print(str(uuid.UUID(profile["UUID"])).upper())
PY
)
export PROFILE_UUID
mkdir -p "$profile_dir"
test ! -e "$profile_dir/$PROFILE_UUID.mobileprovision"
installed="$profile_dir/$PROFILE_UUID.mobileprovision"
cp "$work/app.mobileprovision" "$installed"
printf '%s' "$DISTRIBUTION_P12" | base64 -D > "$work/dist.p12"
unset DISTRIBUTION_P12 APPSTORE_PROFILE
password=$(openssl rand -hex 24)
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 3600 "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$work/dist.p12" -k "$keychain" -P "$P12_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security
unset P12_PASSWORD
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
security list-keychains -d user -s "$keychain"
export TESTFLIGHT_OUTPUT="$work"
ios/scripts/testflight/testflight.sh archive ios
ios/scripts/testflight/testflight.sh export "$work"/archive.*/MergeOrbit.xcarchive
cp "$work"/export.*/Export/*.ipa "$RUNNER_TEMP/MergeOrbit.ipa"
