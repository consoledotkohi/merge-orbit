#!/bin/bash
set -euo pipefail
set +x

root=$(cd "$(dirname "$0")" && pwd -P)
umask 077
out=${TESTFLIGHT_OUTPUT:-"$HOME/Library/Developer/MergeOrbit/TestFlight"}
mode=${1:-}
build=${BUILD_NUMBER:-2}
team=57YRTNAYVV
scheme=${SCHEME:-MergeOrbit}
case "$scheme" in
    MergeOrbit) bundle=com.mergeorbit.app; display="Merge Orbit" ;;
    MergeOrbitSandbox) bundle=com.mergeorbit.app.sandbox; display="Merge Orbit Sandbox" ;;
    *) echo "Unsupported scheme" >&2; exit 2 ;;
esac
version=1.0.0

fail() { printf '%s\n' "$*" >&2; exit 1; }
require_value() { [[ "$1" == "$2" ]] || fail "Unexpected $3"; }
plist() { /usr/libexec/PlistBuddy -c "Print :$2" "$1"; }

[[ "$build" =~ ^[1-9][0-9]*$ ]] || fail 'BUILD_NUMBER must be a positive integer.'
case "$mode" in
    preflight|unsigned|inspect|archive|export) ;;
    *) fail 'Usage: testflight.sh {preflight|unsigned|inspect|archive} IOS_SOURCE_DIR | testflight.sh export ARCHIVE_PATH' ;;
