#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
log=$(mktemp "${TMPDIR:-/tmp}/lint.XXXXXX")

check() {
  "$@" 2>&1 | tee "$log"
  if grep -Eiq 'deprecation ?warning' "$log"; then
    echo "FAILED: the output holds a deprecation warning" >&2
    exit 1
  fi
}

check ansible-playbook -i tests/inventory tests/test.yml --syntax-check
check ansible-lint --offline --strict --profile production
