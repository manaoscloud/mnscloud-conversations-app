# mnscloud-conversations-app

MNSCloud Atendimento: the public Flutter client for attendants of the MNSCloud Conversations module
(web/PWA first, then desktop, Android and iOS). Served by `mnscloud-webapps` at `/conversations-app/`
on every tenant domain and embedded in the MNSCloud App as a dock.

Design and phases: `docs/handoffs/2026-12-04-conversations-app-assessment.md` in the workspace repository.
This repository is **phase C1**: the web client. What is not here yet (push, presence, media, offline,
AI, native apps) is listed in [`docs/platform-limitations.md`](docs/platform-limitations.md).

| | |
| --- | --- |
| Product id | `mnscloud-conversations-app` |
| Webapp name / base path | `conversations-app` at `/conversations-app/` |
| Dart package | `mnscloud_conversations_app` |
| Application id | `cloud.manaos.mnscloud.conversations` |
| PWA manifest id | `/mnscloud-conversations-app` |
| Client header | `X-Mns-Client: conversations-app/<version>` |

## Session and environment

The client runs on the same origin as the App and uses **the App's session**: the HttpOnly session cookie
(sent by the browser, never read by Dart) plus the App's CSRF cookie echoed in `X-CSRF-Token` on every
mutation. No token is read, stored or sent by hand.

- `GET /api/v1/user/profile` checks the session (the App's `AuthService` endpoint). A 401 is a full
  navigation to `/signin?returnUrl=/conversations-app/`; sign out calls `POST /api/v1/auth/signout`
  and goes to `/signin`.
- `GET /api/v1/user/access` lists the environments (tenants). The choice is remembered per user in
  `localStorage` (the environment UUID only; the App's own `mc_current_env` is read as the first default).
  The selector shows only with more than one environment, and a change starts a fresh inbox.
- Every call sends `X-Environment-UUID` (not on session endpoints, like the App), `X-Mns-Client` and
  `X-Mns-Client-Platform`. Mutations carry an `Idempotency-Key` that stays the same on automatic retries.
- Nothing else is stored in the browser: no JWT, no cookie value, no message content (offline cache is C6).

## What it does

- **Inbox**: tabs Minhas (`assigned=me`), Fila (`assigned=unassigned`, `state=open`) and Todas, search,
  account filter (shown with several accounts), channel badge, last message, time, service-window
  warning and unread badge (`MyUnreadCount`).
- **Conversation**: messages newest at the bottom, older ones with `nextBefore`, inbound / outbound /
  internal note styles, delivery state, reply or note composer, `/` quick replies with variables,
  `clientMessageId` (UUID v4) reused when the same draft is retried, the 24 h window error
  (409 `CONVERSATION_WINDOW_CLOSED`) switches to notes, read mark on open.
- **Actions**: take, transfer (member or support team), resolve, reopen, snooze, priority. A 409 revision
  conflict reloads the conversation and tells the user.
- **Contact panel**: side column on wide screens, bottom sheet on narrow ones; "Abrir no App" opens the
  linked customer in the App.
- **Real time**: long-poll of `GET /conversations/events` (cursor, 25 s wait, 5-60 s backoff, `resync`
  reloads the lists and the thread), paused after 5 minutes hidden and resumed on return.
- **Header**: environment name, unread summary (`GET /conversations/unread-summary`) as the app badge
  (`navigator.setAppBadge`), install button, language (pt-BR, en, es) and sign out.
- **Brand**: `GET /api/v1/public/theme/context?app=app` (logo, colors, name; MNSCloud default otherwise).
- **PWA**: runtime-kit service worker (`scripts/release-conversations-app.sh`), update notice from
  `build.json` that never reloads while a message is being written, client policy
  `GET /api/v1/public/clients/conversations-app/policy`. `?embed=app` hides install prompts.

## Layout

```text
lib/main.dart                  app, theme, language, update overlay
lib/src/core/                  ApiClient (cookie, CSRF, headers, retries), browser services
lib/src/auth/                  session and environment selection
lib/src/conversations/         API, models, long-poll watcher, controller and the panes
lib/src/app/                   header, session gate, language
lib/src/{brand,pwa,version}/   brand, install button / PWA bridge, update notice and client policy
lib/l10n/*.arb                 en (template), pt (pt-BR first), es
test/                          unit and widget tests (390 px and 1280 px)
```

## Develop

```bash
flutter pub get      # also generates lib/l10n/app_localizations*.dart (flutter gen-l10n)
flutter analyze
flutter test
flutter build web --release --base-href / --no-web-resources-cdn
```

The toolchain version is pinned by `mnscloud-runtime-kit/toolchains/flutter.json`. Web builds are served
under `/conversations-app/` by `mnscloud-webapps`; the release script builds with a portable base href.
