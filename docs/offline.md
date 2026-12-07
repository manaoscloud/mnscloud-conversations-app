# Offline mode (C6)

MNSCloud Atendimento supports bounded, encrypted offline reading, persisted drafts and an
append-only outbox for text replies and internal notes, controlled by a server-issued, revocable
**offline grant** governed by the tenant's **offline policy**.

## Operation classes

Following the platform Flutter client standard (`docs/flutter-client-standard.md` in the workspace):

| Class | Operations | Behaviour while offline |
| --- | --- | --- |
| **A. Cached read** | Recent conversations (first `N`) and messages (last `M` per conversation) | Shown from the encrypted local database with a persistent banner `"Offline · sincronizado às HH:MM"`; data older than 1 hour is visibly flagged (`"Dados antigos"`). |
| **B. Append-only event** | Text replies (`text`) and internal notes (`note`), plus per-conversation drafts | Drafts persist debounced (~500 ms) per conversation. Sending while offline (or on a network failure) writes the outbox entry and clears the draft in one SQLite transaction. |
| **D. Online only** | Media uploads/voice notes, take, accept offer, transfer, close/reopen/snooze, priority, presence, contact edits and administration | Disabled visibly with a tooltip (`"Requer conexão"`). Nothing waits in a queue. |

## Encrypted storage and key wrapping

- **Engine:** `sqlite3` (`^3.8.0`) compiled with the `sqlite3mc` (SQLite3MultipleCiphers) build hook.
  On the web, `web/sqlite3mc.wasm` (pinned and verified by `scripts/fetch-sqlite-wasm.sh`, precached
  by the PWA service worker) runs over `IndexedDbFileSystem` opened with
  `vfs: 'multipleciphers-<vfsName>'` (opening on a plain VFS refuses `PRAGMA key`).
- **Durability:** WAL is disabled (`PRAGMA journal_mode = DELETE`), the VFS is registered once per
  database per page, and every write transaction awaits `fileSystem.flush()` after `COMMIT`.
- **Database isolation:** one database per `(userUUID, environmentUUID)` named
  `mnscloud-conversations-<first 16 hex of SHA-256(user|environment)>`. Switching environments opens
  the other environment's database without mixing tenant data.
- **Native extensibility:** storage and key operations sit behind `OfflineStorageBackend`
  (`lib/src/offline/offline_storage.dart`) so native targets (C8–C10) can plug OS secure storage
  (Keychain, Keystore, DPAPI, libsecret) and native files without changing database or sync logic.
- **Key management (web):** each database gets a 32-byte random key (`Random.secure()`), wrapped
  with AES-GCM-256 by a **non-extractable** WebCrypto key stored in IndexedDB
  (`mnscloud_conversations_keys`). The 32-hex device install id lives in the same IndexedDB key
  store — never in `localStorage`. If the stored key cannot open the database file, the file is
  deleted and recreated empty.
- **Security boundary:** wrapping with a non-extractable WebCrypto key protects against disk copies
  and casual inspection of IndexedDB; it does **not** defend against XSS running inside the page
  (the edge Content-Security-Policy is the XSS defense). No tokens, cookies or session secrets are
  ever written to IndexedDB or `localStorage`.

## Local schema (`PRAGMA user_version`)

Versioned migrations (`OfflineDatabase`, `lib/src/offline/offline_database.dart`):

- `meta`: active grant metadata, tenant policy JSON and `synced_at` (UTC).
- `conversations`: up to `N` (`maxConversations`, 1..200, default 50) recent conversations stored as
  the list API's row JSON with `synced_at`; oldest entries (and their cached messages) are evicted
  without touching drafts or outbox items.
- `messages`: up to `M` (`maxMessagesPerConversation`, 10..500, default 100) newest messages per
  conversation, ordered chronologically.
- `drafts`: per-conversation composer text, restored on reopen/reload and preserved across full
  resyncs (`events` `resync: true`) for conversations that remain authorized.
