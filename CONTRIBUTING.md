# Contributing

Thanks for contributing to MNSCloud Atendimento.

Contributions must preserve the public client boundary:

- Use Pull Requests.
- Keep examples generic and public-safe.
- Do not add secrets, customer data, message content, production URLs, internal topology, or private
  business rules.
- Keep authorization, tenant scope, reply-window rules and conflict detection API-side.

Before opening a PR:

```bash
flutter gen-l10n
flutter analyze
flutter test
```
