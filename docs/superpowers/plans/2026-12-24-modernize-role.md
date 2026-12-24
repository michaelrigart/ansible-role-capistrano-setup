# Modernize the role: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan
> task by task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Status:** Implemented, [pull request](https://github.com/michaelrigart/ansible-role-capistrano-setup/pulls?q=is%3Apr+head%3Afeat%2Fmodernize). This plan is done; do not run it again.

**Goal:** The role works on ansible-core 2.21 on Ubuntu 24.04 and Debian 13, proven by a real run and
CI.

**Architecture:** A test playbook and one script describe the wanted end state first, and fail on
today's role. Then the task files are rewritten until it passes on both systems. The workflow only
calls the same two scripts a person runs locally.

**Tech Stack:** Ansible (built-in modules only), Bash, Docker, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-24-modernize-role-design.md`

## Global Constraints

- Variables and the tags `users`, `structure.yml` and `delete.yml` keep their names and meaning.
- The role uses `ansible.builtin` modules only and gets no dependency.
- `tests/requirements.txt` is the only place with Python versions: `ansible-core==2.21.7`,
  `ansible-lint==26.11.1`, `cryptography==50.0.2`.
- `actions/checkout` is pinned to `3d3c42e5aac5ba805825da76410c181273ba90b1` (v7.0.1).
- A deprecation warning is any output that matches `deprecation ?warning`, ignoring case.
- No linter rule is skipped for a file or the repository.
- All tasks are small and build on each other, so the line's own session does them in order.

## Review Focus

1. Both lists empty, the role's defaults: the role runs and changes nothing. Task 1, play 2, run on
   its own by `run.sh`.
2. The home is missing with `createhomedir: false`: the home is created `0755` and the user's, also
   when `project_directory` is empty. Task 1, users `bare` and `flat`.
3. A playbook that selects the role's tags still finds them. Task 1, `run.sh`.
4. A project with a deployed release: `current`, the page and its mode stay, and no release is added.
   Task 1, user `managed`.
5. `upload_key: true` with `createhomedir: 'no'`, quoted: no `.ssh` appears. Task 1, user `managed`.

---

### Task 1: The real run, failing on today's role

**Depends on:** nothing

**Files:**
- Create: `tests/requirements.txt`, `tests/run.sh` (executable), `tests/files/index.html`,
  `tests/files/deploy.pub` (a made-up public key)
- Rewrite: `tests/test.yml`, `tests/inventory`

**Interfaces:**
- Produces: `tests/run.sh`, no arguments, run as root in a container with the checkout mounted
  read-only at any path; exit 0 means every case holds.
- Produces: `tests/test.yml`, used with `-i tests/inventory`; loads the role as
  `{{ playbook_dir | dirname }}`.

- [x] **Step 1: Write `tests/test.yml`** with three plays:
  1. On `all`: asserts that `ansible_facts.virtualization_type` is `docker`, `podman`, `container` or
     `containerd`, with a message that names the README, then adds the host to the group `containers`
     with `group_by`, which counts as no change. The play has `tags: always`.
  2. On `containers`: the role with its defaults. The play has `tags: defaults`.
  3. On `containers`: the role with these users, then `post_tasks` that check the end state.

  `tests/inventory` declares `containers` as an empty group. Whatever tags are skipped, a host that did
  not pass the first play is in no group the role runs on.

  | User | uid | home | createhomedir | upload_key | project_directory | Other |
  |---|---|---|---|---|---|---|
  | `web` | 2001 | `/home/web` | `true` | `true` | `app` | `placeholder: index.html`, `groups: [adm]` |
  | `quoted` | `'2002'` | `/home/quoted` | `'yes'` | `'yes'` | `app` | |
  | `closed` | 2003 | `/home/closed` | `true` | `false` | `app` | |
  | `managed` | 2004 | `/srv/managed` | `'no'` | `true` | `app` | `placeholder: index.html` |
  | `flat` | 2005 | `/srv/flat` | `false` | `false` | `''` | |
  | `bare` | 2006 | `/srv/bare` | `'no'` | `false` | `app` | |

  All have `name: <username> project`, `shell: /bin/bash`, `pub_key: deploy.pub`, `update_password:
  on_create`, `password: "{{ '$6$testsalt$' ~ 'x' * 86 }}"`, and `groups: []` unless given.
  `capistrano_setup_users_deleted` holds `removed` with `remove: true`.

  Modes and owners, from `stat --format '%a %U:%G'`, one task that fails on any difference:

  | Path | Must be |
  |---|---|
  | `/home/web`, `/home/quoted` | `751` on Ubuntu, `711` on Debian, the user's |
  | `/home/web/app`, its `releases`, `shared` and `current/` | `755 web:web` |
  | `/home/web/app/current` | `777 web:web` (the link itself) |
  | `/home/web/app/current/index.html` | `644 web:web` |
  | `/home/quoted/.ssh` | `750 quoted:quoted` |
  | `/home/quoted/.ssh/authorized_keys` | `640 quoted:quoted` |
  | `/home/closed`, `/home/closed/app` | `700`, `755`, both `closed:closed` |
  | `/srv/managed`, `/srv/managed/app` | `750`, `755`, both `managed:managed` |
  | `/srv/managed/app/current/index.html` | `600 managed:managed` |
  | `/srv/flat`, `/srv/flat/releases` | `755 flat:flat` |
  | `/srv/bare`, `/srv/bare/app` | `755 bare:bare` |

  Further checks: `runuser -u www-data -- cat /home/web/app/current/index.html` prints
  `tests/files/index.html`; `/home/quoted/app/current` links to `/home/quoted/app/releases/` plus 14
  digits, and that directory is empty; `/srv/managed/app/current` still links to
  `releases/20200101000000`, the only release there, and its page still reads `deployed`;
  `/srv/managed/.ssh` and `/home/removed` do not exist; `getent passwd removed` exits 2.

- [x] **Step 2: Write `tests/run.sh`**, with `set -euo pipefail`, in this order:
  1. Exit 1 with a message unless `/.dockerenv` or `/run/.containerenv` exists, before anything else.
  2. Install `python3-venv` with apt and `tests/requirements.txt` into a virtual environment in
     `/tmp`.
  3. Starting state: user `removed` with a home; `/home/closed` `0700` owned by 2003;
     `/srv/managed` `0750` owned by 2004, with `app/releases/20200101000000/index.html` (`deployed`,
     `0600`) and `app/current` linking to that release, all owned by 2004.
  4. The playbook with `--tags defaults`: its recap must hold `changed=0` and `failed=0`.
  5. The playbook twice, under umask `077`, output shown and kept. Exit 1 on a failed run, on a
     deprecation warning, or on `testsalt` in the output.
  6. Exit 1 unless the first run's recap shows at least one change, which proves the role plays ran, and
     the second run's holds `changed=0` and `failed=0`.
  7. The tags, by effect: delete user `web` with its home and create `removed` again. After `--tags
     users`, `web` exists without `/home/web/app`; after `--tags structure.yml`,
     `/home/web/app/current` exists and `removed` still does; after `--tags delete.yml`, `removed` is
     gone.

- [x] **Step 3: See it fail on today's role.**

  Run: `docker run --rm -v "$PWD:/role:ro" debian:trixie /role/tests/run.sh`
  Expected: exit 1 with `'ansible.builtin.include' action plugin has been removed`.

- [x] **Step 4: Commit** as `Test the role with a real run in a container`.

### Task 2: The role

**Depends on:** Task 1 (`tests/run.sh`, `tests/test.yml`)

**Files:**
- Rewrite: `tasks/main.yml`, `tasks/users.yml`, `tasks/structure.yml`, `tasks/delete.yml`
- Modify: `meta/main.yml` (platforms `noble` and `trixie`, `min_ansible_version: '2.21'`,
  `galaxy_tags`), `defaults/main.yml` (final newline)
- Create: `tests/lint.sh` (executable)

**Interfaces:**
- Produces: `tests/lint.sh`, no arguments, needs the packages of `tests/requirements.txt` on `PATH`.
  It runs the syntax check of `tests/test.yml` and `ansible-lint --offline --strict --profile production` (spec, Decisions 1) from
  the role's root, and exits 1 if either fails or prints a deprecation warning.

- [x] **Step 1: Write `tests/lint.sh`** and see it fail on today's role.
- [x] **Step 2: Rewrite the task files** as the spec's Tasks section says. Order in `users.yml`:
  groups, `stat` of the homes (registered as `existing_homes`), users, `a+x`, `.ssh`, keys. Order in
  `structure.yml`: directories, timestamp (`release_time`), `stat` of `current` (`active_projects`),
  release, link, placeholder.
- [x] **Step 3: Update `meta/main.yml` and `defaults/main.yml`.**
- [x] **Step 4: Run `tests/lint.sh`.** Expected: exit 0, `0 failure(s), 0 warning(s)`.
- [x] **Step 5: Run `tests/run.sh` on both images.** Expected: exit 0 on each.
- [x] **Step 6: Commit** as `Bring the role up to date with ansible-core 2.21`.
- [x] **Step 7: Revert checks,** in copies outside the checkout. Each must make the named check fail:

  | Undo | Fails |
  |---|---|
  | the `a+x` task | `/home/web` mode |
  | `a+x` replaced by `0711` | `/home/web` mode on Ubuntu |
  | `not item.stat.exists` on that task | `/home/closed` mode |
  | `follow: false` | `/home/web/app/current` owner |
  | `mode: '0644'` on the placeholder | `index.html` mode |
  | `\| bool` on `createhomedir` for the `a+x` task | `/srv/bare` mode and owner |
  | `\| bool` on `createhomedir` for `.ssh` and the key | `/srv/managed/.ssh` exists |
  | `\| bool` on `upload_key` | the run itself, on user `quoted` |
  | `loop_control` on the users task | `testsalt` in the output |
  | `not item.stat.exists` on the release task | the releases of `managed`: two in place of one |
  | `not item.stat.exists` on the link or the placeholder task | the run itself: there is no new release |
  | the tags of two imports swapped | the check of the tags by effect |
  | `group_by` | the first run's recap |
  | the first play skipped with `--skip-tags always` | nothing runs on any host |
  | the `[]` defaults | the `--tags defaults` run |
  | `cryptography==50.0.2` replaced by `51.0.1` | `tests/lint.sh` |

### Task 3: CI

**Depends on:** Task 1 (`tests/run.sh`), Task 2 (`tests/lint.sh`)

**Files:**
- Create: `.github/workflows/ci.yml`

- [x] **Step 1: Write the workflow:** on `pull_request`, `permissions: contents: read`, both jobs on
  `ubuntu-24.04`, checkout without persisted credentials.
  - `lint`: installs `tests/requirements.txt` into a virtual environment under `$RUNNER_TEMP`, puts it
    on `PATH`, runs `tests/lint.sh`.
  - `run`: matrix `image: ['ubuntu:24.04', 'debian:trixie']`, `fail-fast: false`, runs the README's
    `docker run` command with the image passed through `env`.
- [x] **Step 2: Run `tests/lint.sh`.** Expected: exit 0; ansible-lint reads workflow files too.
- [x] **Step 3: Commit** as `Run lint and the real run on every pull request`.

The proof is the green run on the pull request itself (the spec's done-when 3).

### Task 4: README and records

**Depends on:** Task 2, Task 3

**Files:**
- Modify: `README.md`, the spec's and this plan's Status

- [x] **Step 1: Update the README:** a Requirements section (ansible-core 2.21, Ubuntu 24.04, Debian
  13); on `createhomedir`, that a new home can be entered by others; a section with the spec's four
  behaviour changes, the `chmod a+x` for a home that stayed closed, and the `project_directory`
  exception; a Tests section with the two commands and that they need a container.
- [x] **Step 2: Run both commands exactly as the README gives them.** Expected: exit 0.
- [x] **Step 3: Commit** as `Document the supported versions, changes and tests`.
- [x] **Step 4: After the reviews, in the final commit,** set the spec and this plan to
  `Implemented` with the pull request's link once it exists.

### Task 5: Fixes from the reviews

**Depends on:** Task 1, Task 2 (spec, Decisions made without you, 2 to 4)

**Files:**
- Modify: `tasks/main.yml`, `tasks/users.yml`, `tasks/structure.yml`, `tasks/delete.yml`,
  `tests/run.sh`, `tests/test.yml`, `README.md`

- [x] **Step 1: Extend the tests** and see them fail on the role of Task 2: user `bare` and the
  deleted user sit in an inner list; `closed` gets `upload_key: 'no'` and must have no `.ssh`; the
  groups, shell, comment, password and `authorized_keys` of a user are as given; the password of
  `web` is changed between the two runs and stays; and `.ssh`, `app`, `releases`, `shared` and the new
  release directory, each replaced by a link to a `0700` directory of root, stop the run with
  `already exists as a link` and leave that directory as it was.
- [x] **Step 2: Change the role:** three separate directory tasks; `follow: false` on every task that
  creates a directory in the project or `.ssh`; `tasks/main.yml` passes `capistrano_setup_projects`
  and `capistrano_setup_removals`, flattened by one level, to the task files.
- [x] **Step 3: Update the README** with behaviour changes 5 and 6 of the spec, what the link refusal
  does not cover, and Python 3.12 for the linter.
- [x] **Step 4: Run `tests/lint.sh`, and `tests/run.sh` on both images.** Expected: exit 0.
- [x] **Step 5: Revert checks:** each `follow: false`, `groups`, `shell` and `update_password` on the
  users task. Each must fail the check that names it.
