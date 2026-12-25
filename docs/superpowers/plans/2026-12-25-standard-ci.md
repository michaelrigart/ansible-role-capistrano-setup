# Standard CI for capistrano-setup

> **For agentic workers:** the line's own session does these tasks in order (superpowers:executing-plans);
> they are small and build on each other. Steps use checkboxes for tracking.

**Goal:** the role runs the standard CI of the 26 roles and is ready to publish on Galaxy from a tag.

**Spec:** [One standard CI and Galaxy release for the 26 roles](https://github.com/michaelrigart/ansible-role-aliases/blob/609a894b6ab9e0be755699931f11b58093425dab/docs/superpowers/specs/2026-12-25-standard-ci-design.md),
step 5, in `michaelrigart/ansible-role-aliases`

**Status:** In progress

## What is special here

- `tests/run.sh` runs inside the container today. It becomes `tests/cases.sh`, byte for byte, with its
  refusal to run outside a container. A new `tests/run.sh <image>` starts the container from the host.
- Galaxy refuses the current description: it is longer than 255 characters.
- `tests/requirements.txt` already holds the spec's versions. The tests need only ansible-core.
- `tests/test.yml` is the only YAML file directly in `tests/`, so nothing moves.

## Global constraints

- `.github/workflows/ci.yml`, `tests/lint.sh` and `.ansible-lint` equal those of
  `michaelrigart/ansible-role-aliases` byte for byte: its `main`, or `feat/standard-ci` until that merges.
- `tasks` and `defaults` do not change. A fault in the role itself is parked, not fixed.
- No dependency beyond the spec's. Nothing in this plan pushes a tag.

## Task 1: The lint contract

**Depends on:** nothing

**Files:** create `.ansible-lint`; replace `tests/lint.sh`

- [ ] **Step 1:** Copy both files from aliases. `git hash-object` gives the same ids as there.
- [ ] **Step 2:** `tests/lint.sh` exits 0 and prints that profile `production` passed. Then three checks,
  each on its own and restored before the next:
  - a second playbook `tests/broken.yml` with an unknown play key, and a stand-in `ansible-lint` first on
    the `PATH` that exits 0, so that only the syntax check can fail: non-zero;
  - a task without a name in `tests/test.yml`: the syntax check passes and `ansible-lint` fails;
  - a stand-in `ansible-lint` that prints `[DEPRECATION WARNING]: x` and exits 0: exit 1 with the `FAILED`
    line.
- [ ] **Step 3:** Commit: `Lint every test playbook with the shared settings`

## Task 2: One entry point for the tests

**Depends on:** nothing

**Files:** rename `tests/run.sh` to `tests/cases.sh` with `git mv`; create `tests/run.sh`; modify the
Tests section of `README.md`

**Interfaces:** produces `tests/run.sh <image>`, run on the host, exit 0 only when every case passes in a
fresh container of that image. Without an image it prints `usage: tests/run.sh <image>` and fails.

- [ ] **Step 1:** Rename, without a change to the content.
- [ ] **Step 2:** Write `tests/run.sh` as in aliases: `docker run --rm`, the role mounted read-only at
  `/role`, running `/role/tests/cases.sh`.
- [ ] **Step 3:** Run it for `ubuntu:24.04` and `debian:13`: both end with `PASSED`, exit 0. The README
  shows this command.
- [ ] **Step 4:** Each on its own and restored before the next:
  - in `tests/test.yml`, expect mode `700` instead of `755` for `/home/web/app`: `run.sh` exits non-zero
    at `Check modes and owners`;
  - `tests/run.sh` without an argument: usage, non-zero;
  - `tests/cases.sh` on the host: it refuses to run, non-zero.
- [ ] **Step 5:** Commit: `Start the role's tests from the host`

## Task 3: The workflow

**Depends on:** Tasks 1 and 2 (it calls both scripts)

**Files:** replace `.github/workflows/ci.yml`

- [ ] **Step 1:** Copy the file from aliases. `git hash-object` gives the same id as there.
- [ ] **Step 2:** `tests/lint.sh` passes with it.
- [ ] **Step 3:** Commit: `Run the standard CI and publish from a version tag`

## Task 4: Metadata and README

**Depends on:** nothing

**Files:** modify `meta/main.yml`, `README.md`

- [ ] **Step 1:** Add `namespace: michaelrigart` as the first key of `galaxy_info`, shorten the
  description to under 255 characters, and use `michaelrigart.capistrano-setup` in the README's example.
- [ ] **Step 2:** Galaxy's importer 0.4.45, in scratch, loads the role: name `capistrano-setup`, namespace
  `michaelrigart`, no error. With the `meta/main.yml` of `origin/main` it refuses the description.
  `MichaelRigart.` appears nowhere in `README.md`, `meta` or `tests`.
- [ ] **Step 3:** `tests/lint.sh` passes.
- [ ] **Step 4:** Commit: `Publish under the michaelrigart namespace`

## Task 5: On GitHub

**Depends on:** Tasks 1 to 4, the final review and Codex's approval

- [ ] **Step 1:** Compare the copied files with aliases again, then push and open the PR with the table
  below, a link to the spec and the hold "until aliases v1.0.0 is published and the shared files still
  match". `lint`, both `role` jobs and `ci` are green; `publish` is skipped.
- [ ] **Step 2:** Once the `publish` job of `v1.0.0` in aliases is green and the files still match its
  `main`, lift the hold.

## Old and new

| Today | Where it runs now |
|---|---|
| Syntax check of `tests/test.yml` | `tests/lint.sh`, every playbook in `tests/` |
| `ansible-lint`, profile `production`, strict, offline | the same, set in `.ansible-lint` |
| No deprecation warning in either | the same |
| `tests/run.sh` inside `ubuntu:24.04` and `debian:trixie` | `tests/cases.sh`, unchanged, started by `tests/run.sh` in `ubuntu:24.04` and `debian:13` (the same release) |
| The run prints no deprecation warning and no password hash | the same, in `tests/cases.sh` |
| On pull requests | the same, and on pushes to `main` and version tags |
