# Security Policy

Report security issues privately to the MNSCloud maintainers.

Do not open public issues for vulnerabilities involving authentication, session cookies, tenant
isolation, conversation access, message content, or credential leakage.

This repository must not include:

- Tokens, passwords, private keys, signing secrets, or API credentials.
- Customer data, message content or production tenant examples.
- Private API hosts, internal network addresses, or provider account details.
- API-side policy logic that would bypass the MNSCloud control plane.

The web client never reads or stores a session token: the App session lives in an HttpOnly cookie
the browser sends on its own. The only values it keeps in the browser are the selected environment
UUID and the update-notice snooze.
