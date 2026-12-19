#!/bin/bash
set -euo pipefail
umask 077

if [[ $# != 2 || ! -f "$1" ]]; then
    printf 'Usage: %s <local Spring Boot server jar> <iOS simulator runtime identifier>\n' "$0" >&2
    printf 'Requires Xcode, xcodegen, Python 3, Java and PostgreSQL command-line tools on PATH. Reserve the host for one simulator before running.\n' >&2
    exit 2
fi
jar="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
runtime="$2"
scripts="$(cd "$(dirname "$0")" && pwd)"
repo="$(git -C "$scripts" rev-parse --show-toplevel)"
fixtures="$scripts/tests/cloud_save_conflict"
qa="$(mktemp -d /tmp/mergeorbit-cloud-save.XXXXXXXX)"
device=
proxy_pid=
backend_pid=
database_started=
cleanup() {
    if [[ -n "$device" ]]; then
        xcrun simctl shutdown "$device" >/dev/null 2>&1 || true
        xcrun simctl delete "$device" >/dev/null || printf 'Remove temporary simulator %s\n' "$device" >&2
    fi
    if [[ -n "$proxy_pid" ]]; then
        kill "$proxy_pid" 2>/dev/null || true
        wait "$proxy_pid" 2>/dev/null || true
    fi
    if [[ -n "$backend_pid" ]]; then
        kill "$backend_pid" 2>/dev/null || true
        wait "$backend_pid" 2>/dev/null || true
    fi
    if [[ -n "$database_started" ]]; then
        pg_ctl -D "$qa/pg" -m fast -w stop >/dev/null
    fi
    rm -rf "$qa/pg"
}
trap cleanup EXIT
trap 'exit 130' INT TERM
printf 'Private temporary build and test directory: %s\n' "$qa"
if lsof -nP -iTCP:18780-18782 -sTCP:LISTEN >/dev/null; then
    printf 'Test ports 18780–18782 must be available.\n' >&2
    exit 1
fi

git -C "$repo" archive HEAD ios | tar -xf - -C "$qa"
cp "$repo"/ios/MergeOrbit/{AccountConnectionSection,CloudSave}.swift "$qa/ios/MergeOrbit/"
mkdir "$qa/ios/ConflictUITests"
cp "$fixtures/ConflictUITests.swift" "$qa/ios/ConflictUITests/"
cp "$fixtures/FixtureApp.swift" "$qa/ios/MergeOrbit/MergeOrbitApp.swift"
python3 - "$qa/ios/MergeOrbit" <<'PY'
from pathlib import Path
import sys

source = Path(sys.argv[1])
client = source / "CloudSave.swift"
client.write_text(client.read_text().replace("127.0.0.1:18080", "127.0.0.1:18781"))
section = source / "AccountConnectionSection.swift"
action = '            Button("덮어쓰기", role: .destructive) { '
text = section.read_text()
assert text.count(action) == 1
# Force dismissal before the action even if a runtime delivers events in the other order.
section.write_text(text.replace(action, action.rstrip() + "\n                binding(for: .overwrite).wrappedValue = false\n                "))
PY
cat >> "$qa/ios/project.yml" <<'YAML'
  ConflictUITests:
    type: bundle.ui-testing
    platform: iOS
    sources: [ConflictUITests]
    dependencies:
      - target: MergeOrbit
    settings:
      GENERATE_INFOPLIST_FILE: YES
schemes:
  MergeOrbit:
    build:
      targets:
        MergeOrbit: all
        ConflictUITests: [test]
    test:
      targets:
        - ConflictUITests
YAML
(
    cd "$qa/ios"
    xcodegen
    xcodebuild -project MergeOrbit.xcodeproj -scheme MergeOrbit -sdk iphonesimulator \
        -destination 'generic/platform=iOS Simulator' -derivedDataPath "$qa/dd" \
        -jobs 2 "ARCHS=$(uname -m)" build-for-testing CODE_SIGN_IDENTITY=-
) > "$qa/build.log" 2>&1

xcrun simctl list devices booted -j | python3 -c 'import json, sys; sys.exit(any(json.load(sys.stdin)["devices"].values()))'
initdb -D "$qa/pg" -U orbitqa -A trust --no-locale > "$qa/pg-init.log" 2>&1
pg_ctl -D "$qa/pg" -l "$qa/pg.log" -o "-h 127.0.0.1 -p 18782 -k $qa" -w start >/dev/null
database_started=yes
createdb -h 127.0.0.1 -p 18782 -U orbitqa orbitqa
java -XX:ActiveProcessorCount=2 -jar "$jar" \
    --spring.config.location=classpath:/application.yml \
    --spring.datasource.url=jdbc:postgresql://127.0.0.1:18782/orbitqa \
    --spring.datasource.username=orbitqa --spring.datasource.password= \
    --merge-orbit.account-proxy-token= --server.address=127.0.0.1 --server.port=18780 \
    > "$qa/backend.log" 2>&1 &
backend_pid=$!
for _ in {1..40}; do
    status=$(curl --noproxy '*' -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18780/api/v1/save || true)
    [[ "$status" != 401 ]] || break
    kill -0 "$backend_pid"
    sleep 1
done
[[ "$status" == 401 ]]
python3 -B "$fixtures/proxy.py" > "$qa/proxy.log" 2>&1 &
proxy_pid=$!
for _ in {1..10}; do
    status=$(curl --noproxy '*' -s -o /dev/null -w '%{http_code}' http://127.0.0.1:18781/qa/ready || true)
    [[ "$status" != 204 ]] || break
    kill -0 "$proxy_pid"
    sleep 1
done
[[ "$status" == 204 ]]

runfile=$(find "$qa/dd/Build/Products" -name '*.xctestrun' -print -quit)
python3 - "$runfile" <<'PY'
import plistlib
import sys

path = sys.argv[1]
with open(path, "rb") as stream:
    config = plistlib.load(stream)
targets = config.get("TestConfigurations")
if targets is None:
    targets = [{"TestTargets": [item for name, item in config.items() if not name.startswith("__")]}]
for plan in targets:
    for target in plan["TestTargets"]:
        target["CommandLineArguments"] = [
            "-DisableDiagnosticScreenshots", "YES", "-DisableDiagnosticScreenRecordings", "YES",
        ]
        target["SystemAttachmentLifetime"] = "keepNever"
with open(path, "wb") as stream:
    plistlib.dump(config, stream)
PY
device=$(xcrun simctl create "MergeOrbit Cloud Save QA" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max "$runtime")
xcrun simctl boot "$device"
xcrun simctl bootstatus "$device" > "$qa/boot.log" 2>&1
xcodebuild test-without-building -xctestrun "$runfile" -destination "id=$device" \
    -parallel-testing-enabled NO -jobs 2 -resultBundlePath "$qa/run.xcresult" > "$qa/ui.log" 2>&1
awk '/^QA_PASS /' "$qa/ui.log"
