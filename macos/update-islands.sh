#!/bin/sh
# Takes the Swift part of Islands, the look shared by our programs, from its
# own folder next to this repository (or from $1) into Sources/Islands. The
# copy is kept here so that the app builds without that folder; it is never
# edited by hand.
set -eu
cd "$(dirname "$0")"

from=${1:-../../islands}/swift/Sources/Islands
to=Sources/Islands
if [ ! -d "$from" ]; then
  echo "no Islands in $from" >&2
  exit 1
fi
rm -f "$to"/*.swift
cp "$from"/*.swift "$to"/
git --no-pager diff --stat -- "$to"
