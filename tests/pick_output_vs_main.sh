#!/bin/zsh
# Pick parts' output (what is copied, kept and inserted) against a reference branch, byte for byte: builds
# tests/pick_output_driver.swift with this branch's app/PickRules.swift and with the reference's, and compares.
# Usage: zsh tests/pick_output_vs_main.sh [ref]   (default origin/main). Made-up text only.
set -e
root=${0:A:h:h}; ref=${1:-origin/main}
tmp=$(mktemp -d -t pick-vs-main)
git -C $root show "${ref}:app/PickRules.swift" > $tmp/PickRulesRef.swift
swiftc -O -parse-as-library $root/app/PickRules.swift $root/tests/pick_output_driver.swift -o $tmp/now 2>/dev/null
swiftc -O -parse-as-library $tmp/PickRulesRef.swift $root/tests/pick_output_driver.swift -o $tmp/ref 2>/dev/null
$tmp/now > $tmp/now.txt; $tmp/ref > $tmp/ref.txt
if cmp -s $tmp/now.txt $tmp/ref.txt; then
  print "pick output vs $ref: same, $(wc -l < $tmp/now.txt | tr -d ' ') lines, sha $(shasum $tmp/now.txt | cut -c1-12)"
  rm -rf $tmp
else
  print "pick output vs $ref: DIFFERENT"; diff $tmp/ref.txt $tmp/now.txt | head -20; rm -rf $tmp; exit 1
fi
