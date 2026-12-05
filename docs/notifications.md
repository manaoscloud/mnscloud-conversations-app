# Notifications (Web Push)

The client registers this browser for Web Push and lets the attendant choose what to be told
about. Delivery, the VAPID pair and the dispatcher belong to the API; the client only reflects it.

## Onboarding ("Alertas", account menu)

| State | Meaning | What the user sees |
| --- | --- | --- |
| `unsupported` | no Web Push in this browser/build | explanation |
| `needsInstall` | iOS/iPadOS outside the Home Screen app | Add to Home Screen steps, "Verificar novamente" |
| `denied` | blocked in the browser | how to re-enable in the site settings, "Verificar novamente" |
| `off` | allowed to ask | "Ativar notificações" |
| `active` | subscribed and registered | "Desativar neste aparelho" |

"Ativar notificações" runs on the tap: the platform VAPID key (`GET /notifications/web-push/public-key`)
is fetched when the screen opens, so the permission prompt (`subscribePush(key)` of the runtime-kit
PWA bridge) happens inside the user gesture, then `POST /notifications/devices` registers the
subscription. When the browser already holds a subscription and permission, opening the screen
registers it again (refresh): that keeps the endpoint current and marks "Este aparelho" in the list.
"Desativar neste aparelho" revokes the device (`DELETE /notifications/devices/:uuid`) and unsubscribes
the browser. The device list shows label, platform and last seen, with revoke.

Preferences (`GET/PUT /notifications/preferences?app=conversations-app`): assigned, transfers, team
queue, quiet hours (start/end, off when empty). Mentions is shown disabled ("Em breve"). The contact
name preview is a tenant policy decided by the API.

## Notification click

The service worker opens `/conversations-app/?conversation=<uuid>&environment=<uuid>` (identifiers
only). On start the client selects that environment when the user has access (otherwise the link is
dropped), opens the conversation, and a 401 goes to sign-in with `returnUrl` set to the same link.
While the app is open, `pwaOnNotificationClick` does the same, switching environment when needed.

## App badge

`navigator.setAppBadge(assignedUnread)` on every unread refresh; cleared at 0 and when the shell closes.

## Embedded

In `?embed=app` the client has no minimize button (the App dock header has one); pop-out and plain
modes never had one.
