# Contributing to Fitness Buddy

Thanks for taking a look! This is a solo-maintained personal project, but issues and PRs are
genuinely welcome.

## Project layout

```
lib/
  app/                    theme, router, app-level widgets
  core/                   design system, shared providers, utilities
  models/                 cross-feature data models (expenses, weight, meals, workouts…)
  services/repositories/  Firestore access for the models above
  features/<feature>/     feature-first UI — each has its own pages/, widgets/, providers/,
                           and (where the data is feature-internal) models/ and repository/
test/                     unit tests
firestore.rules           Firestore security rules (per-user subcollections, friend-gated reads)
storage.rules             Storage security rules
docs/FIREBASE_SETUP.md    step-by-step Firebase backend setup
```

Models used by several features, such as meals and workouts, live in `lib/models/`, with their
Firestore access in `lib/services/repositories/`. Types only one feature needs stay inside that
feature's folder.

## Running for development

You don't need a Firebase account: the app runs against local emulators. The commands are in the
[README](README.md#-build-from-source). To use your own Firebase project instead, follow
**[docs/FIREBASE_SETUP.md](docs/FIREBASE_SETUP.md)**.

For sample data to work with, see [tools/screenshots](tools/screenshots/README.md).

## Before opening a PR

```bash
flutter analyze                                            # static analysis — must be clean
dart format --output=none --set-exit-if-changed $(git ls-files '*.dart')   # format check
flutter test                                                # unit tests
```

All three run in CI on every PR (see `.github/workflows/ci-cd.yml`) — a red check means one of
these failed.

## Guidelines

- **Match the existing style.** Feature-first structure, Riverpod (`StateNotifier` /
  `StreamProvider`) for state, `go_router` for navigation. No new state-management or routing
  libraries without discussion first.
- **Comments explain *why*, not *what*.** A hidden constraint, a workaround for a specific bug,
  a non-obvious invariant — yes. A restatement of the code — no.
- **Security rules changes need care.** `firestore.rules`/`storage.rules` gate everything —
  if your PR touches data access patterns, update the rules in the same PR and explain the
  reasoning (see the existing rules for the pattern: friend-gated reads keyed off an
  `isAcceptedFriend()` helper, per-type privacy toggles for social data).
- **New dependencies are a real cost.** This app already carries the ones its 60+ feature areas
  actually need; before adding one, check whether an existing dependency already covers it.
- **Don't commit secrets.** `lib/firebase_options.dart`, `android/app/google-services.json`,
  `ios/Runner/GoogleService-Info.plist`, and `android/key.properties` are gitignored — a
  [gitleaks](https://github.com/gitleaks/gitleaks-action) scan also runs in CI on every PR.

## CI/CD and your fork

`.github/workflows/ci-cd.yml` is the exact pipeline used to build and deploy the live app, and
it's public so you can see (and reuse) the whole thing. It cannot be used to push changes to the
live app from a fork or an external PR:

- The **deploy** job only ever runs on a direct push to `main` on this repository
  (`if: github.event_name == 'push' && github.ref == 'refs/heads/main'`) — it never runs for
  `pull_request` events, so opening a PR (from a fork or otherwise) cannot trigger it.
- It also requires a repository secret (`FIREBASE_SERVICE_ACCOUNT`) that only exists on this
  repository. A fork's copy of the workflow has no way to obtain it.
- GitHub doesn't expose repository secrets to pull requests from forks. Those runs use
  `lib/firebase_options.dart.example` instead, so the checks still work, but the result can't reach
  the live backend.

## CI/CD workflows

| Workflow | Runs on | Does |
|---|---|---|
| `ci-cd.yml` | pull requests, `main` | Analyzes, formats, scans for secrets, builds and tests. On `main` it then deploys the web app |
| `container.yml` | `main`, version tags, Docker changes | Builds the Docker image, checks that it serves the app, publishes it to GHCR |
| `release.yml` | version tags | Publishes a GitHub release with the APK and web bundle |
| `pages.yml` | changes to `docs/` on `main` | Publishes the landing page |

Rules and Cloud Functions are not deployed by CI. The maintainer runs
`firebase deploy --only functions,firestore`.

The deploy needs two repository secrets: `FIREBASE_OPTIONS_DART` (the contents of the file
`flutterfire configure` generates) and `FIREBASE_SERVICE_ACCOUNT` (Firebase console → Project
settings → Service accounts → Generate new private key).

## Reporting bugs

Please use the **bug report** issue template — it asks for the platform (web/Android/iOS),
browser if relevant, steps to reproduce, and what you expected instead. A screenshot or screen
recording helps a lot for UI issues.

## Reporting security issues

See **[SECURITY.md](SECURITY.md)** — please don't open a public issue for anything that could
be used against another user's data.

## Code of Conduct

By taking part, you agree to follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## License

By contributing, you agree your contribution is licensed under this project's
[MIT License](LICENSE).
