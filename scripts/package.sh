#!/usr/bin/env bash
# Builds a Release JunStudio.app, signs it ad-hoc with the hardened runtime and entitlements,
# and zips it to dist/JunStudio-<version>.zip (spec 10).
# BUILD_NUMBER (CI run number) becomes CFBundleVersion; the in-app updater compares it (spec 5.7.2).
set -euo pipefail
cd "$(dirname "$0")/.."
BUILD="${BUILD_NUMBER:-1}"
VERSION=$(sed -n 's/.*static let version = "\(.*\)".*/\1/p' JunStudioCore/Sources/JunStudioCore/JunStudioCore.swift)
scripts/fetch-pianos.sh
xcodegen generate -q
xcodebuild -project JunStudio.xcodeproj -scheme JunStudio -configuration Release -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" build -quiet
BUILT=build/Build/Products/Release/JunStudio.app
# Sign outside synced folders (iCloud/File Provider re-adds extended attributes that codesign rejects).
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
# Keep the Release build out of Launchpad / "Open With" (spec: only the installed app should appear).
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$BUILT" 2>/dev/null || true
ditto --noextattr --norsrc "$BUILT" "$STAGE/JunStudio.app"
APP="$STAGE/JunStudio.app"
xattr -cr "$APP"
codesign --force --deep --options runtime --entitlements JunStudio/JunStudio.entitlements -s - "$APP"
codesign --verify --deep --strict "$APP"
mkdir -p dist
rm -f "dist/JunStudio-$VERSION.zip"
ditto -c -k --keepParent "$APP" "$PWD/dist/JunStudio-$VERSION.zip"
echo "dist/JunStudio-$VERSION.zip"