- `outbox`: `client_message_id` (PK), `conversation_uuid`, `kind` (`text`|`note`), `body`,
  `queued_at` (UTC), `grant_uuid`, `state` (`queued`|`sending`|`sent`|`failed`|`rejected`),
  `attempts`, `next_attempt_at`, `last_code`, `last_message`. Enqueueing an item and deleting its
  draft run in one transaction. When pending items reach `outboxMax` (1..200, default 50), new
  enqueues are refused visibly.

## Grant lifecycle and revocation

1. On start (online), the client calls `POST /api/v1/conversations/app/offline-grants` with the
   32-hex `deviceId` and a concise browser/OS `deviceLabel`, and calls `navigator.storage.persist()`
   via the PWA bridge.
2. While online, the grant is renewed when less than half of its validity remains (keeping the same
   grant UUID and extending `expiresAt`).
3. If `previous.state == 'revoked'` matches the local grant (or the server answers
   `CONVERSATION_OFFLINE_GRANT_REVOKED`), cached conversations, messages and drafts are wiped; any
   queued items are marked `rejected` (`CONVERSATION_OFFLINE_GRANT_REVOKED`) and kept only for
   display until dismissed.
4. If the server answers `CONVERSATION_OFFLINE_DISABLED`, the entire local database is wiped and a
   banner shows `"Offline desativado pelo administrador"`.
5. If the grant expires while offline, cached conversations/messages are hidden and new queued items
   are refused until reconnected; items already queued remain in the outbox and are sent when back
   online so the server makes the final decision.

## Outbox delivery and conflict handling

- **Single writer across tabs:** flushing acquires the Web Lock
  `mnscloud-conversations-outbox-<dbName>` (`navigator.locks`, with an in-page mutex fallback).
- **Flush triggers:** on open, `online`, `visibilitychange` (visible), immediately after enqueue
  (when online), and every 30 seconds. Background Sync is never used.
- **Retries and backoff:** network errors (status 0), `5xx`, `408` and `429` retry with exponential
  backoff per item (5 s → 10 s → 20 s → 40 s → 80 s → 160 s → max 5 min).
- **Idempotency:** every send carries the original `clientMessageId`, `offlineGrantId` and
  `clientQueuedAt` (ISO 8601 UTC). Both `201` and `200` (duplicate) transition the bubble to `sent`
  and remove the outbox row once the thread shows the server message (deduped by
  `clientMessageId`, never showing duplicate bubbles).
- **Visible bubble states:** `Na fila` → `Enviando` → `Enviado` / `Falhou` / `Recusado`, separate
  from channel delivery receipts.
- **Expired 24 h window (`CONVERSATION_WINDOW_CLOSED`):** marked `Recusado` with
  `"Janela de 24 h do WhatsApp expirada — não enviada"` and explicit actions `"Enviar como nota"`
  (creates a new note outbox item with a fresh `clientMessageId`) and `"Descartar"`. Replies are
  never silently converted.
- **Session expiry (`401`):** stops flushing immediately and keeps all outbox items encrypted on
  disk without wiping, ready when the same user signs in again.

## Multi-tab ownership, key failures and environment switch

- `IndexedDbFileSystem` keeps a per-page in-memory copy of the database file, so two tabs on the same
  database would overwrite each other. Before reading or creating the key and before opening the
  database, the page requests the exclusive Web Lock `mnscloud-conversations-db-<dbName>`
  (`ifAvailable`) and holds it for the controller lifetime (a never-resolving promise, released on
  dispose/sign-out or when the page goes away). This also settles the first-run key race.
- A page that does not get the lock runs **online-only**: no cache, no draft persistence, no outbox,
  queued send is not offered, and it shows "Modo offline ativo em outra aba ou janela" (pt/en/es).
  Non-web targets keep the previous behaviour (always granted).
- The key store distinguishes **absent** (create a key) from **unreadable** (IndexedDB error, missing
  wrapping key, decrypt failure). On unreadable it never generates a new key and never deletes the
  database: the page runs online-only with the same notice. A failed wrapping-key load is not
  cached, and every IndexedDB connection the store opens is closed.
- Environment switch: the old `OfflineController` is halted (timers and listeners stopped) before the
  new one starts, and every send and grant call re-checks that the API client still targets the
  controller's environment; nothing is ever sent to another environment.

