#!/bin/bash
# clean.sh — check, clean confirmed-dead leftovers, check again, catch anything
# that's still left, and only delete that with the user's explicit go-ahead.
#
# Safety rule: if active/live management is found at any pass, this stops and
# does nothing. It never fights a live profile, daemon, or running agent —
# only files already confirmed dead (no live agent attached to them).
#
# Usage:
#   sudo bash clean.sh

set -u
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DIR/lib/checks.sh"

if ! $IS_ROOT; then
  echo "Run this with sudo: sudo bash clean.sh"
  exit 1
fi

echo -e "${BOLD}Pass 1: initial check${RESET}"
run_checks
print_summary

if $ANY_ACTIVE; then
  echo
  echo "Stopping here — active management was found above. Not touching anything."
  exit 1
fi

if [ "${#DEAD_FILES[@]}" -eq 0 ]; then
  echo
  echo "Nothing dead to clean. Done."
  exit 0
fi

echo
echo "Deleting ${#DEAD_FILES[@]} confirmed-dead leftover(s) from pass 1..."
delete_dead_files

echo
echo -e "${BOLD}Pass 2: re-check after cleanup${RESET}"
run_checks
print_summary

if $ANY_ACTIVE; then
  echo
  echo "Active management appeared on re-check — stopping. Not touching anything further."
  exit 1
fi

if [ "${#DEAD_FILES[@]}" -eq 0 ]; then
  echo
  echo -e "${GREEN}${BOLD}Clean. Nothing left over.${RESET}"
  exit 0
fi

echo
echo -e "${YELLOW}Pass 2 still found ${#DEAD_FILES[@]} leftover(s) (missed by pass 1, e.g. nested files):${RESET}"
for f in "${DEAD_FILES[@]}"; do echo "    - ${f#*:}"; done
read -r -p "Delete these too? [y/N] " CONFIRM
if [ "$CONFIRM" = "y" ] || [ "$CONFIRM" = "Y" ]; then
  delete_dead_files
else
  echo "Skipped — left as-is."
  exit 0
fi

echo
echo -e "${BOLD}Pass 3: final check${RESET}"
run_checks
print_summary
