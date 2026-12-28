#!/usr/bin/env bats
# lib/system-updates.sh and scripts/system-updates.sh: the bar's update count
# and its update button, on Arch and Fedora, with and without Topgrade
# shellcheck disable=SC2030,SC2031 # each @test runs in a subshell of its own

load helpers

SCRIPT="$REPO/quickshell/.config/quickshell/scripts/system-updates.sh"

setup() {
    lyne_setup
    # Arch unless a test says otherwise, not the os-release of the machine running the tests
    export LYNE_OS_RELEASE="$BATS_TEST_TMPDIR/os-release"
    printf 'ID=arch\n' >"$LYNE_OS_RELEASE"
    STUBS="$BATS_TEST_TMPDIR/stubs"
    mkdir -p "$STUBS"
    export PATH="$STUBS:$PATH"
}

# stub NAME BODY: a stand-in for this test only
stub() {
    printf '#!/bin/bash\necho "%s $*" >>"$STUB_LOG"\n%s\n' "$1" "$2" >"$STUBS/$1"
    chmod +x "$STUBS/$1"
}

fedora() { printf 'ID=fedora\n' >"$LYNE_OS_RELEASE"; }

@test "Arch counts the repos (checkupdates), the AUR helper and Flatpak" {
    stub checkupdates 'printf "linux 1 -> 2\nmesa 1 -> 2\n"'
    stub yay '[[ $1 == -Qua ]] && echo "zen-browser-bin 1 -> 2"'
    stub flatpak '[[ $* == *--user* ]] && echo org.app.One; [[ $* == *--system* ]] && echo org.app.Two'
    run "$SCRIPT" count
    assert_success
    assert_output $'system=2\naur=1\nflatpak=2'
}

@test "nothing to update and missing tools count 0 (checkupdates exits 2)" {
    stub checkupdates 'exit 2'
    path_without flatpak yay paru
    run "$SCRIPT" count
    assert_output $'system=0\naur=0\nflatpak=0'
}

@test "Fedora counts dnf once per package, and never runs pacman or the AUR helper" {
    fedora
    stub dnf 'printf "kernel\nkernel\nmesa-libGL\n"'
    stub flatpak 'exit 0'
    run "$SCRIPT" count
    assert_output $'system=2\naur=0\nflatpak=0'
    run grep -E "^(pacman|yay|checkupdates)" "$STUB_LOG"
    assert_failure
}

@test "the count never waits for an answer (dnf asks to import a repo's signing key)" {
    fedora
    stub dnf 'read -r answer; echo mesa-libGL'
    stub flatpak 'exit 0'
    # The shell's stdin: a pipe that stays open and never sends anything
    mkfifo "$BATS_TEST_TMPDIR/stdin"
    exec 4<>"$BATS_TEST_TMPDIR/stdin"
    run timeout 5 "$SCRIPT" count <&4
    exec 4>&-
    assert_success
    assert_output $'system=1\naur=0\nflatpak=0'
}

# A dnf that asks about Terra's key until it gets a yes (key-ok, like its cache)
dnf_asks() {
    export KEY_OK="$BATS_TEST_TMPDIR/key-ok"
    # shellcheck disable=SC2016 # expands in the stub
    stub dnf 'if [[ $1 == -q && ! -e $KEY_OK ]]; then
    printf "Importing OpenPGP key 0xC1C23D8C:\n UserID     : \"Terra 45 <security@example.com>\"\nIs this ok [y/N]: " >&2
    read -r answer; [[ $answer == y ]] && touch "$KEY_OK"
fi
echo mesa-libGL'
}

@test "the count names the repos dnf skipped over their signing key" {
    fedora
    dnf_asks
    stub flatpak 'exit 0'
    run "$SCRIPT" count
    assert_output $'system=1\naur=0\nflatpak=0\nkeys=Terra 45'
}

@test "update in a terminal shows a skipped repo's key and asks; a yes counts it" {
    command -v python3 >/dev/null || skip "needs python3 (a pseudo-terminal)"
    fedora
    dnf_asks
    stub flatpak 'exit 0'
    stub topgrade 'exit 0'
    # y to the key, then a key to close
    run python3 -c 'import os, pty, sys; sys.exit(os.waitstatus_to_exitcode(pty.spawn(sys.argv[1:])))' \
        "$SCRIPT" run < <(sleep 1; echo y; sleep 1; echo x)
    assert_success
    assert_output --partial "Not in the update count: Terra 45"
    assert_output --partial "Is this ok"
    run "$SCRIPT" count
    refute_output --partial "keys="
}