- A page that is not ready (no lock, unreadable key, storage failed) never reports offline: it has no
  probe or listeners, so it behaves like the online-only app. A page without the lock retries it on
  visibility-visible and every 60 s; when granted it initialises as the owner and the notice goes away.
  A failure after the lock was taken closes the database, releases the lock and shows the same notice.
  Disposing while the database is opening waits for the open, closes, then releases the lock.
- The database file is deleted only when it opened but rejected the key; a failing `backend.open` or any
  other storage error keeps the data and runs the page online-only.
- After a `CONVERSATION_OFFLINE_DISABLED` answer no grant is issued again (tick, visibility, probe) until
  the next start or a manual action (policy saved in Settings); the tab works online without cache. Any
  API answer other than a network failure clears the network-failure flag.
- An unfiltered refresh (tab "all", no search or account) removes cached conversation rows and messages
  absent from the fresh first page, except the open conversation. Drafts are never pruned by a refresh;
  they are removed only when the server answers 403/404 for that conversation.
- Sign-out from a tab that does not own the database uses the BroadcastChannel
  `mnscloud-conversations-<dbName>`: it asks the owner for its unsent count (reply within 2 s, else 0),
  shows the usual confirmation when above 0, then asks the owner to revoke (best effort), wipe and release,
  and waits for the ack (max 3 s) before signing out.
- "Enviar como nota" uses the id `n-<rejected clientMessageId>` (max 64 characters), so a retry is
  idempotent; the button is disabled while it runs and a failure shows the send-failed notice. A
  successful probe makes backed-off items due again.

## Boot while offline and session retry

- A failed session check (`user/profile`/`user/access`, status 0) retries by itself: on the browser
  `online` event, on page visibility and on a timer (15 s, doubling up to 60 s). The "Tentar novamente"
  button stays as a manual shortcut. Only network failures retry; other errors keep the error screen.
- After every successful start the client writes a minimal **session hint** (`userUuid`,
  `environmentUuid`, display name, environment name, locale) sealed with AES-GCM in the same IndexedDB
  store as the device id and wrapped keys (never `localStorage`; no tokens or cookies). It is deleted on
  sign-out and on the sign-out wipe.
- The hint is **bound to the browser session by the CSRF cookie**: the API issues a new random
  `mnscloud_csrf` cookie on every sign-in and clears it on sign-out, and the hint stores its SHA-256 (hex),
  rewritten at every successful start and every environment switch. Offline boot is allowed only when the
  cookie exists now and hashes to the stored value, so the cache is readable offline only in the same
  browser session: after a sign-out, or with another user signed in, there is no boot (the hint stays for
  the same user's next online start and is overwritten). Every 401 deletes the hint (`start()` and any API
  call that navigates to the sign-in).
- When the check fails with status 0 and a hint exists whose database opens (same Web Lock ownership
  rules) and holds an active, unexpired local grant, the app boots an **offline session**: the inbox
  shows the cached conversations, drafts and queue with the offline banner, and new replies can still be
  queued; class D actions and anything needing the profile stay disabled. Without a hint, database,
  lock or valid grant the error screen stays (with the automatic retry).
- An unconfirmed offline boot talks to nobody: the offline controller reports offline and refuses grant
  calls and sends, and the inbox (list, accounts, quick replies, unread), presence, the events watcher,
  the notification device sync and deep links wait. Only the session check retries. Once the server
  confirms the **same user** they are released: presence starts, the device is synced, the grant is
  re-validated, the outbox is flushed and the inbox reloads. A different user or a 401/403 never lets a
  queued item be sent or rejected and never writes the new user's data to the previous database. While
  offline-booted a 5xx/408/429 answer of the check keeps the offline shell and re-arms the retry; only a
  401/403 or a user mismatch ends it.
- The shell gate does not depend on the offline controller being ready: the inbox (list, thread, send,
  open by uuid, mark read, watcher) is blocked by `session.offlineBoot` itself, so a tab whose controller
  did not get the database still makes no call before confirmation. A 401 (and the 403 of an offline
  boot) awaits the deletion of the hint (1 s bound) before navigating to the sign-in. A deep link that
  confirmation redirects to another environment opens in the new inbox. An edge answer 502/503/504 on the
  session check is handled like no answer (offline boot decision and automatic retry).
