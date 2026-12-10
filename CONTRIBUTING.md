# Repository Change Workflow (Guardrails)

This repo has two lanes for change, chosen by what kind of content is
being touched — not by who's making the change or how small it looks.
The goal is to prevent exactly the kind of accident that's easy to make
without a documented line: a "just a quick edit" that quietly skips the
review a real code/infra change actually needs.

## Lane 1 — Docs / design: direct to `main`
Covers: `docs/features/*.feature`, `docs/implementation/*.md`,
`ARCHITECTURE.md`, this file, `README.md`, and any other prose/Markdown
with **no execution surface** — nothing here is compiled, run, deployed,
or evaluated by a test runner.
- May be committed straight to `main`. No branch, no PR required.
- Low risk by construction: a bad edit is a bad sentence, trivially fixed
  or reverted — it can't break a build, leak a secret, or misconfigure
  cloud infrastructure.

## Lane 2 — Code / infra: branch + PR + review, always
Covers anything with a runtime or execution surface:
- Application source code and tests (the iOS app, any backend service code).
- CI/CD pipeline definitions (GitHub Actions workflow YAML).
- Infrastructure-as-code (the Pulumi program).
- Dockerfiles / container image definitions — see
  `docs/implementation/container-image-security.md` for the security
  rules these always follow.
- Scripts that actually get executed (shell scripts, admin CLIs/tooling).
- Configuration that changes real runtime/deploy behavior (env files,
  deploy configs) — as opposed to an example shown inside a doc.

Every change in this lane, however small it looks:
1. Happens on its own branch/worktree, never directly on `main`.
2. Gets implemented and driven to a green build/test gate.
3. Opens its own PR.
4. Gets reviewed independently — ideally by a different implementer/tool
   than whoever wrote it — before merge.
5. Is merged by a human, never by whoever (or whatever) implemented it.

## Why the line is drawn by content, not effort
A one-line docs typo and a sprawling multi-file refactor are both Lane 1
or both Lane 2 depending on *what* they touch, not how much typing they
took. "It's a small change" is not an exception to Lane 2 — small code
changes break things just as often as big ones, and the review step is
exactly what catches that before it reaches `main`.

## Borderline cases — when in doubt, treat it as Lane 2
- A `.feature` file reads like code (Gherkin syntax) but stays Lane 1 as
  long as nothing in this repo wires it up to an actual test runner. The
  moment `docs/features/*.feature` gets step-definition code that
  executes it (e.g. via Cucumber), it moves to Lane 2.
- A GitHub Actions workflow file is Lane 2 — it executes — even though
  it's YAML, not Swift.
- The Pulumi program is Lane 2 — it executes against real cloud resources
  — even though it's "just infrastructure."
- A config value shown as an example inside a Markdown doc is Lane 1; the
  same config file actually consumed by a running build/deploy is Lane 2.

## Development guidelines for Lane 2 work
Beyond *when* a PR is needed, here's how work within Lane 2 is expected
to look:

- **Branch naming**: `feature/<slug>`, `fix/<slug>`, or `chore/<slug>`,
  matching the kind of change.
- **Commit messages**: a short imperative-mood summary line, then a body
  explaining *what* changed and *why* — reference the relevant
  `docs/features/*.feature` or `docs/implementation/*.md` file when the
  change touches documented behavior, same as this repo's own doc commits
  already do.
- **Keep docs in sync with the same PR, not a follow-up.** If a Lane 2
  change alters user-visible behavior or a documented technical decision,
  update the matching `docs/features/*.feature` and/or
  `docs/implementation/*.md` in the *same* PR. A behavior change without a
  matching doc update isn't done, it's incomplete — don't rely on a
  separate "update the docs later" task.
- **Definition of done**: tests written first and green (TDD), lint clean,
  the complexity/separation-of-concerns rules in
  [`docs/implementation/development-guidelines.md`](docs/implementation/development-guidelines.md)
  respected, independent review passed, docs updated where applicable, CI
  green. "Works on my machine" is not done; green CI plus review is.
  Running `scripts/verify.sh` locally (see
  [`docs/implementation/implementation-guidance.md`](docs/implementation/implementation-guidance.md)'s
  "Verification" section) before pushing is the single command that
  mirrors CI's required check across both the iOS and backend stacks.
- **Linting, code-complexity thresholds, and separation-of-concerns rules**
  — with the reasoning behind each — are specified in
  [`docs/implementation/development-guidelines.md`](docs/implementation/development-guidelines.md),
  since they're technical/language-specific rather than process rules.

## Who merges what
- Lane 1 (docs): lands directly, by convention — no merge button involved.
- Lane 2 (code/infra): opened as a PR by whoever implemented it, reviewed
  independently, merged only by a human — never by the implementer, and
  never automatically.