esac
[[ $# == 2 ]] || fail 'Supply exactly one iOS source directory or archive path.'

source "$root/server-settings.sh"
configure_sandbox_server "$scheme"
mkdir -p "$out"
out=$(cd "$out" && pwd -P)

# Xcode can include build settings in diagnostics.
run_build() {
    if [[ -z $sandbox_server_url ]]; then
        xcodebuild "$@"
    else
        xcodebuild "$@" >/dev/null 2>&1 || fail 'Xcode build or export failed.'
    fi
}

lint_manifest() {
    plutil -lint "$1"
    require_value "$(plist "$1" NSPrivacyTracking)" false 'privacy tracking declaration'
    plist "$1" NSPrivacyAccessedAPITypes >/dev/null
    plist "$1" NSPrivacyCollectedDataTypes >/dev/null
}

inspect_archive() {
    local archive=$1
    local app="$archive/Products/Applications/${scheme}.app"
    local info="$app/Info.plist"
    local executable dsym platform
    executable="$app/$(plist "$info" CFBundleExecutable)"
    dsym="$archive/dSYMs/${scheme}.app.dSYM"
    require_value "$(plist "$info" CFBundleDisplayName)" "$display" 'archive display name'
    require_value "$(plist "$info" CFBundleIdentifier)" "$bundle" 'archive bundle ID'
    require_value "$(plist "$info" CFBundleShortVersionString)" "$version" 'archive version'
    require_value "$(plist "$info" CFBundleVersion)" "$build" 'archive build number'
    plutil -extract MergeOrbitServerURL raw -expect string -n -o - "$info" 2>/dev/null |
        cmp -s - <(printf '%s' "$sandbox_server_url") || fail 'Unexpected archive external server'
    require_value "$(plist "$info" CFBundleSupportedPlatforms:0)" iPhoneOS 'archive platform'
    plist "$info" CFBundleIcons:CFBundlePrimaryIcon >/dev/null
    [[ -z "$(find "$app" -name LocalServer.plist -print -quit)" ]] || fail 'Archive contains LocalServer.plist.'
    lint_manifest "$app/PrivacyInfo.xcprivacy"
    require_value "$(xcrun lipo -archs "$executable")" arm64 'archive architectures'
    platform=$(xcrun vtool -show-build "$executable" | awk '$1 == "platform" {print $2}')
    require_value "$platform" IOS 'Mach-O platform'
    local binary_uuid dsym_uuid
    binary_uuid=$(xcrun dwarfdump --uuid "$executable" | awk '{print $2, $3}')
    dsym_uuid=$(xcrun dwarfdump --uuid "$dsym" | awk '{print $2, $3}')
    [[ -n "$binary_uuid" ]] || fail 'App UUID missing.'
    require_value "$dsym_uuid" "$binary_uuid" 'dSYM UUID and architecture'
    for chapter in {1..7}; do
        for arrangement in full village; do
            [[ -s "$app/BGM_ch${chapter}_${arrangement}.m4a" ]] || fail 'Missing music resource.'
        done
    done
    if [[ "$mode" == unsigned || "$mode" == inspect ]]; then return; fi
    codesign --verify --deep --strict "$app"
    local signature signed_team
    signature=$(codesign -dv "$app" 2>&1)
    signed_team=$(printf '%s\n' "$signature" | sed -n 's/^TeamIdentifier=//p')
    require_value "$signed_team" "$team" 'archive signing team'
}

if [[ "$mode" == inspect ]]; then
    inspect_archive "$2"
    echo "Archive contents verified (signature not checked)."
    exit
fi

if [[ "$mode" == export ]]; then
    archive=$(cd "$2" && pwd -P)
    inspect_archive "$archive"
    export_run=$(mktemp -d "$out/export.XXXXXXXX")
    options=$(mktemp "$out/export-options.XXXXXXXX")
    trap 'rm -f "$options"' EXIT
    cp "$root/ExportOptions.plist" "$options"
    /usr/libexec/PlistBuddy -c "Add :teamID string $team" "$options"
    run_build -exportArchive -archivePath "$archive" -exportPath "$export_run/Export" \
        -exportOptionsPlist "$options"
    compgen -G "$export_run/Export/*.ipa" >/dev/null || fail 'Exported IPA missing.'
    printf 'Local export %s\n' "$export_run/Export"
    exit
fi

source_dir=$(cd "$2" && pwd -P)
[[ -f "$source_dir/project.yml" && -f "$source_dir/Packages/MergeOrbitCore/Package.swift" ]] ||
    fail 'Supply an iOS directory with project.yml and the local MergeOrbitCore package.'
stage=$(mktemp -d "$out/stage.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/ios"
rsync -r --exclude='.*' --exclude='LocalServer.plist' \
    "$source_dir/MergeOrbit" "$source_dir/Packages" "$stage/ios/"
cp "$source_dir/project.yml" "$stage/ios/project.yml"
export TMPDIR="$stage/tmp/"
mkdir -p "$TMPDIR"
cd "$stage/ios"

plutil -lint MergeOrbit/Info.plist "$root/ExportOptions.plist"
lint_manifest MergeOrbit/PrivacyInfo.xcprivacy
require_value "$(plist MergeOrbit/Info.plist MergeOrbitServerURL)" '$(MERGE_ORBIT_SERVER_URL)' 'server build setting reference'
plist MergeOrbit/Info.plist NSLocalNetworkUsageDescription >/dev/null
[[ -z "$(find MergeOrbit -name LocalServer.plist -print -quit)" ]] || fail 'Staged sources contain LocalServer.plist.'
icons=MergeOrbit/Assets.xcassets/AppIcon.appiconset
icon_name=$(plutil -extract images.0.filename raw -o - "$icons/Contents.json")
require_value "$(plutil -extract images.0.size raw -o - "$icons/Contents.json")" 1024x1024 'icon catalog size'
icon=$(sips -g format -g pixelWidth -g pixelHeight -g hasAlpha "$icons/$icon_name")
for item in 'format: png' 'pixelWidth: 1024' 'pixelHeight: 1024' 'hasAlpha: no'; do
    printf '%s\n' "$icon" | grep -Fxq "  $item" || fail "AppIcon check failed ($item)."
done

generate_server_project --quiet
args=(-project MergeOrbit.xcodeproj -scheme "$scheme" -configuration Release -jobs 2
      -destination 'generic/platform=iOS' -sdk iphoneos -derivedDataPath "$stage/DerivedData"
      -clonedSourcePackagesDirPath "$stage/SourcePackages" -disableAutomaticPackageResolution
      "CURRENT_PROJECT_VERSION=$build")

signing_args=("DEVELOPMENT_TEAM=$team")
if [[ "$mode" == preflight || "$mode" == unsigned ]]; then
    signing_args=(CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO)
fi
settings=$(xcodebuild "${args[@]}" "${signing_args[@]}" -showBuildSettings 2>/dev/null) ||
    fail 'Could not read Xcode build settings.'
setting() {
    printf '%s\n' "$settings" | awk -v key="$1" '
        $1 == key && $2 == "=" {
            sub(/^[[:blank:]]*[^[:blank:]=]+[[:blank:]]+=[[:blank:]]?/, "")
            print
            matches++
        }
        END { if (matches != 1) exit 1 }
    '
}
resolved_server=$(setting MERGE_ORBIT_SERVER_URL) || fail 'Missing or ambiguous server build setting'
require_value "$resolved_server" "$sandbox_server_url" 'external server build setting'

if [[ "$mode" == preflight ]]; then
    require_value "$(setting DEVELOPMENT_TEAM)" "$team" 'development team'
    require_value "$(setting INFOPLIST_KEY_CFBundleDisplayName)" "$display" 'display name'
    require_value "$(setting PRODUCT_BUNDLE_IDENTIFIER)" "$bundle" 'bundle ID'
    require_value "$(setting MARKETING_VERSION)" "$version" 'marketing version'
    require_value "$(setting CURRENT_PROJECT_VERSION)" "$build" 'build number'
    require_value "$(setting DEBUG_INFORMATION_FORMAT)" dwarf-with-dsym 'dSYM format'
    require_value "$(setting CODE_SIGN_STYLE)" Automatic 'signing style'
    require_value "$(setting CODE_SIGNING_ALLOWED)" NO 'preflight signing'
    require_value "$(setting PLATFORM_NAME)" iphoneos 'device SDK'
    require_value "$(setting ARCHS)" arm64 'device architectures'
    require_value "$(setting ASSETCATALOG_COMPILER_APPICON_NAME)" AppIcon 'app icon set'
    printf 'Unsigned settings and resources verified for %s %s (%s).\n' "$bundle" "$version" "$build"
    exit
fi

archive_run=$(mktemp -d "$out/archive.XXXXXXXX")
archive="$archive_run/${scheme}.xcarchive"
if [[ "$mode" == unsigned ]]; then
    run_build "${args[@]}" "${signing_args[@]}" -archivePath "$archive" archive
    inspect_archive "$archive"
    printf 'Verified unsigned archive %s\n' "$archive"
    exit
fi
run_build "${args[@]}" "${signing_args[@]}" -archivePath "$archive" archive
inspect_archive "$archive"
printf 'Verified signed archive %s\n' "$archive"
