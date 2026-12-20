#!/bin/bash
set -euo pipefail

scripts="$(cd "$(dirname "$0")" && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

swiftc -swift-version 6 -target "$(uname -m)-apple-macosx15.0" \
    "$scripts/../MergeOrbit/CloudSave.swift" \
    "$scripts/tests/cloud_save_lifecycle/Lifecycle.swift" \
    -o "$scratch/cloud-save-lifecycle"
"$scratch/cloud-save-lifecycle"
