#!/bin/bash
# prove-receipts.sh  —  READ ONLY. Changes nothing. Deletes nothing.
#
# Shows that leftover vendor package receipts are inert records: the files
# they once installed are already gone, and nothing is running or loaded
# that uses them. Use it to confirm a "clean" result for yourself.
#
# Usage:
#   bash prove-receipts.sh

GREEN="\033[0;32m"; RED="\033[0;31m"; YELLOW="\033[0;33m"; BOLD="\033[1m"; RESET="\033[0m"

echo -e "${BOLD}Proving leftover receipts are dead (read-only, no changes)${RESET}"

# Any jamf/vendor receipts still recorded
RECEIPTS=$(pkgutil --pkgs 2>/dev/null | grep -iE 'jamf|mosyle|kandji|intune')
if [ -z "$RECEIPTS" ]; then
  echo -e "  ${GREEN}No vendor receipts recorded. Nothing to prove.${RESET}"
else
  for PKG in $RECEIPTS; do
    echo
    echo -e "${BOLD}=== $PKG ===${RESET}"
    INFO=$(pkgutil --pkg-info "$PKG" 2>/dev/null)
    echo "  What the record says:"
    echo "$INFO" | sed 's/^/    /'
    LOC=$(echo "$INFO" | awk -F': ' '/^location:/{print $2}')
    [ -n "$LOC" ] && BASE="/$LOC" || BASE=""
    echo "  Files this receipt claims it installed — still on disk?:"
    total=0; gone=0; present=0
    while IFS= read -r f; do
      [ -z "$f" ] && continue
      total=$((total+1)); path="$BASE/$f"
      if [ -e "$path" ]; then present=$((present+1)); echo -e "    ${YELLOW}still there:${RESET} $path"; else gone=$((gone+1)); fi
    done < <(pkgutil --files "$PKG" 2>/dev/null)
    if [ "$total" -eq 0 ]; then
      echo "    (receipt lists no payload files — pure metadata)"
    else
      echo -e "    ${GREEN}$gone of $total gone${RESET}, $present still on disk"
    fi
  done
fi

echo
echo -e "${BOLD}Is anything Jamf actually running or loaded right now?${RESET}"
echo "  Running processes named jamf:"
if pgrep -fl jamf >/dev/null 2>&1; then pgrep -fl jamf | sed 's/^/    /'; else echo -e "    ${GREEN}none${RESET}"; fi
echo "  launchd jobs referencing jamf:"
if launchctl list 2>/dev/null | grep -i jamf >/dev/null; then launchctl list 2>/dev/null | grep -i jamf | sed 's/^/    /'; else echo -e "    ${GREEN}none${RESET}"; fi
echo "  jamf binary on disk:"
[ -e /usr/local/bin/jamf ] && echo -e "    ${RED}present${RESET}" || echo -e "    ${GREEN}gone${RESET}"

echo
echo -e "${BOLD}Verdict:${RESET} a receipt whose payload is gone, with nothing running or loaded,"
echo "is an inert record. Deleting it frees a few KB and changes nothing functional."
echo "(This script touched nothing.)"
