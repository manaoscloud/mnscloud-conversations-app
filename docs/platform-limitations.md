# Platform limitations

MNSCloud Atendimento is built in phases (workspace handoff
`docs/handoffs/2026-12-04-conversations-app-assessment.md`). **C1 ships the web client (PWA) only.**

| Capability | Phase | State in C1 |
| --- | --- | --- |
| Inbox, conversation, composer, actions, contact panel, long-poll | C1 | Web |
| Embedded in the MNSCloud App as a dock (`?embed=app`) | C2 | Embed mode only hides install prompts |
| Web Push notifications | C3 | Not available |
| Attendant presence | C4 | Header placeholder, nothing interactive |
| Media: images, documents, audio recording | C5 | Text only; non-text messages show a label |
| Offline cache and outbox | C6 | None. Messages and tokens are never stored in the browser |
| AI assistance | C7 | Not available |
| Native apps: desktop, Android, iOS | C8-C10 | Runners exist and build, but the session needs the same-origin App cookie, so only the web build signs in today |

## Web

- The session is the App's HttpOnly cookie on the same origin: the client works only when served
  under the tenant domain at `/conversations-app/`. There is no token sign-in in the client.
- The app badge uses `navigator.setAppBadge` where the browser supports it (installed PWA on
  Chromium, Safari 17+); otherwise only the in-app unread summary shows.
- Real-time uses a long-poll; it pauses when the tab has been hidden for more than 5 minutes and
  resyncs on return.
