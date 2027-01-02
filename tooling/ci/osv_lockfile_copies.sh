#!/usr/bin/env bash
# Copies each committed Gradle lockfile osv-scanner would pass over to
# <out>/<its path>/gradle.lockfile (supply-chain.yml, `osv`). The scanner
# goes by the file's name, knows only gradle.lockfile and
# buildscript-gradle.lockfile, and says nothing of any other: the
# classpath of the build's own plugins (settings-gradle.lockfile) was
# never looked at. osv-build-plugins.toml goes beside each copy, so what
# it accepts holds for the plugins alone, never for what the app ships.
#
# Usage: osv_lockfile_copies.sh <out>   (from the repository's root)
set -euo pipefail
out="${1:?}"
git ls-files '*.lockfile' | while read -r lock; do
  case "$(basename "$lock")" in
    gradle.lockfile | buildscript-gradle.lockfile) continue ;;
  esac
  copy="$out/${lock%.lockfile}"
  mkdir -p "$copy"
  cp "$lock" "$copy/gradle.lockfile"
  cp tooling/ci/osv-build-plugins.toml "$copy/osv-scanner.toml"
  echo "$lock is scanned as $copy/gradle.lockfile."
done
