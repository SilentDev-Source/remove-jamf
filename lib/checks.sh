#!/bin/bash
# lib/checks.sh
# Shared detection logic. Sourced by check.sh and clean.sh — not run directly.
#
# Fills two globals when run_checks is called:
#   ANY_ACTIVE   -> "true" if live/active management was found (never auto-touch this)
#   DEAD_FILES[] -> paths of confirmed-dead leftovers (safe to offer for deletion)

GREEN="\033[0;32m"; RED="\033[0;31m"; YELLOW="\033[0;33m"; BOLD="\033[1m"; RESET="\033[0m"
ok()   { echo -e "  ${GREEN}OK${RESET}   $1"; }
warn() { echo -e "  ${YELLOW}WARN${RESET} $1"; }
bad()  { echo -e "  ${RED}FOUND${RESET} $1"; }
note() { echo -e "  ${YELLOW}note${RESET} $1"; }  # harmless, informational
hdr()  { echo; echo -e "${BOLD}== $1 ==${RESET}"; }

IS_ROOT=false
[ "$(id -u)" = "0" ] && IS_ROOT=true

VENDORS=(jamf mosyle kandji intune filewave addigy munki blocksi deledao lightspeed gaggle securly goguardian)

run_checks() {
  ANY_ACTIVE=false
  DEAD_FILES=()

  hdr "DEP / MDM enrollment"
  ENR=$(profiles status -type enrollment 2>&1)
  echo "$ENR" | sed 's/^/  /'
  if echo "$ENR" | grep -qi "Yes"; then
    bad "Device is currently enrolled."
    ANY_ACTIVE=true
  else
    ok "Not currently enrolled."
  fi

  hdr "Configuration profiles installed"
  if $IS_ROOT; then
    PROF=$(profiles list -all 2>&1)
    echo "$PROF" | sed 's/^/  /'
    if echo "$PROF" | grep -qi "no configuration profiles"; then
      ok "No profiles installed."
    else
      # Separate macOS Screen Time (com.apple.ManagedSettings / ScreenTime) from
      # real enterprise/MDM profiles. Screen Time is a personal setting, not management.
      IDS=$(echo "$PROF" | grep -o 'profileIdentifier: [^[:space:]]*' | awk '{print $2}')
      NON_SCREENTIME=$(echo "$IDS" | grep -viE 'com\.apple\.(ManagedSettings|ScreenTime|screentime)' | grep -v '^$')
      if [ -z "$NON_SCREENTIME" ] && [ -n "$IDS" ]; then
        ok "Only macOS Screen Time profiles present (personal setting, not enterprise management)."
      else
        bad "Non-Screen-Time profiles installed — review manually (System Settings > Privacy & Security > Profiles)."
        ANY_ACTIVE=true
      fi
    fi
  else
    warn "Skipped (needs sudo)."
  fi

  hdr "MDM / monitoring vendor traces (binaries, daemons, receipts, prefs, app folders)"
  FOUND_VENDOR=false
  for v in "${VENDORS[@]}"; do
    HITS=$(pkgutil --pkgs 2>/dev/null | grep -i "$v")
    if [ -n "$HITS" ]; then
      FOUND_VENDOR=true
      while read -r h; do
        [ -n "$h" ] && { note "install record only (harmless, does nothing): $h"; DEAD_FILES+=("pkgreceipt:$h"); }
      done <<< "$HITS"
    fi

    for d in /Library/LaunchDaemons /Library/LaunchAgents "$HOME/Library/LaunchAgents"; do
      [ -d "$d" ] || continue
      LA=$(ls "$d" 2>/dev/null | grep -i "$v")
      if [ -n "$LA" ]; then
        FOUND_VENDOR=true
        ANY_ACTIVE=true
        while read -r l; do
          [ -n "$l" ] && bad "launchd item: $d/$l (ACTIVE — not auto-removed)"
        done <<< "$LA"
      fi
    done

    for base in "/Library/Application Support" "$HOME/Library/Application Support"; do
      [ -d "$base" ] || continue
      AS=$(ls "$base" 2>/dev/null | grep -i "$v")
      if [ -n "$AS" ]; then
        FOUND_VENDOR=true
        while read -r a; do
          [ -n "$a" ] && { bad "leftover folder: $base/$a"; DEAD_FILES+=("folder:$base/$a"); }
        done <<< "$AS"
      fi
    done

    PR=$(ls /Library/Preferences/ 2>/dev/null | grep -i "$v")
    if [ -n "$PR" ]; then
      FOUND_VENDOR=true
      while read -r p; do
        [ -n "$p" ] && { bad "leftover prefs: $p"; DEAD_FILES+=("file:/Library/Preferences/$p"); }
      done <<< "$PR"
    fi

    if [ "$v" = "jamf" ] && [ -e /usr/local/bin/jamf ]; then
      FOUND_VENDOR=true
      ANY_ACTIVE=true
      bad "jamf binary present at /usr/local/bin/jamf (ACTIVE — not auto-removed)"
    fi
  done
  $FOUND_VENDOR || ok "No vendor traces found."

  hdr "System / kernel extensions"
  SE=$(systemextensionsctl list 2>&1)
  echo "$SE" | grep -iv "^[0-9]* extension" | sed 's/^/  /'
  if echo "$SE" | grep -qi -E "jamf|mosyle|kandji|intune|mdm|monitor"; then
    bad "A management-looking system extension is active."
    ANY_ACTIVE=true
  else
    ok "Nothing management-looking active."
  fi

  hdr "Remote access (can someone reach in remotely?)"
  if $IS_ROOT; then
    RM=$(defaults read /Library/Preferences/com.apple.RemoteManagement 2>&1)
    if echo "$RM" | grep -qi "does not exist"; then
      ok "Remote Management (Apple Remote Desktop): not configured."
    else
      bad "Remote Management is configured — review manually."
      ANY_ACTIVE=true
    fi
    RL=$(systemsetup -getremotelogin 2>&1)
    echo "$RL" | grep -qi "off" && ok "Remote Login (SSH): Off" || { bad "$RL"; ANY_ACTIVE=true; }
  else
    warn "Skipped (needs sudo)."
  fi

  hdr "Chrome enterprise policy"
  CP=$(defaults read /Library/Managed\ Preferences/"$(whoami)"/com.google.Chrome 2>&1)
  if echo "$CP" | grep -qi "does not exist"; then
    ok "No Chrome enterprise policy for this user."
  else
    bad "Chrome enterprise policy present — browser activity may be managed/filtered."
    ANY_ACTIVE=true
  fi

  hdr "Self Service / Jamf-style apps in /Applications"
  APPS=$(find /Applications -maxdepth 1 \( -iname "*self service*" -o -iname "*jamf*" \) 2>/dev/null)
  if [ -n "$APPS" ]; then
    while read -r a; do [ -n "$a" ] && bad "$a"; done <<< "$APPS"
    ANY_ACTIVE=true
  else
    ok "None found."
  fi
}

