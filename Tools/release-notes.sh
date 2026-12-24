#!/bin/bash
# Prints the release notes for the build of HEAD: a numbered list with one line for each
# commit since the previous release, oldest first. It is always a list, even for one commit.
# The same text is shown in Sparkle's update window and on the GitHub release.
#
# Usage: Tools/release-notes.sh [this-build's-tag]
# The history and the release tags must be fetched (actions/checkout with fetch-depth: 0).
set -euo pipefail

# Releases are tagged v<number>; those before version 32 were tagged build-<number>. When a
# workflow run is re-run its own tag already exists, so that tag is not the previous release.
previous="$(git describe --tags --abbrev=0 --match 'v[0-9]*' --match 'build-[0-9]*' ${1:+--exclude "$1"} HEAD 2>/dev/null || true)"

subjects=""
if [ -n "$previous" ]; then
  subjects="$(git log --no-merges --reverse --format=%s "$previous..HEAD")"
fi
# The first release, or another build of a commit that is already released.
if [ -z "$subjects" ]; then
  subjects="$(git log -1 --format=%s)"
fi

printf '%s\n' "$subjects" | awk '{ print NR ". " $0 }'
