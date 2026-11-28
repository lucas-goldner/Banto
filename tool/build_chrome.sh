#!/usr/bin/env bash
# Builds the Chrome (MV3) extension into dist/chrome and zips it for the
# Chrome Web Store.
#   --csp                    no eval / dynamic code (required by MV3)
#   --no-web-resources-cdn   bundle CanvasKit locally (MV3 forbids remote code)
set -euo pipefail
cd "$(dirname "$0")/.."

# Optional flags differ between Flutter versions: only pass what this one knows.
flags=(--release --csp --no-web-resources-cdn)
help=$(flutter build web -h 2>/dev/null || true)
# Newer Flutter hashes file names by default; an extension wants stable names.
if grep -q -- '--\[no-\]web-content-hash' <<<"$help"; then flags+=(--no-web-content-hash); fi
if grep -q -- '--\[no-\]wasm-dry-run' <<<"$help"; then flags+=(--no-wasm-dry-run); fi

flutter build web "${flags[@]}"
# A build cache left by a different Flutter version can skip index.html.
if [[ ! -f build/web/index.html ]]; then
  echo "index.html missing (stale build cache?) — running flutter clean and rebuilding…" >&2
  flutter clean >/dev/null
  flutter build web "${flags[@]}"
fi
if [[ ! -f build/web/index.html ]]; then
  echo "error: Flutter did not produce build/web/index.html" >&2
  exit 1
fi

rm -rf dist/chrome && mkdir -p dist
cp -R build/web dist/chrome
# Web-app leftovers an extension doesn't need.
rm -f dist/chrome/flutter_service_worker.js dist/chrome/.last_build_id dist/chrome/version.json
# Chromium browsers only ever load canvaskit/chromium; drop the other
# renderer variants and debug symbols (~30 MB).
(cd dist/chrome/canvaskit && rm -rf skwasm* wimp* webparagraph canvaskit.js canvaskit.wasm ./*.symbols)
rm -f dist/chrome/flutter.js.map

# Fail loudly if anything would need inline scripts (blocked by MV3 CSP).
if grep -q '<script>' dist/chrome/index.html; then
  echo "error: inline <script> in index.html is blocked by the extension CSP" >&2
  exit 1
fi

version=$(grep '"version"' dist/chrome/manifest.json | head -1 | sed -E 's/.*"([0-9.]+)".*/\1/')
(cd dist/chrome && rm -f "../banto-chrome-$version.zip" && zip -qr "../banto-chrome-$version.zip" .)
echo "Built dist/chrome  (load unpacked in chrome://extensions)"
echo "Zipped dist/banto-chrome-$version.zip  (upload to the Chrome Web Store)"
