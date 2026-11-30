#!/usr/bin/env bash
# Run app tests (optionally one suite) and print a short result summary.
# Usage: scripts/apptest.sh [SuiteName]
set -uo pipefail
cd "$(dirname "$0")/.."
xcodegen generate -q >/dev/null
rm -rf build/apptest.xcresult
only=()
[ $# -ge 1 ] && only=(-only-testing:"JunStudioTests/$1")
xcodebuild -project JunStudio.xcodeproj -scheme JunStudio -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath build -resultBundlePath build/apptest.xcresult test ${only[@]+"${only[@]}"} -quiet > build/apptest.log 2>&1
code=$?
# Keep dev builds out of Launchpad / "Open With" so only the installed JunStudio shows up.
for app in build/Build/Products/*/JunStudio.app; do [ -d "$app" ] && /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$app" 2>/dev/null; done
grep -E "error:" build/apptest.log | grep -v "failed with exit code 0" | head -20
xcrun xcresulttool get test-results summary --path build/apptest.xcresult 2>/dev/null \
  | python3 -c 'import json,sys; d=json.load(sys.stdin); print("result:", d.get("result"), "passed:", d.get("passedTests"), "failed:", d.get("failedTests")); [print("FAIL:", f.get("testName"), f.get("failureText","")[:300]) for f in d.get("testFailures",[])]'
exit $code
