#!/bin/bash
set -euo pipefail
set +x
cd "$CI_PRIMARY_REPOSITORY_PATH/ios"
source scripts/testflight/server-settings.sh
configure_sandbox_server "${CI_XCODE_SCHEME:-}"
brew install xcodegen
generate_server_project
