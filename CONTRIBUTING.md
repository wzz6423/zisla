# Contributing to zisla

**English** | [简体中文](CONTRIBUTING.zh-CN.md) | [Other languages](docs/locales/README.md)

Thank you for contributing to zisla.

## Issue

Thank you for opening an issue. Search existing Issues and Discussions first so that reports are not duplicated.

- Use `[Bug] Short problem description` for bug reports, for example `[Bug] Voice input is not written to the current text field`. Include the zisla version, macOS version and device, installation method, reproduction steps, expected behavior, and actual behavior.
- Use `[Feature] Short request description` for feature requests, for example `[Feature] Support custom voice-organization prompts`. Describe the problem, the proposed solution, and alternatives you considered.
- Pick one **Area** in the form. It is required and decides the `area:*` label: `Feature Development`, `Bug Fix`, `CI & Build`, `Documentation`, or `Community & Discussion`. The Simplified Chinese forms offer the same options and map to the same labels.
- Remove tokens, account details, local paths, and other sensitive information from logs, screenshots, and recordings.
- Report security vulnerabilities privately through [Security Advisories](https://github.com/wzz6423/zisla/security/advisories/new) instead of opening a public issue.
- Automation applies `bug` or `enhancement` together with the matching `area:*` label, and leaves every other label untouched. When the title prefix or a required field does not follow the form, it also applies `needs-more-info` and keeps a single comment listing what is missing; edit the issue and that comment updates itself.

## Development

The macOS app lives in `mac/` and runs on macOS 14 or later. Use Xcode 27.2 (Swift 6.4.2 and the macOS 27.2 SDK) and the Metal Toolchain on an Apple silicon Mac to match CI builds and tests. Swift CodeQL traces builds on macOS 26 with Xcode 26.6 and Swift 6.3.3. Tests that exercise Vision OCR or AI progress layout use the same macOS 26 configuration.

```bash
cd mac
swift test
```

Remove test, build, and packaging binaries before committing.

Before every commit or amend, run `make format` from the repository root using SwiftFormat 0.64.7, matching CI. Review its diff and keep only formatting needed by the current task.

## Branches and commits

- Create branches from the latest `main` and prefix them with the type the pull request will declare — `feat/` (or `feature/`), `fix/`, `docs/`, `style/`, `refactor/`, `perf/`, `test/`, `chore/`, `build/`, `ci/`, or `revert/` — such as `fix/download-timeout` or `ci/skip-directive-timing`.
- Use the English [Conventional Commits](https://www.conventionalcommits.org/) format, such as `type(scope): description` or `fix(ui): resolve layout issue in notch area`.
- Keep one branch and one pull request focused on one clear goal; avoid formatting-only changes and unrelated refactors.
- `publish-v*` branches are reserved for release maintenance. Submit all other contributions to `main`.

## Pull Request

Thank you for opening a pull request. Check these requirements while it is awaiting review.

- The **PR title** must use an English Conventional Commit subject, for example:
  - `feat(ci): add PR quality gates`
  - `fix(mac): resolve memory leak in overlay`
  - `docs: update contributing guidelines`
  Allowed types are `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `chore`, `build`, `ci`, and `revert`.

- The **PR body** must be in English and contain the `Summary`, `GitHub Project`, `PR Type`, `Validation`, `Risk and Rollback`, `Related Issue`, and `AI Attribution` sections that `.github/PULL_REQUEST_TEMPLATE.md` provides.
  - `GitHub Project` keeps the template value `- Project: zisla Development`. `Project Automation` reads it to place the pull request on the shared board.
  - In `GitHub Project`, `Start date` and `Target date` are required. Declare each exactly once as a real calendar date in `YYYY-MM-DD` format; `Target date` must be on or after `Start date`. Missing, blank, commented-out, duplicate, or invalid dates fail `PR Quality`. `Submitted date` automatically uses the creation date in UTC+08:00; `End date` is filled automatically when the pull request is merged. Neither needs to be entered manually.
  - `PR Type` declares exactly one `- Type:` value, and it must resolve to the type in the title. Titles use canonical types; the body also accepts type-label names and configured aliases, so `fix`, `bug`, `bug fix`, `bugfix`, and `hotfix` all resolve to `fix`. `PR Automation` turns the resolved type into a label, for example `fix` into `bug`.
  - `Project Automation` chooses `Status` from the configured label mapping, including the PR type label, and sets it to `Done` when the PR is closed or merged. Do not enter `Status` manually.
  - `Summary` must describe the change; `Risk and Rollback` must contain exactly one non-empty `Risk` field and one non-empty `Rollback` field.
  - Each `Validation` entry starts with its own `- Status:` declaring exactly `passed`, `failed`, or `not run`. Each `passed` or `failed` entry needs its own non-empty `Command` and `Result`; each `not run` entry needs its own non-empty `Reason`. Fields from another entry do not satisfy these requirements. Report failures honestly with `failed`.
  - `Related Issue` must either close an issue with a keyword such as `Closes #123`, which also applies the `development` label, or be exactly `None`.
  - `AI Attribution` must declare exactly one non-empty `- Agent:` field. Any agent other than `None` requires a matching `- Co-authored-by: Name <email>` line, which must also appear as a trailer on at least one commit, and applies the `ai-assisted` label.

  Example title: `fix(ci): validate every PR metadata entry`

  Example body (record your actual validation results):

  ```markdown
  ## Summary
  - Validate every PR metadata field and each Validation entry independently.
  - Keep contributor welcome replies aligned with the current PR template.

  ## GitHub Project
  - Project: zisla Development
  - Start date: 2026-10-05
  - Target date: 2026-10-12
  <!--
  Automatic Project fields (illustration only; not PR body inputs):
  - Submitted date: 2026-10-05 (PR creation date in UTC+08:00)
  - End date: 2026-10-12 (assumed merge date in UTC+08:00; blank before merge)
  Automation updates Project date fields and the PR Timeline; it does not fill these comment lines.
  -->

  ## PR Type
  - Type: fix

  ## Validation
  - Status: passed
  - Command: ruby .github/scripts/pr-metadata-test.rb
  - Result: All PR metadata contract tests passed.

  - Status: passed
  - Command: ruby .github/scripts/contributor-welcome-test.rb
  - Result: Both documented examples pass PR validation and the welcome reply preserves the complete example.

  - Status: passed
  - Command: actionlint .github/workflows/*.yml
  - Result: All workflow files passed actionlint.

  - Status: not run
  - Reason: Local macOS tests were not run because this change only affects PR metadata and contributor guidance. Platform checks still run in CI.

  ## Risk and Rollback
  - Risk: Stricter metadata checks may reject incomplete PR descriptions; no application behavior changes.
  - Rollback: Revert this pull request to restore the previous metadata checks and guidance.

  ## Related Issue
  None

  ## AI Attribution
  - Agent: Codex
  - Co-authored-by: Codex <noreply@openai.com>
  ```

  Date example: assume the PR is created on 2026-10-05 and merged on 2026-10-12 (UTC+08:00). The automatic fields in the code comment illustrate Project values; they are not inputs. Automation updates GitHub Project and the PR Timeline, not these sample comment lines.

  | Date | At creation (2026-10-05) | After merge (2026-10-12) | Source |
  | --- | --- | --- | --- |
  | `Start date` | 2026-10-05 | 2026-10-05 | Required input |
  | `Target date` | 2026-10-12 | 2026-10-12 | Required input |
  | `Submitted date` | 2026-10-05 | 2026-10-05 | Automatic creation date |
  | `End date` | Blank | 2026-10-12 | Automatic merge date |

- The `PR Quality` check validates this format; a pull request cannot be merged while the check is failing. `PR Automation` then applies the labels and assigns the pull request.
- Run `cd mac && swift test` for macOS code changes; describe the manual verification results in text for UI changes.
- PR bodies and release notes can be text-only; images, screenshots, and covers are not required.
- Update related formal documentation and website help in the same patch when changing features, behavior, defaults, build instructions, or release processes. User-facing website copy covers all 17 languages; reuse the existing help structure and localized documentation directory.
- Do not commit `.build`, `dist`, downloaded files, logs, tokens, signing materials, or personal data.
- `main` and `publish-v*` are protected and can only be updated through a reviewed pull request that passes its checks.

## Skipping CI

Maintainers and requested reviewers can skip checks that a change cannot affect, for example a documentation-only fix. Write the directive on its own line in a pull request comment:

| Directive | Effect |
| --- | --- |
| `skip-all` | Skips every workflow listed in `.github/ci-skip.json`. |
| `skip-<workflow>` | Skips one workflow by name, file name or alias, such as `skip-swift`, `skip-web-ci` or `skip-Web CI`. |
| `unskip-all` | Clears every skip directive. |
| `unskip-<workflow>` | Restores one workflow. |

- Free text may follow the directive, for example `skip-all: documentation only change`.
- A workflow may be named the way GitHub displays it, spaces included, so `skip-CI Lint` and `skip-lint` are the same directive. The longest name that matches wins and the words left over become the note.
- Directives are honored only from the repository owner, an organization member, a collaborator, or a requested reviewer. Bot comments are ignored.
- `CI Skip` cancels the runs in flight, reports the skipped checks as successful so the required checks stay satisfied, applies the `skip-ci` label, and edits one summary comment with the current decision.
- The whole comment thread is replayed on every comment, so the newest directive always wins.
- A directive expires as soon as a newer commit is pushed: it can only speak about the code its author had seen, and a check reported as successful would otherwise let the new commit merge unbuilt. `CI Skip` re-runs on every push to drop the `skip-ci` label and restore the checks, and the summary comment lists the directives that expired. Comment the directive again to skip the new commit as well.
- A maintainer can re-apply the current decision without a new comment from **Actions -> CI Skip -> Run workflow**, passing the pull request number.
- `.github/ci-skip.json` maps each workflow to the check names it publishes. `CI Checks` fails when the manifest drifts from the workflow files.

## Path-scoped checks

A platform workflow only runs its checks when the pull request touches the files it builds, so documentation changes are checked according to the owning path:

| Workflow | Runs when the pull request touches |
| --- | --- |
| `Swift Tests` | `mac/**`, `Makefile`, `.swiftformat`, `.github/**` |
| `Web CI` | `web/**`, `promo/**`, `docs/**`, `.github/**` |

- The `paths` field of `.github/ci-skip.json` owns the scopes, and a workflow that declares none always runs. `CI Lint`, `PR Quality Gates`, `CodeQL` and `Dependency Review` therefore run on every pull request. Repository hygiene and skill validation are part of `CI Checks`; the former `hygiene` and `skills` skip aliases are no longer used.
- Any change under `.github/` runs everything, because a change to CI must be proven against every platform.
- The jobs are skipped by a job condition instead of a workflow `paths:` filter, so a required check reports success rather than staying pending forever.
- A renamed file is matched under both its old and its new path, and the comparison ignores case.