@test "update: Topgrade when installed, and the exit status shows" {
    stub topgrade 'exit 0'
    run "$SCRIPT" run </dev/null
    assert_success
    assert_output --partial "All updates complete"
    # The click was the yes: no package manager prompt to answer
    run grep "^topgrade" "$STUB_LOG"
    assert_output "topgrade --yes --no-ask-retry"
    stub topgrade 'exit 3'
    run "$SCRIPT" run </dev/null
    assert_failure 3
    assert_output --partial "An update failed (exit 3)"
}

@test "update without Topgrade: pacman, the AUR helper and Flatpak on Arch; dnf on Fedora" {
    stub yay 'exit 0'
    path_without topgrade
    run "$SCRIPT" run </dev/null
    assert_success
    run cat "$STUB_LOG"
    assert_line "sudo pacman -Syu --noconfirm"
    assert_line "yay -Syu --noconfirm"
    assert_line "flatpak update -y"
    : >"$STUB_LOG"
    fedora
    run "$SCRIPT" run </dev/null
    run cat "$STUB_LOG"
    assert_line "sudo dnf upgrade --refresh -y"
    refute_line --regexp "pacman|yay"
}

@test "all-update in a terminal still asks: no --yes" {
    stub topgrade 'exit 0'
    run in_lyne system-updates -- 'lyne_updates_run'
    run grep "^topgrade" "$STUB_LOG"
    assert_output "topgrade "
}

@test "update: a Hyprland update says to reboot, and that plugins may need a rebuild" {
    stub rpm '[[ $1 == -qa ]] && cat "$BATS_TEST_TMPDIR/hypr"'
    echo "hyprland 0.57.2-3" >"$BATS_TEST_TMPDIR/hypr"
    stub topgrade 'echo "hyprland 0.57.2-4" >"$BATS_TEST_TMPDIR/hypr"'
    stub hyprpm 'exit 0'
    export LYNE_HYPRPM_DIR="$BATS_TEST_TMPDIR/hyprpm"
    mkdir -p "$LYNE_HYPRPM_DIR/headersRoot"
    fedora
    run "$SCRIPT" run </dev/null
    assert_success
    assert_output --partial "Hyprland was updated: reboot to finish"
    assert_output --partial "only if your hyprpm plugins need a rebuild"
}

@test "update: no reboot note when Hyprland didn't change" {
    stub rpm '[[ $1 == -qa ]] && echo "hyprland 0.57.2-4"'
    stub topgrade 'exit 0'
    fedora
    run "$SCRIPT" run </dev/null
    refute_output --partial "reboot"
}

@test "plugins: stale only with hyprpm plugins whose headers don't match" {
    export LYNE_HYPRPM_DIR="$BATS_TEST_TMPDIR/hyprpm"
    stub hyprpm 'echo "✖ headers are not up-to-date, please run hyprpm update."; exit 1'
    run "$SCRIPT" plugins
    assert_output ok
    mkdir -p "$LYNE_HYPRPM_DIR/headersRoot"
    run "$SCRIPT" plugins
    assert_output stale
    stub hyprpm 'echo "✔ Loaded dynamic-cursors"'
    run "$SCRIPT" plugins
    assert_output ok
}

@test "rebuild-plugins: hyprpm update, then load them" {
    stub hyprpm 'exit 0'
    stub hyprctl 'exit 0'
    run "$SCRIPT" rebuild-plugins </dev/null
    assert_success
    run grep -E "^hypr" "$STUB_LOG"
    assert_output $'hyprpm update\nhyprpm reload -n\nhyprctl reload'
    stub hyprpm '[[ $1 == update ]] && exit 1; exit 0'
    run "$SCRIPT" rebuild-plugins </dev/null
    assert_failure
    assert_output --partial "The plugin rebuild failed"
}

@test "install-topgrade: the COPR on Fedora, the AUR helper on Arch" {
    fedora
    path_without topgrade
    run "$SCRIPT" install-topgrade </dev/null
    run grep -E "copr enable|dnf install" "$STUB_LOG"
    assert_line --partial "copr enable -y lilay/topgrade"
    assert_line --partial "install"
    # The Fedora stand-in "installed" it
    : >"$STUB_LOG"
    : >"$FAKE_PKGS"
    printf 'ID=arch\n' >"$LYNE_OS_RELEASE"
    run "$SCRIPT" install-topgrade </dev/null
    # The stand-in builds nothing: no topgrade afterwards is a failure
    assert_failure
    assert_output --partial "Topgrade wasn't installed"
    run grep -E "^(yay|paru) " "$STUB_LOG"
    assert_output "yay -S --needed --noconfirm topgrade"
}

@test "checkupdates is an Arch package lyne installs, skipped on Fedora" {
    run grep -c '"pacman-contrib"' "$REPO/.install/packages/utils.sh"
    assert_output 1
    run grep -E '^pacman-contrib +skip$' "$REPO/.data/lyne-cli/packages/fedora.map"
    assert_success
}
