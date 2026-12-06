# Media and voice notes (C5)

Client side of the C5 contract (`conversations-media-audio`). The API decides everything that
matters (tenant storage, content signature, size, the 24 h window); the client only reflects it.

## Sending

- **Attach** (`attachFile`): file picker (images, audio, MP4, PDF, DOCX/XLSX/ODT/ODS, TXT/CSV).
  On phones (< 600 px) a second button (`attachPhoto`) opens the camera through
  `accept="image/*" capture`.
- **Flow**: `POST conversations/:uuid/attachments` (multipart `file`, plus `voice=1` and
  `durationMs` for a voice note) returns the `CnmMediaJson` object; then
  `POST conversations/:uuid/messages` with `{kind, media, body?, clientMessageId}`. One
  `clientMessageId` per picked file; if only the send fails, the retry reuses the stored upload.
- **Voice note** (`voiceRecord`): tap to start (timer, cancel, send) or hold and release to send.
  Recordings under 0.6 s are dropped. The microphone permission is requested on the gesture
  (`microphone=(self)` is sent by the edge for `/conversations-app/`).
- **Encoder**: Ogg/Opus by [opus-recorder](https://github.com/chris-rudmin/opus-recorder) (MIT),
  vendored under `web/vendor/opus-recorder/` (`scripts/vendor-opus-recorder.sh`) and loaded
  same-origin (`script-src 'self' 'wasm-unsafe-eval'`).
- Attach and voice are disabled with the 24 h window closed or in note mode (same rule as text).
  Voice is hidden when the browser cannot record or the channel family is unknown.
- Progress is indeterminate: the browser HTTP client exposes no upload progress events.
- Errors: 409 `CONVERSATION_STORAGE_UNAVAILABLE` shows "Armazenamento de arquivos não está
  disponível para este ambiente"; 413 or a file over 16 MiB shows the size notice.

## Showing

- `CnmMediaJson` is never a URL. Bytes come from `GET conversations/:uuid/messages/:messageUuid/attachment`
  (authenticated proxy: session cookie, CSRF-free GET, `X-Environment-UUID` header), kept in memory
  only (nothing in localStorage/IndexedDB).
- Images: thumbnail, tap opens the viewer (zoom, download). Audio: player, bytes fetched on first
  play. Documents/video: file chip with name and size, tap downloads.
- States: import pending ("Baixando mídia…") and failed ("Mídia indisponível") from
  `CnmMediaImportState`; antivirus scan pending ("Verificando antivírus…", spinner, no preview or
  download) and infected ("Arquivo bloqueado pelo antivírus", warning style, no download) from
  `CnmMediaScanState` (`clean`, `skipped` and `null` render normally). Proxy answers
  `409 FILE_SCAN_PENDING` and `422 FILE_SCAN_INFECTED` map to the same states. The driver's
  fallback label is hidden when the media or scan state is shown; an attendant's caption stays
  visible.

## Known gaps

- Safari before 18.4 cannot play Ogg/Opus in `<audio>`: the player reports it; the file can be
  downloaded.
- No webchat visitor upload (out of C5).
