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

Until the files are present the voice button still shows (the browser has a microphone) but starting
a recording reports "Voice recording is not available in this browser." and attaching files keeps
working.

The recorder is configured for speech: mono, 48 kHz, `encoderApplication` 2048 (VOIP) and one
complete Ogg file delivered at stop (`streamPages: false`).
