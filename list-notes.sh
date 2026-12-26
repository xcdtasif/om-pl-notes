#!/bin/bash

# Prints "<mtime>\t<file name>\t<first non-blank line>" for the $2 newest notes
# in the folder $1, newest first, creating the folder if it's missing. Only the
# start of each note is read. A note left in the draft $3 is first moved to the
# folder, and an empty draft that only its owner can read is put in its place.

set -o pipefail
mkdir -p -m 700 -- "$1" && cd -- "$1" || exit 1

mkdir -p -m 700 -- "${3%/*}"
[[ -s $3 ]] && mv -n -- "$3" "./$(date -r "$3" '+%Y-%m-%d %H%M%S-%3N').md"
[[ -e $3 ]] || (umask 077 && set -C && : > "$3")

# sed, unlike head, reads to the end, so sort never fails on a closed pipe.
find . -maxdepth 1 -type f -name '*.md' -printf '%T@\t%f\n' | sort -rn | sed -n "1,$2p" |
  while IFS=$'\t' read -r mtime name; do
    [[ -e ./$name ]] || continue
    title=""
    if [[ -r ./$name ]]; then
      IFS= read -r -N 4096 start < "./$name"
      [[ $start =~ [^[:space:]][^$'\n']* ]] && title=${BASH_REMATCH[0]:0:200}
    else
      title=$name
    fi
    printf '%s\t%s\t%s\n' "$mtime" "$name" "${title//$'\t'/ }"
  done
