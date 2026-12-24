#!/bin/bash

# Prints "<mtime>\t<file name>\t<first non-blank line>" for every note in the
# folder $1, newest first, creating the folder if it's missing.

set -o pipefail
mkdir -p -- "$1" && cd -- "$1" || exit 1

find . -maxdepth 1 -type f -name '*.md' -printf '%T@\t%f\n' | sort -rn |
  while IFS=$'\t' read -r mtime name; do
    [[ -r ./$name ]] || continue
    title=""
    while IFS= read -r line || [[ -n $line ]]; do
      [[ $line == *[![:space:]]* ]] && { title=${line:0:200}; break; }
    done < "./$name"
    printf '%s\t%s\t%s\n' "$mtime" "$name" "${title//$'\t'/ }"
  done
