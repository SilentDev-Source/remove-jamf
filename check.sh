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
echo "This script only reports. To clean confirmed-dead leftovers, run: sudo bash clean.sh"
