#!/usr/bin/env bash
# System and app updates for SystemUpdateService (the bar's update button),
# from lyne's system-updates.sh lib.
#
#   system-updates.sh count   key=count lines: system, aur, flatpak; and
#                             keys=names when dnf skipped repos whose signing
#                             key the user hasn't accepted
#   system-updates.sh run     update everything (Topgrade when installed),
#                             answering the package managers' prompts (the
#                             click was the yes; sudo still asks), then say
#                             how it went and wait for a key: the bar runs it
#                             in the floating terminal. It asks about skipped
#                             repos' signing keys first. After a Hyprland
#                             update it says to reboot
#   system-updates.sh plugins   "stale" when the hyprpm plugins need a rebuild
#                               (checked after login), else "ok"
#   system-updates.sh rebuild-plugins
#                               hyprpm update, then load them: the bar runs it
#                               in the floating terminal when they're stale
#   system-updates.sh install-topgrade
#                               install Topgrade (the AUR on Arch, the
#                               lilay/topgrade COPR on Fedora)

set -uo pipefail

SELF="$(realpath "${BASH_SOURCE[0]}")"
DOTS_DIR="$(cd "$(dirname "$SELF")/../../../.." && pwd)"

source "$DOTS_DIR/.data/lyne-cli/lib/state.sh"
source "$DOTS_DIR/.data/lyne-cli/lib/system-updates.sh"

# finish STATUS OK FAILED: say how it went, wait for a key, exit with STATUS
finish() {
    echo
    if (($1 == 0)); then
        echo -e "\e[1;32m:: $2\e[0m"
    else
        echo -e "\e[1;31m:: $3 (exit $1): scroll up for the failed step\e[0m"
    fi
    # No terminal (a test, a pipe): nothing to wait for
    [[ -t 0 ]] && read -rsn1 -p "Press any key to close"
    exit "$1"
}

case "${1:-}" in
    count) lyne_updates_count ;;
    run)
        [[ -t 0 ]] && lyne_updates_ask_keys
        before="$(lyne_updates_hypr_versions)"
        lyne_updates_run --yes
        status=$?
        if [[ "$(lyne_updates_hypr_versions)" != "$before" ]]; then
            echo
            echo -e "\e[1;33m:: Hyprland was updated: reboot to finish\e[0m"
            lyne_updates_has_plugins &&
                echo "   After the next login, a terminal opens only if your hyprpm plugins need a rebuild"
        fi
        finish "$status" "All updates complete!" "An update failed"
        ;;
    plugins) lyne_updates_plugins_stale && echo stale || echo ok ;;
    rebuild-plugins)
        echo -e "\e[1;34m:: Hyprland was updated: rebuilding your hyprpm plugins for it\e[0m"
        hyprpm update && hyprpm reload -n && hyprctl reload >/dev/null
        finish $? "Plugins rebuilt and loaded" "The plugin rebuild failed"
        ;;
    install-topgrade)
        echo -e "\e[1;34m:: Installing Topgrade: the update button then updates every package manager it finds\e[0m"
        lyne_pkg_install topgrade && command -v topgrade &>/dev/null
        finish $? "Topgrade installed" "Topgrade wasn't installed"
        ;;
    *)
        echo "Usage: system-updates.sh count|run|plugins|rebuild-plugins|install-topgrade" >&2
        exit 1
        ;;
esac
