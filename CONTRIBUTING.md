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

## Who merges what
- Lane 1 (docs): lands directly, by convention — no merge button involved.
- Lane 2 (code/infra): opened as a PR by whoever implemented it, reviewed
  independently, merged only by a human — never by the implementer, and
  never automatically.