# True only if every dead leftover is a package receipt (inert install record).
only_receipts() {
  [ "${#DEAD_FILES[@]}" -gt 0 ] || return 1
  for f in "${DEAD_FILES[@]}"; do
    [ "${f%%:*}" = "pkgreceipt" ] || return 1
  done
  return 0
}

print_summary() {
  hdr "SUMMARY"
  if $ANY_ACTIVE; then
    echo -e "  ${RED}${BOLD}Active management or a live agent/profile is present.${RESET}"
    echo "  Nothing here touches that automatically. On a school-owned device that's"
    echo "  normal — removing it yourself can violate policy or break things. Talk"
    echo "  to IT if you think it shouldn't be there."
    if [ "${#DEAD_FILES[@]}" -gt 0 ]; then
      echo
      echo -e "  ${YELLOW}${#DEAD_FILES[@]} dead leftover(s) found (no live agent attached):${RESET}"
      for f in "${DEAD_FILES[@]}"; do echo "    - ${f#*:}"; done
    fi
    return
  fi

  # Nothing active from here down.
  if [ "${#DEAD_FILES[@]}" -eq 0 ]; then
    echo -e "  ${GREEN}${BOLD}You are fully clean.${RESET}"
    echo "  No active management, no agents, no leftovers. Nothing to do."
  elif only_receipts; then
    echo -e "  ${GREEN}${BOLD}You are clean — nothing is managing or watching this Mac.${RESET}"
    echo
    echo -e "  The only traces left are ${BOLD}${#DEAD_FILES[@]} install record(s) (package receipts)${RESET}:"
    for f in "${DEAD_FILES[@]}"; do echo "    - ${f#*:}"; done
    echo
    echo "  A receipt is just a note in /var/db/receipts/ saying a .pkg was installed"
    echo "  once. It is NOT a program — it can't run, has no startup entry, and sends"
    echo "  nothing anywhere. The actual software is already gone. These are safe to"
    echo "  ignore. To tidy them up anyway, run:  sudo bash clean.sh"
    echo "  (Want proof first? Run:  bash prove-receipts.sh)"
  else
    echo -e "  ${GREEN}${BOLD}No active management found.${RESET}"
    echo
    echo -e "  ${YELLOW}${#DEAD_FILES[@]} dead leftover(s) found (no live agent attached):${RESET}"
    for f in "${DEAD_FILES[@]}"; do echo "    - ${f#*:}"; done
    echo "  Safe to remove with:  sudo bash clean.sh"
  fi
}

delete_dead_files() {
  for f in "${DEAD_FILES[@]}"; do
    kind="${f%%:*}"; path="${f#*:}"
    if [ "$kind" = "pkgreceipt" ]; then
      rm -f "/var/db/receipts/${path}.bom" "/var/db/receipts/${path}.plist" 2>/dev/null
      pkgutil --forget "$path" 2>/dev/null
    else
      rm -rf "$path" 2>/dev/null
    fi
    echo "    removed: $path"
  done
}
