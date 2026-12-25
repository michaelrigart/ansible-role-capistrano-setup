#!/usr/bin/env bash
set -euo pipefail

if [[ ! -e /.dockerenv && ! -e /run/.containerenv ]]; then
  echo "These tests create and delete users. Run them in a container, as the README shows." >&2
  exit 1
fi

role=$(cd "$(dirname "$0")/.." && pwd)
log=$(mktemp)

fail() {
  echo "FAILED: $1" >&2
  exit 1
}

playbook() {
  (umask 077 && ansible-playbook -i "$role/tests/inventory" "$role/tests/test.yml" "$@") 2>&1 | tee "$log"
}

play() {
  playbook "$@"
  if grep -Eiq 'deprecation ?warning' "$log"; then fail "the output holds a deprecation warning"; fi
  if grep -q testsalt "$log"; then fail "the output holds a password hash"; fi
}

unchanged() {
  grep -Eq 'changed=0 .*failed=0' "$log"
}

refuses_link() {
  local tag=$1 task=$2 path=$3
  if [[ -e $path ]]; then mv "$path" /tmp/saved; fi
  ln -s /srv/elsewhere "$path"
  if playbook --tags "$tag"; then fail "the role accepted a link at $path"; fi
  [[ $(grep '^TASK' "$log" | tail -n 1) == *" : $task]"* ]] || fail "another task than '$task' stopped the run"
  [[ $(stat --format '%a %U:%G' /srv/elsewhere) == '700 root:root' ]] || fail "the role changed the target of $path"
  [[ -z $(ls -A /srv/elsewhere) ]] || fail "the role wrote to the target of $path"
  rm "$path"
  if [[ -e /tmp/saved ]]; then mv /tmp/saved "$path"; fi
}

export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq --no-install-recommends python3-venv >/dev/null
python3 -m venv /tmp/venv
/tmp/venv/bin/pip install --quiet --requirement "$role/tests/requirements.txt"
export PATH=/tmp/venv/bin:$PATH ANSIBLE_NOCOLOR=1

useradd --create-home removed
install -d -m 0700 -o 2003 -g 2003 /home/closed
install -d -m 0750 -o 2004 -g 2004 /srv/managed
install -d -m 0755 -o 2004 -g 2004 /srv/managed/app{,/releases,/releases/20200101000000}
echo deployed > /srv/managed/app/releases/20200101000000/index.html
chmod 0600 /srv/managed/app/releases/20200101000000/index.html
ln -s /srv/managed/app/releases/20200101000000 /srv/managed/app/current
chown -hR 2004:2004 /srv/managed/app

play --tags defaults
unchanged || fail "the role changed something with its defaults"

play
grep -Eq 'changed=[1-9]' "$log" || fail "the role did not run"
usermod --password '*' web
play
unchanged || fail "the second run changed something"

userdel --remove web
useradd --create-home removed

play --tags users
id web || fail "--tags users did not create the user"
[[ ! -e /home/web/app ]] || fail "--tags users created the project"

play --tags structure.yml
[[ -e /home/web/app/current ]] || fail "--tags structure.yml did not create the project"
id removed || fail "--tags structure.yml deleted a user"

play --tags delete.yml
if id removed; then fail "--tags delete.yml did not delete the user"; fi

install -d -m 0700 /srv/elsewhere
refuses_link users 'Create .ssh directory' /home/web/.ssh
refuses_link structure.yml 'Create project directory' /home/web/app
refuses_link structure.yml 'Create capistrano releases directory' /home/web/app/releases
refuses_link structure.yml 'Create capistrano shared directory' /home/web/app/shared
printf '#!/bin/sh\necho 20300101000000\n' > /usr/local/bin/date
chmod +x /usr/local/bin/date
rm /home/web/app/current
refuses_link structure.yml 'Create initial release' /home/web/app/releases/20300101000000

echo "PASSED"
