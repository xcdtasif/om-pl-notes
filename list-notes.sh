#!/bin/bash

# Prints "<mtime>\t<size>\t<file name>\t<first non-blank line>" for the $2
# newest notes in the folder $1, newest first, creating the folder if it's
# missing. Only the start of each note is read.

set -o pipefail
mkdir -p -m 700 -- "$1" && cd -- "$1" || exit 1

# sed, unlike head, reads to the end, so sort never fails on a closed pipe.
find . -maxdepth 1 -type f -name '*.md' -printf '%T@\t%s\t%f\n' | sort -rn | sed -n "1,$2p" |
  while IFS=$'\t' read -r mtime size name; do
    [[ -r ./$name ]] || continue
    IFS= read -r -N 4096 start < "./$name"
    title=""
    [[ $start =~ [^[:space:]][^$'\n']* ]] && title=${BASH_REMATCH[0]:0:200}
    printf '%s\t%s\t%s\t%s\n' "$mtime" "$size" "$name" "${title//$'\t'/ }"
  done
