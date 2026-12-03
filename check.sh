#!/bin/bash
# check.sh — read-only. Reports what's found. Changes nothing, ever.
#
# Usage:
#   bash check.sh          # partial check, no sudo
#   sudo bash check.sh     # full check (profiles, remote access)

set -u
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/lib/checks.sh"

run_checks
print_summary
echo
# Only nudge toward the cleaner when there's actually something to clean.
if [ "${#DEAD_FILES[@]}" -gt 0 ]; then
  echo "This script only reports and changes nothing."
else
  echo "This script only reports and changes nothing. Nothing to clean — you're done."
fi
