# opus-recorder (vendored)

Voice notes are recorded as **Ogg/Opus** in the browser by
[opus-recorder](https://github.com/chris-rudmin/opus-recorder) (MIT), loaded same-origin from this
folder. The edge CSP already allows it (`script-src 'self' 'wasm-unsafe-eval'`); nothing is loaded
from a CDN.

Expected files (installed by `scripts/vendor-opus-recorder.sh`, which pins the version and checks
`SHA256SUMS`):

- `recorder.min.js` — defines `window.Recorder`; loaded on demand by `media_platform_web.dart`.
- `encoderWorker.min.js` — the Web Worker with the WASM Opus encoder.
- `LICENSE.md` — the MIT license of the package.

Vendored version: opus-recorder 8.0.5 (npm), files pinned by `SHA256SUMS`. The WASM encoder is
embedded in `encoderWorker.min.js` (no separate .wasm file). The service worker precaches the files
so voice notes also work offline.

The recorder is configured for speech: mono, 48 kHz, `encoderApplication` 2048 (VOIP) and one
complete Ogg file delivered at stop (`streamPages: false`).
