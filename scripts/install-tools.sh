#!/bin/sh
# Installs the pinned XcodeGen and SwiftLint into .tools/, for this clone only. A laptop and CI so use the same ones.
# To update one, change its version and checksum here (and swiftlint_version in .swiftlint.yml).
set -eu

XCODEGEN_VERSION=2.49.1
XCODEGEN_SHA256=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
SWIFTLINT_VERSION=0.65.1
SWIFTLINT_SHA256=c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0

cd "$(dirname "$0")/.."
mkdir -p .tools
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# install <name> <version> <sha256> <url>: unpacks the zip into .tools/<name>, unless that version is there already.
install() {
    if [ "$(cat ".tools/$1/.version" 2>/dev/null)" = "$2" ]; then
        return
    fi
    echo "Installing $1 $2"
    curl --fail --silent --show-error --location --retry 3 --output "$work/$1.zip" "$4"
    echo "$3  $work/$1.zip" | shasum -a 256 --check --quiet
    rm -rf ".tools/$1"
    unzip -q "$work/$1.zip" -d ".tools/$1"
    echo "$2" >".tools/$1/.version"
}

install xcodegen "$XCODEGEN_VERSION" "$XCODEGEN_SHA256" \
    "https://github.com/yonaskolb/XcodeGen/releases/download/$XCODEGEN_VERSION/xcodegen.zip"
install swiftlint "$SWIFTLINT_VERSION" "$SWIFTLINT_SHA256" \
    "https://github.com/realm/SwiftLint/releases/download/$SWIFTLINT_VERSION/portable_swiftlint.zip"
touch .tools/installed
