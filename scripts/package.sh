#!/usr/bin/env bash
# Builds a Release JunKeys.app, signs it ad-hoc with the hardened runtime and entitlements,
# and zips it to dist/JunKeys-<version>.zip (spec 10).
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(sed -n 's/.*static let version = "\(.*\)".*/\1/p' JunKeysCore/Sources/JunKeysCore/JunKeysCore.swift)
xcodegen generate -q
xcodebuild -project JunKeys.xcodeproj -scheme JunKeys -configuration Release -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build MARKETING_VERSION="$VERSION" build -quiet
APP=build/Build/Products/Release/JunKeys.app
xattr -cr "$APP"
codesign --force --deep --options runtime --entitlements JunKeys/JunKeys.entitlements -s - "$APP"
codesign --verify --deep --strict "$APP"
mkdir -p dist
rm -f "dist/JunKeys-$VERSION.zip"
ditto -c -k --keepParent "$APP" "dist/JunKeys-$VERSION.zip"
echo "dist/JunKeys-$VERSION.zip"
