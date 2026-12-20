#!/usr/bin/env bash
# System and app updates for SystemUpdateService (the bar's update button),
# from lyne's system-updates.sh lib.
#
#   system-updates.sh count   key=count lines: system, aur, flatpak
#   system-updates.sh run     update everything (Topgrade when installed),
#                             answering the package managers' prompts (the
#                             click was the yes; sudo still asks), then say
#                             how it went and wait for a key: the bar runs it
#                             in the floating terminal

set -uo pipefail

SELF="$(realpath "${BASH_SOURCE[0]}")"
DOTS_DIR="$(cd "$(dirname "$SELF")/../../../.." && pwd)"

source "$DOTS_DIR/.data/lyne-cli/lib/state.sh"
source "$DOTS_DIR/.data/lyne-cli/lib/system-updates.sh"

case "${1:-}" in
    count) lyne_updates_count ;;
    run)
        lyne_updates_run --yes
        status=$?
        echo
        if ((status == 0)); then
            echo -e "\e[1;32m:: All updates complete!\e[0m"
        else
            echo -e "\e[1;31m:: An update failed (exit $status): scroll up for the step\e[0m"
        fi
        # No terminal (a test, a pipe): nothing to wait for
        [[ -t 0 ]] && read -rsn1 -p "Press any key to close"
        exit "$status"
        ;;
    *)
        echo "Usage: system-updates.sh count|run" >&2
        exit 1
        ;;
esac
