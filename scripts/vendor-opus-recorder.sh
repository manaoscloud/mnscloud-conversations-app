#!/usr/bin/env bash
# Vendors opus-recorder (MIT, https://github.com/chris-rudmin/opus-recorder) into
# web/vendor/opus-recorder/ so voice notes are recorded as Ogg/Opus by a same-origin WASM encoder
# (CSP `script-src 'self' 'wasm-unsafe-eval'`; no CDN at runtime).
#
# Usage: scripts/vendor-opus-recorder.sh [version]   (default 8.0.5)
#
# Files copied from the npm package `dist/`: recorder.min.js, encoderWorker.min.js (the worker
# embeds the WASM Opus encoder) and LICENSE.md. The first run prints the sha256 of each file and
# writes web/vendor/opus-recorder/SHA256SUMS; later runs fail when a downloaded file differs, so
# the vendored encoder only changes on purpose. Review the diff and commit the result.
set -euo pipefail

version="${1:-8.0.5}"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dest="$root/web/vendor/opus-recorder"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir -p "$dest"
(cd "$work" && npm pack "opus-recorder@${version}" --silent >/dev/null && tar -xzf ./*.tgz)

for file in recorder.min.js encoderWorker.min.js; do
  cp "$work/package/dist/$file" "$dest/$file"
done
cp "$work/package/LICENSE.md" "$dest/LICENSE.md"

if [ -f "$dest/SHA256SUMS" ]; then
  (cd "$dest" && sha256sum -c SHA256SUMS)
else
  (cd "$dest" && sha256sum recorder.min.js encoderWorker.min.js >SHA256SUMS)
  echo "Wrote $dest/SHA256SUMS: review and commit it with the vendored files."
fi
echo "opus-recorder ${version} vendored in web/vendor/opus-recorder/"
