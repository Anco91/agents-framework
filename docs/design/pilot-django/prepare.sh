#!/usr/bin/env bash
# Prepare a disposable, unconnected pilot. No providers or dependency installs.
set -eu
die() { printf 'pilot: %s\n' "$*" >&2; exit 2; }
here=$(CDPATH='' cd -- "$(dirname "$0")" && pwd -P)
framework=$(CDPATH='' cd -- "$here/../../.." && pwd -P)
[ "$#" -ge 1 ] && [ "$#" -le 2 ] || die 'usage: prepare.sh <new-absolute-directory> [--approve]'
case "$1" in /*) ;; *) die 'destination must be absolute' ;; esac
case "${2:-}" in ''|--approve) ;; *) die 'unknown option' ;; esac
[ "${AGENTS_FW_ORCHESTRATED:-}" != 1 ] || die 'an agent cannot prepare or approve the pilot'
[ ! -e "$1" ] && [ ! -L "$1" ] || die 'destination must be new'
parent=$(CDPATH='' cd -- "$(dirname "$1")" && pwd -P) || die 'parent must exist'
destination=$parent/$(basename "$1")
case "$destination/" in "$framework/"*) die 'destination must be outside framework checkout' ;; esac
mkdir "$destination"
cp -R "$here/seed/." "$destination/"
git -C "$destination" init -q
git -C "$destination" symbolic-ref HEAD refs/heads/main
git -C "$destination" config user.name 'Factory pilot'
git -C "$destination" config user.email 'pilot@localhost'
bash "$framework/init.sh" install "$destination"
cd "$destination"
if [ "${2:-}" = --approve ]; then
  bash .agents-fw/scripts/design-gate.sh approve --confirm
fi
git add -A
git commit -qm 'chore: seed documentary collection pilot'
printf 'Pilot prepared: %s\n' "$destination"
