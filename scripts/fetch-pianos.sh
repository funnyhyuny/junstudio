#!/usr/bin/env bash
# Downloads the free piano sound banks (SF2) into JunStudio/Resources/Pianos.
# They are not in git: the grand piano is 128 MB, over GitHub's 100 MB file limit.
# Checksums pin the exact archives. package.sh and CI call this; run it once before a local build.
# Licences: JunStudio/Resources/Pianos/CREDITS.txt
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=JunStudio/Resources/Pianos
CACHE="${PIANO_CACHE:-$HOME/Library/Caches/JunStudio-pianos}"
mkdir -p "$OUT" "$CACHE"

# fetch <url> <sha256 of archive> <sf2 file inside>
fetch() {
  local url=$1 sum=$2 sf2=$3 arc
  arc="$CACHE/$(basename "$url")"
  [ -f "$OUT/$sf2" ] && return 0
  if ! { [ -f "$arc" ] && echo "$sum  $arc" | shasum -a 256 -c --status; }; then
    curl -fsSL --retry 3 -o "$arc.part" "$url"
    mv "$arc.part" "$arc"
  fi
  echo "$sum  $arc" | shasum -a 256 -c --status || { echo "checksum mismatch: $arc" >&2; rm -f "$arc"; exit 1; }
  local tmp
  tmp=$(mktemp -d)
  tar -xf "$arc" -C "$tmp"   # bsdtar reads both .7z and .tar.bz2
  find "$tmp" -name "$sf2" -exec mv {} "$OUT/$sf2" \;
  rm -rf "$tmp"
  [ -f "$OUT/$sf2" ] || { echo "$sf2 not found in $arc" >&2; exit 1; }
  echo "fetched $sf2"
}

fetch https://freepats.zenvoid.org/Piano/UprightPianoKW/UprightPianoKW-SF2-20220221.7z \
  17c084c6e4205233dc49b34e4bc44a9b2d7c7a2c02b04729ecda77079b07c826 UprightPianoKW-20220221.sf2
fetch https://freepats.zenvoid.org/Piano/YDP-GrandPiano/YDP-GrandPiano-SF2-20160804.tar.bz2 \
  d243dc3e182a60df2a16e92828c1821cf3eb5748b45e2e2bdcfa9cf7af056026 YDP-GrandPiano-20160804.sf2