- The Web Lock taken by the offline boot to read the grant is **kept and handed to the shell's offline
  controller** (`takeBootLock`), never released and re-requested: in the browser a release only takes
  effect asynchronously, so the controller's non-waiting request right after was refused ("Modo offline
  ativo em outra aba") and the queued reply was neither shown nor ever flushed after the reload. An
  untaken lock is released when the offline boot ends. Covered by `test/web/offline_reload_test.dart`
  (real Chrome: queue offline, reload, queued bubble visible offline, delivered once the session is
  confirmed).
- **Durable, ordered writes.** The web file system runs with `writeAutomatically: false`: nothing reaches
  IndexedDB until `flush()`, and then the journal, the pages and the journal delete of a commit land in one
  IndexedDB transaction, so a reload can never keep a half-written commit (a hot journal rolls it back and
  the queued item vanishes). Flushes are chained one at a time (the file system hands an already running
  flush to a new caller, which would not cover the commit just made), and a write returns, so the "Na
  fila" bubble shows, only after its own flush finished. The outbox insert and the draft delete are one
  transaction; a draft equal to a text already in the outbox is never stored (a late debounce or an echo of
  the text field after the clear would resurrect it), and the composer ignores that echo.
- **The bubble means durable.** An outbox item is committed in memory first and reaches IndexedDB at
  the end of its flush (hundreds of ms in a real browser: 426 ms measured in DEV). Until then it is
  hidden from every read (no "Na fila" bubble, not due for sending); a flush failure removes it again and
  the send reports failure. Before this, other notifications showed the bubble from memory while the flush
  was still running, and a reload right then lost the message and left only the earlier draft.
- When the network returns the normal check runs: the same user continues seamlessly (the outbox is
  flushed and the inbox reloads; a different environment of that user is a normal environment switch).
  A different user, or a 401, closes the offline database **without wiping it** and shows the normal
  sign-in; the data stays for its owner.

## Connectivity recovery and clock skew

- After a network failure (status 0) with the browser still "online", the 30 s tick and page
  visibility run a light probe (forced grant call). Success clears the flag, flushes the outbox and
  reloads the list and the open thread silently. The grant is also re-validated once at start.
- Renewal uses `policy.grantHours` as the span (renew when less than half remains): the server keeps
  `issuedAt` on renewal, so `expiresAt - issuedAt` is not a stable span.
- Clock skew: the server accepts `clientQueuedAt` within a tolerance of +-5 minutes around the grant
  window. A device clock off by more than that sees its queued items rejected; the client does not
  correct the clock.
- Retry policy: only status 0, 5xx, 408 and 429 are retried (backoff up to 5 min); any other answer is a
  definitive rejection kept for the user. A rejected item is never resent, and a revocation answer
  rejects the remaining items of that grant before they are sent.

## Sign-out and Settings › Dispositivos offline

- **Sign-out:** when unsent items exist in the outbox, the app asks for confirmation showing how
  many messages will be discarded. On confirmation, it revokes the active grant best-effort
  (`POST /api/v1/conversations/app/offline-grants/:uuid/revoke`), wipes the local database and
  deletes its wrapped key before calling `/api/v1/auth/signout`.
- **Settings › Dispositivos offline:** lists the attendant's own grants (device label, issued,
  expires, last seen, state) with `"Revogar"`. Attendants with management authority (`canManage`)
  also get a tab for all tenant grants (with search and revoke) and the tenant policy form
  (enabled toggle and the four limits with optimistic-locking `revision`).

## Testing

- Unit and widget tests (in-memory & file-backed `sqlite3mc` + fake backend):
  `flutter test test/offline_test.dart test/offline_widget_test.dart`
- Real browser IndexedDB & `sqlite3mc.wasm` encryption/persistence test:
  `flutter test --platform chrome test/web`
- WASM checksum gate:
  `bash scripts/fetch-sqlite-wasm.sh --check`
