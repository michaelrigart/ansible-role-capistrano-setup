# Modernize ansible-role-capistrano-setup

**Status:** Implemented
**Merge request:** [pull request](https://github.com/michaelrigart/ansible-role-capistrano-setup/pulls?q=is%3Apr+head%3Afeat%2Fmodernize)
**Sign-off:** Michael, 2026-12-24: "I follow your recommendations"
**Date:** 2026-12-24
**Branch:** `feat/modernize`, from `origin/master` at `1162eaf`
**Size:** about 270 lines of non-test code, added plus deleted: the four task files (127 lines
today) are rewritten, plus small edits to `defaults` and `meta` and one new workflow. Tests come on
top, at about 130 lines.

## Summary

- **Goal.** The role works on ansible-core 2.21, on Ubuntu 24.04 and Debian 13, with its variables
  and tags unchanged.
- **Done when.** A real run on both systems gives a project the web server can read, and a second
  run changes nothing; the syntax check and `ansible-lint` are clean; CI runs all of it on every PR.
- **Your choices.** The role adds `a+x` to a home directory it creates; a home that already exists
  keeps its mode. CI also runs the role for real on both systems. The metadata names only Ubuntu
  24.04, Debian 13 and Ansible 2.21.
- **Changes a user notices.** New homes can be entered by others, `current` belongs to the project
  user, the placeholder is always `0644`, and normal output shows no password hashes.

## Mandate

- **Goal.** Make the role correct on ansible-core 2.21 for Ubuntu 24.04 and Debian 13, keeping its
  public variables, tags and behaviour except for the changes this spec names.
- **Done when.**
  1. `tests/run.sh` passes in an `ubuntu:24.04` and a `debian:trixie` container: every check under
     Testing holds, and the second run reports `changed=0` and `failed=0`.
  2. `ansible-playbook -i tests/inventory tests/test.yml --syntax-check` and `ansible-lint --strict
     --profile production` exit 0, and neither prints a deprecation warning of any kind.
  3. `.github/workflows/ci.yml` runs 1 and 2 on every pull request and is green on this one.
  4. The README names the supported versions, every behaviour change and how to run the tests.
- **May touch.** This repository only, on `feat/modernize`: `tasks/`, `defaults/`, `meta/`,
  `tests/`, `.github/workflows/ci.yml`, `README.md`, `.gitignore`, `docs/superpowers/`. Not
  `LICENSE`, not `master`, no other role's repository.
- **Increments.** One.
- **Dependencies.** For tests and CI only; the role itself gets none. Each was looked up at its
  registry on 2026-12-24 and is the intended one. If a pinned release proves broken, another patch
  release of the same minor version, at least seven days old, may replace it.
  - `ansible-core` 2.21.7, https://pypi.org/project/ansible-core/ (released 2026-11-30)
  - `ansible-lint` 26.11.1, https://pypi.org/project/ansible-lint/ (released 2026-11-25)
  - `cryptography` 50.0.2, https://pypi.org/project/cryptography/ (released 2026-09-30). Ansible
    needs this package anyway; the pin is there because 51.0.0 and later make `ansible-core` 2.21.7
    print a deprecation warning about its own code.
  - `actions/checkout` v7.0.1, https://github.com/actions/checkout (released 2026-07-20), pinned to
    commit `3d3c42e5aac5ba805825da76410c181273ba90b1`
  - The official Docker Hub images `ubuntu:24.04` and `debian:trixie`, by tag, as systems under
    test, with the `python3-venv` package from their own archives.
- **Pre-authorised actions.** None.
- **Decisions I expect to make without you.**
  1. The linter or CI reports something new: I fix the role. If a rule would force a behaviour
     change, I skip that rule on that line only, with the reason.
  2. A real run shows another difference caused by the current OS or Ansible: I restore the old
     outcome in the smallest way and name it in the README. If that needs a new variable, I keep the
     new default and document it instead.
  3. Actions is disabled on the repository: I park enabling it for you and finish the rest.

## What is wrong today

Checked on 2026-12-24 in containers of both systems, with ansible-core 2.21.7:

| Fault | Effect | Caught by lint or syntax check |
|---|---|---|
| `include:` was removed | nothing parses | yes |
| `{{ }}` inside `when` | lint failure | yes |
| New homes are `0750` (Ubuntu) or `0700` (Debian) | web server gets "Permission denied" | no |
| `file` follows symlinks since Ansible 2.5 | `current` belongs to root | no |
| A quoted `"yes"` in `createhomedir` or `upload_key` | the run stops on a non-boolean condition | no |
| Loop items are printed in full | password hashes appear in normal output | no |
| `tests/test.yml` loads `../../ansible-role-capistrano-setup` | another checkout is tested | no |

Key login with the role's `0750` `.ssh` and `0640` `authorized_keys` works on both systems, so those
modes stay.

## Design

### Tasks

- `tasks/main.yml` uses `ansible.builtin.import_tasks`. The tags stay `users`, `structure.yml` and
  `delete.yml`.
- All modules get their full names, loops use `loop`, modes are quoted strings and booleans are
  `true`/`false`. Task names start with a capital, as the linter requires.
- Every loop sets `loop_control.label` to the user name. This keeps the password hash out of normal
  output. A failed task and `-v` still print the whole item: hiding that needs `no_log`, which would
  also hide why creating a user failed.
- `item.createhomedir` and `item.upload_key` go through `| bool` in conditions, so quoted values
  keep working.

`tasks/users.yml` gets two new tasks. Before the users are created, a `stat` registers which homes
exist. After that, and before `.ssh`:

```yaml
- name: Let other users enter a new home directory
  ansible.builtin.file:
    path: '{{ item.item.home }}'
    state: directory
    mode: a+x
  loop: '{{ existing_homes.results }}'
  loop_control:
    label: '{{ item.item.username }}'
  when: item.item.createhomedir | bool and not item.stat.exists
```

The symbolic mode only adds the right to enter: `0700` becomes `0711` and `0750` becomes `0751`. A
home that already exists keeps its mode, so a home someone closed on purpose stays closed. If a run
stops between creating the user and this task, the next run sees an existing home and leaves it
closed; the README names the `chmod a+x` that opens it.

With `createhomedir: false` no task sets the mode of an existing home. If that home is missing, the
project directory task still creates it on the way, owned by the user with mode `0755`, as it does
today.

One exception to both, unchanged: when `project_directory` resolves to the home itself (empty or
`.`), the home is the project directory, so every run gives it `0755` and the user's ownership.

`tasks/structure.yml`:

- Three tasks create the project directory, `releases` and `shared`, as today. One loop over all
  three would go on to `releases` after the project directory was refused (Decisions made without
  you, 2).
- The timestamp comes from `ansible.builtin.command: date +%Y%m%d%H%M%S`, so it is still the
  server's own time.
- The three release tasks loop over the registered `stat` results, which carry their user in
  `item.item`, in place of indexing one list by the position in another.
- The `current` symlink is created with `follow: false`, so its owner is the project user. An
  existing `current` is never touched, as today.
- The placeholder page gets an explicit `0644`, because the linter refuses a task that leaves the
  mode open.

### Behaviour changes

The README names each of these:

1. A home directory the role creates gets `a+x`.
2. The `current` symlink the role creates belongs to the project user, not to root.
3. The placeholder page is always `0644`. With the usual umask of `022` it already was; with a
   stricter one, such as `077`, it was `0600`, which the web server cannot read.
4. Normal output shows user names in place of the whole user entry, password hash included.
5. The run stops when `.ssh`, the project directory, `releases`, `shared` or the new release
   directory is itself a symbolic link (Decisions made without you, 2).
6. A quoted `'no'` or `'false'` in `createhomedir` or `upload_key` means no, and `y` and `t` no
   longer mean yes (Decisions made without you, 3).

### Metadata

`meta/main.yml` lists Ubuntu `noble` and Debian `trixie`, sets `min_ansible_version: '2.21'` and
replaces `categories` with `galaxy_tags`. The Galaxy name does not change. These fields are
information only: Ansible does not refuse other versions.

### CI

`.github/workflows/ci.yml` runs on `pull_request` with `contents: read` and two jobs:

- **lint** installs `tests/requirements.txt`, then runs the syntax check and `ansible-lint --strict
  --profile production`, with `--offline` added (Decisions made without you, 1). Each also fails the
  job when its output holds a deprecation warning, in Ansible's form (`DEPRECATION WARNING`) or
  Python's (`DeprecationWarning`).
- **run** starts `tests/run.sh` in a container, once for `ubuntu:24.04` and once for
  `debian:trixie`.

The Python packages are pinned in `tests/requirements.txt` alone.

## Testing

`tests/run.sh` is the one entry point, the same locally and in CI:

```
docker run --rm -v "$PWD:/role:ro" debian:trixie /role/tests/run.sh
```

It installs the pinned Ansible, prepares the starting state, runs `tests/test.yml` twice under umask
`077` and fails on any failed check, on a deprecation warning in either form, on the test password
hash in the output, or on a second run that is not `changed=0`. The playbook refuses to run outside
a container, because it creates and deletes users. It loads the role from its own checkout. The
strict umask shows any file or directory whose mode the role leaves open.

| Case | Must hold |
|---|---|
| User with a new home and a placeholder | home is `0751` on Ubuntu and `0711` on Debian; `www-data` reads the page through `current`; the page is `0644`; `current` belongs to the user |
| Same fields as quoted `"yes"`, no placeholder | home as above; `.ssh` is `0750` and `authorized_keys` `0640`, both the user's; `current` points to an empty initial release |
| `createhomedir: true`, existing `0700` home | stays `0700`; the project structure exists |
| `createhomedir: false`, existing `0750` home | stays `0750`, no `.ssh`; the project structure exists |
| User in `capistrano_setup_users_deleted` | user and home are gone |
| `.ssh`, the project directory, `releases`, `shared` or the new release directory (with a fixed `date`) is a link to a directory of root, each on its own | the run fails; that directory keeps its owner and mode and stays empty |
| Quoted `'no'` in `createhomedir` with `upload_key: true`, and in `upload_key` with `createhomedir: true` | no `.ssh` in either home |
| A list inside `capistrano_setup_users` or `capistrano_setup_users_deleted` | its entries count as entries of the outer list |
| The fields of a user | groups, shell, comment, password and `authorized_keys` are as given; a password the user changed stays with `on_create` |

Each behaviour fix passes the revert check: undo it, see its case fail, restore it.

## Alternatives rejected

- **Leave homes closed and document it.** Every new host returns a 403 until the playbook opens the
  home.
- **An optional `home_mode` field.** One more public variable, and the default would still be wrong.
- **A fixed home mode such as `0711` or `0755`.** It would override what the system or an
  administrator chose for the other bits.
- **Opening every home with `createhomedir: true`.** It would undo a home closed on purpose, on
  every run.
- **Molecule for the real runs.** Several more dependencies for what one short script does.

## Not included

- `--check` on a host without the project still stops at the initial release, as it does today.
- Fields that are required today stay required.
- Publishing to Galaxy.

## Risks

- **Other local users can enter a new home.** They reach whatever its own modes allow, as on older
  releases. The README says so, and that a home closed after the first run stays closed, unless
  `project_directory` resolves to the home itself.
- **A later image or package changes behaviour.** The images are used by tag, so the next PR's CI
  shows it.

## Decisions made without you

1. **`ansible-lint` runs with `--offline`, so not with the exact command of done-when 2.** Without
   the flag, `ansible-lint` 26.11.1 stops before it lints anything. It wants a full Galaxy name
   without a hyphen, but `meta/main.yml` gives neither a role name nor a usable namespace, and from
   the folder it derives `role-capistrano-setup`. That happens in every checkout, so in CI too.
   - Options: (a) add `--offline`; (b) set a hyphen-free `role_name` and a `namespace` in
     `meta/main.yml`, which would rename the role on Galaxy and break playbooks that use
     `MichaelRigart.capistrano-setup`; (c) switch the `role-name` rule off for the whole repository;
     (d) put `offline: true` in an `.ansible-lint` file, which keeps the exact command but is a file
     outside May touch.
   - Taken: (a). Every lint rule still runs, and done-when 2 and 3 count as met only with this flag
     added. What it skips is the name check, installing the role and its requirements into a cache
     (it has none), and refreshing the bundled schemas.
   - Yours at the merge: accept this, or overrule it with (b) or (d).
   - To reverse: apply (b) or (d) and drop the flag from `tests/lint.sh`.
2. **The directory tasks refuse links again, as on Ansible 2.2.** Since Ansible 2.5 the `file`
   module follows a symbolic link by default. A project user, or an application running as that
   user, can replace `shared` with a link to a directory of root; the next run then gives that
   directory to the user. For `/etc` that leads to root. Reproduced in a container on 2026-12-24.
   - Options: (a) `follow: false` on every task that creates a directory in the project or `.ssh`;
     (b) leave it and name it as a known risk; (c) run these tasks as the project user, so that a
     link reaches nothing the user could not reach already.
   - Taken: (a), as the mandate's second expected decision says: it restores the old outcome. A
     refused project directory also stops the run before `releases` and `shared`, because they are
     separate tasks. The cost: a host where an administrator linked one of these directories, for
     example `shared` to another disk, now stops with "already exists as a link". A bind mount works
     in its place.
   - What it does not cover, on 2.2 or now: a link higher up in a nested `project_directory` such as
     `sites/app`, a link at a `project_directory` written with a trailing `/` or `/.`, and a link to
     a directory in the place of `authorized_keys` or, in a release directory the user made in
     advance, of the placeholder page. Only (c) closes all of these. It changes who creates the
     directories, breaks homes the user cannot write to, and needs the `acl` package when Ansible
     does not log in as root, so it is a change of its own. The README says that the role trusts its
     project users.
   - To reverse: drop `follow: false` from the directory tasks.
3. **A quoted `'no'` means no.** The old conditions took any text as yes, so `createhomedir: 'no'`
   with `upload_key: 'yes'` still managed `authorized_keys`. With `| bool` it does not, and a host
   set up that way keeps the keys it has. For the same reason `y` and `t` no longer count as yes:
   Ansible prints a deprecation warning, the home stays closed and no key is uploaded.
   - Options: (a) let it mean no; (b) keep reading every text as yes.
   - Taken: (a). It is what the value says, and the `user` module always read it that way. The
     README names the accepted values and this effect.
   - To reverse: let any text but the empty one count as yes in those conditions, and leave `true`
     and `false` as they are.
4. **A list of lists keeps working.** `with_items` flattened one level and `loop` does not.
   `tasks/main.yml` passes each task file its list through `flatten(levels=1, skip_nulls=false)`, so
   an empty entry still stops the run in place of being skipped. This only keeps what worked.
