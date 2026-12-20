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

@test "checkupdates is an Arch package lyne installs, skipped on Fedora" {
    run grep -c '"pacman-contrib"' "$REPO/.install/packages/utils.sh"
    assert_output 1
    run grep -E '^pacman-contrib +skip$' "$REPO/.data/lyne-cli/packages/fedora.map"
    assert_success
}
