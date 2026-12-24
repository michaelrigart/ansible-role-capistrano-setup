Ansible Capistrano setup Role
=============================

An ansible role for creating the default project structure when using Capistrano as your application deployment tool.
This role will create a new system user / group for your deployment as well as set the default application structure for
Capistrano and put a placeholder page in an initial release.

For more information on Capistrano, [visit the Capistrano website](http://www.capistranorb.org)

Requirements
------------

* ansible-core 2.21
* Ubuntu 24.04 or Debian 13

These are the versions the role is tested with. The role only uses modules that come with ansible-core.

Role Variables
--------------

```yaml
capistrano_setup_users: list holding a dictionary that has all the information for your project creation. The dictionary
    holds the following fields:
      - name: name of the project or some extra information you want to put in the users comment field
        username: project username
        password: password for the project user
        update_password: update the user password
        uid: user id
        groups: list of groups the user belongs to
        home: path of the users home directory
        createhomedir: indicate if you want to create the home directory. Other users can enter a home directory created
            this way, but not list it, so that the web server can reach the project. If this is off and the home
            directory is missing, creating the project directory also creates the home directory, with mode 0755
        shell: user shell
        pub_key: public key to use when deploying through capistrano
        upload_key: indicate if you want to upload the public key
        project_directory: possible subdirectory inside the users home directory for your project structure
        placeholder: placeholder file so you can have a dummy deployment when your project is not deployed yet
capistrano_setup_users_deleted: list holding a dictionary of projects you wish to remove. The dictionary has the following
    fields:
      - name: name of the user you want to remove
        remove: indicate if you want to remove the users home directory
```

Example Playbook
-------------------------

```yaml
- hosts: servers
  roles:
     - { role: MichaelRigart.capistrano-setup, become: true }
```

Changes in behaviour
--------------------

Compared to the versions of this role for Ansible 2.2:

* New home directories are closed to other users on Ubuntu 24.04 and Debian 13, so the web server could not reach a
  project inside them. When the role creates a home directory, it now adds the right to enter it (`a+x`). Other local
  users can then reach whatever the modes inside the home directory allow.
* A home directory that already exists keeps its mode. If the web server cannot reach a project in it, for example
  because the first run stopped halfway, open it yourself with `chmod a+x <home>`. If you close a home directory after
  the first run, it stays closed. The exception is a `project_directory` that is empty or `.`: the home directory is
  then the project directory itself, and every run gives it mode `0755`.
* The `current` symlink that the role creates belongs to the project user, not to root.
* The placeholder page always gets mode `0644`, whatever the umask on the server is.
* The run stops with "already exists as a link" when `.ssh`, the project directory, `releases`, `shared` or the new
  release directory is a symbolic link. Following such a link would give its target, which can be any directory on the
  server, to the project user. To keep one of these directories on another disk, use a bind mount.
* `createhomedir` and `upload_key` take `true` and `false`, or `yes` and `no`, quoted or not. Any other text used to
  count as yes; now a quoted `no` means no, and `y` and `t` no longer mean yes. With `createhomedir: 'no'` the role no
  longer updates `authorized_keys`, so a key that is already there stays valid until you remove it.
* The normal output shows user names in place of the whole user entry, which includes the password hash. A failed task
  and `-v` still show the whole entry.

Security
--------

The role works as root inside directories that belong to the project users, so it trusts those users. It refuses the
links named above, but not every link they could make: a link higher up in a nested `project_directory` such as
`sites/app`, a link at a `project_directory` written with a trailing `/` or `/.`, and a link to a directory in the place
of `authorized_keys` or of the placeholder page are still followed.

Tests
-----

The tests create and delete users, so they only run in a container. This runs the role for real; use `ubuntu:24.04` for
the other supported system:

```sh
docker run --rm --volume "$PWD:/role:ro" debian:trixie /role/tests/run.sh
```

The syntax check and the linter run on your own machine, with Python 3.12 or newer:

```sh
python3 -m venv /tmp/capistrano-setup
/tmp/capistrano-setup/bin/pip install --requirement tests/requirements.txt
PATH="/tmp/capistrano-setup/bin:$PATH" tests/lint.sh
```

Every pull request runs both.

License
-------

GPLv3

Author Information
------------------

Michaël Rigart <michael@netronix.be>
