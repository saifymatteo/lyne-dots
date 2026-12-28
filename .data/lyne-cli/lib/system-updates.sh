# system-updates.sh - Pending system and app updates, and running them
#
#   lyne_updates_count   one "key=count" line each: system (pacman repos, or
#                        dnf), aur (the AUR helper's; Arch only) and flatpak.
#                        Reads only: checkupdates (pacman-contrib) uses its own
#                        copy of the sync database, dnf its metadata cache.
#                        A "keys=Name, Name" line too when dnf left repos out:
#                        it asks before it imports a repo's signing key
#   lyne_updates_ask_keys
#                        have dnf ask about those keys, in a terminal
#   lyne_updates_run [--yes]
#                        Topgrade when it's installed (it finds every package
#                        manager on its own), else pacman -Syu and the AUR
#                        helper on Arch, dnf upgrade on Fedora, then Flatpak.
#                        --yes answers their prompts (the bar's button: the
#                        click was the yes); only sudo still asks
#   lyne_updates_hypr_versions
#                        the installed Hyprland packages (hypr*, aquamarine)
#                        with versions: run compares them before and after
#   lyne_updates_plugins_stale
#                        0 when hyprpm has plugins whose headers no longer
#                        match the running Hyprland (after a Hyprland update
#                        and a reboot): hyprpm update rebuilds them
#
# Usage: source this file (it sources distro.sh and pkg.sh for the helper).

_LYNE_UPDATES_LIB="${BASH_SOURCE[0]%/*}"
[[ "$_LYNE_UPDATES_LIB" != "${BASH_SOURCE[0]}" ]] || _LYNE_UPDATES_LIB=.
# shellcheck source=pkg.sh
source "$_LYNE_UPDATES_LIB/pkg.sh"

# _lyne_updates_lines CMD...: CMD's non-empty output lines (0 when it fails
# or isn't installed: checkupdates exits 2 when there's nothing to update)
_lyne_updates_lines() {
    command -v "$1" &>/dev/null || { echo 0; return; }
    "$@" 2>/dev/null | grep -c .
}

# The owners of the keys in dnf's import questions (its stderr, in English),
# as "Name, Name"
_lyne_updates_key_names() {
    sed -n 's/^ *UserID *: "\(.*\)"$/\1/p' | sed 's/ *<[^>]*>$//' | sort -u | paste -sd, | sed 's/,/, /g'
}

lyne_updates_ask_keys() {
    [[ "$(lyne_distro)" == fedora ]] || return 0
    local names
    names="$(LC_ALL=C.UTF-8 dnf -q repoquery --upgrades 2>&1 >/dev/null </dev/null | _lyne_updates_key_names)"
    [[ -n "$names" ]] || return 0
    echo -e "\e[1;33m:: Not in the update count: $names\e[0m"
    echo "   dnf needs your OK for the signing key first. Check the fingerprint on the repo's website"
    # The key goes to this user's dnf cache, which only the count reads
    dnf -q repoquery --upgrades >/dev/null
    echo
}

lyne_updates_count() {
    local system aur=0 helper flatpak=0 questions keys=""
    if [[ "$(lyne_distro)" == fedora ]]; then
        questions="$(mktemp)"
        # One line per package, though dnf lists each architecture
        system="$(LC_ALL=C.UTF-8 dnf -q repoquery --upgrades --qf '%{name}\n' 2>"$questions" | sort -u | grep -c .)"
        keys="$(_lyne_updates_key_names <"$questions")"
        rm -f "$questions"
    else
        system="$(_lyne_updates_lines checkupdates)"
        helper="$(_lyne_pkg_aur_helper)"
        [[ -n "$helper" ]] && aur="$(_lyne_updates_lines "$helper" -Qua)"
    fi
    if command -v flatpak &>/dev/null; then
        flatpak="$({
            flatpak remote-ls --user --updates --columns=application
            flatpak remote-ls --system --updates --columns=application
        } 2>/dev/null | grep -c .)"
    fi
    printf 'system=%s\naur=%s\nflatpak=%s\n' "$system" "$aur" "$flatpak"
    [[ -z "$keys" ]] || echo "keys=$keys"
    # No stdin: nobody sees a prompt here, and dnf asking to import a repo's
    # key would wait forever, holding the lock every other dnf needs. It takes
    # the default no and skips the repo; the keys line tells the user
} </dev/null

lyne_updates_run() {
    # --yes: each tool's own "assume yes" flag
    local topgrade=() dnf=() pacman=() flatpak=()
    if [[ "${1:-}" == --yes ]]; then
        # --no-ask-retry: a failed step goes to the summary instead of a prompt
        topgrade=(--yes --no-ask-retry) dnf=(-y) pacman=(--noconfirm) flatpak=(-y)
    fi
    if command -v topgrade &>/dev/null; then
        topgrade "${topgrade[@]}"
        return
    fi
    local status=0 helper
    if [[ "$(lyne_distro)" == fedora ]]; then
        echo -e "\e[1;34m:: Updating system packages (dnf)...\e[0m"
        sudo dnf upgrade --refresh "${dnf[@]}" || status=1
    else
        echo -e "\e[1;34m:: Updating system packages (pacman)...\e[0m"
        sudo pacman -Syu "${pacman[@]}" || status=1
        helper="$(_lyne_pkg_aur_helper)"
        if [[ -n "$helper" ]]; then
            echo -e "\e[1;34m:: Updating AUR packages ($helper)...\e[0m"
            "$helper" -Syu "${pacman[@]}" || status=1
        fi
    fi
    if command -v flatpak &>/dev/null; then
        echo -e "\e[1;34m:: Updating Flatpak packages...\e[0m"
        flatpak update "${flatpak[@]}" || status=1
    fi
    return "$status"
}

lyne_updates_hypr_versions() {
    if [[ "$(lyne_distro)" == fedora ]]; then
        rpm -qa --qf '%{NAME} %{VERSION}-%{RELEASE}\n' 'hypr*' 'aquamarine*' 2>/dev/null | sort
    else
        pacman -Q 2>/dev/null | grep -E '^(hypr|aquamarine)' | sort
    fi
}

# hyprpm's state, root-owned; LYNE_HYPRPM_DIR for the tests
_lyne_hyprpm_dir() { echo "${LYNE_HYPRPM_DIR:-/var/cache/hyprpm/$(id -un)}"; }

# hyprpm plugins are installed: it keeps the Hyprland headers it built them with
lyne_updates_has_plugins() {
    command -v hyprpm &>/dev/null && [[ -d "$(_lyne_hyprpm_dir)/headersRoot" ]]
}

lyne_updates_plugins_stale() {
    lyne_updates_has_plugins || return 1
    # reload also loads them when they're fine: what a login does anyway
    # Its output, not its status: it fails for other reasons too
    local out
    out="$(hyprpm reload -n 2>&1)"
    grep -q -i -E "not up-to-date|mismatch" <<<"$out"
}
