pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// System and app updates (pacman and the AUR, or dnf; Flatpak): counted two
// minutes after the shell starts and every few hours (scripts/system-updates.sh
// count), shown by the bar's update button, notified once per new count.
// Updating runs scripts/system-updates.sh run (Topgrade when installed) in
// the floating terminal, and counts again when it closes.
// systemUpdates.check turns it off.
// dnf skips a repo whose signing key the user hasn't accepted: skippedRepos
// names them in the button and the notification, and updating asks first
// After a Hyprland update and a reboot, hyprpm plugins no longer load: a
// minute after login the service checks them and rebuilds them in the
// floating terminal (hyprpm update asks for the password).
// Settings › About installs Topgrade when it's missing (hasTopgrade)
Singleton {
    id: root

    readonly property string script: Quickshell.shellDir + "/scripts/system-updates.sh"
    readonly property bool enabled: StateService.get("systemUpdates.check", true)
    readonly property int intervalHours: StateService.get("systemUpdates.intervalHours", 6)

    property int system: 0
    property int aur: 0
    property int flatpak: 0
    readonly property int total: system + aur + flatpak
    property string skippedRepos: ""
    readonly property string skippedText: skippedRepos === "" ? "" : I18n.tr("Not counted: %1. Click to check its signing key", skippedRepos)
    property bool checking: false
    property bool hasTopgrade: false
    readonly property bool running: runProc.running

    function check() {
        if (!enabled || countProc.running || runProc.running)
            return;
        checking = true;
        countProc.running = true;
    }

    // run, rebuild-plugins or install-topgrade, in the floating terminal
    function _runInTerminal(action) {
        if (runProc.running)
            return;
        runProc.command = AppsService.floatingTerminalArgv(["bash", script, action]);
        runProc.running = true;
    }

    function runUpdate() {
        _runInTerminal("run");
    }

    function installTopgrade() {
        _runInTerminal("install-topgrade");
    }

    // Once per count and per skipped repos: a change since the last
    // notification notifies again
    function _maybeNotify() {
        const news = (total > 0 && StateService.get("systemUpdates.notified", 0) !== total) || (skippedRepos !== "" && StateService.get("systemUpdates.notifiedRepos", "") !== skippedRepos);
        StateService.set("systemUpdates.notified", total);
        StateService.set("systemUpdates.notifiedRepos", skippedRepos);
        if (!news)
            return;
        const parts = [];
        if (system > 0)
            parts.push(I18n.tr("System: %1", system));
        if (aur > 0)
            parts.push(I18n.tr("AUR: %1", aur));
        if (flatpak > 0)
            parts.push(I18n.tr("Flatpak: %1", flatpak));
        const title = total > 0 ? I18n.trn("%n update available", "%n updates available", total) : I18n.tr("Some updates aren't counted");
        const body = [parts.join(" · "), skippedText].filter(line => line !== "").join("\n");
        notifier.createObject(root, {
            command: ["timeout", "12h", "notify-send", "-a", I18n.tr("Updates"), "-i", "system-software-update", "-A", "default=" + I18n.tr("Update"), "-A", "update=" + I18n.tr("Update"), title, body]
        });
    }

    onEnabledChanged: {
        if (enabled) {
            check();
        } else {
            system = aur = flatpak = 0;
            skippedRepos = "";
        }
    }

    Timer {
        running: root.enabled
        interval: 2 * 60 * 1000
        onTriggered: root.check()
    }

    // Not behind systemUpdates.check: a Hyprland update from anywhere
    // (pacman -Syu in a terminal) leaves the plugins unloaded too
    Timer {
        running: true
        interval: 60 * 1000
        onTriggered: pluginsProc.running = true
    }

    Process {
        id: pluginsProc
        command: ["bash", root.script, "plugins"]

        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "stale")
                    root._runInTerminal("rebuild-plugins");
            }
        }
    }

    Process {
        id: topgradeProc
        running: true
        command: ["sh", "-c", "command -v topgrade"]
        onExited: code => root.hasTopgrade = code === 0
    }

    Timer {
        running: root.enabled
        repeat: true
        interval: Math.max(1, root.intervalHours) * 60 * 60 * 1000
        onTriggered: root.check()
    }

    Process {
        id: countProc
        command: ["bash", root.script, "count"]

        stdout: StdioCollector {
            onStreamFinished: {
                const counts = {};
                let repos = "";
                for (const line of text.split("\n")) {
                    const i = line.indexOf("=");
                    if (line.startsWith("keys="))
                        repos = line.slice(i + 1);
                    else if (i > 0)
                        counts[line.slice(0, i)] = parseInt(line.slice(i + 1)) || 0;
                }
                root.system = counts.system ?? 0;
                root.aur = counts.aur ?? 0;
                root.flatpak = counts.flatpak ?? 0;
                root.skippedRepos = repos;
                root.checking = false;
                root._maybeNotify();
            }
        }
    }

    // The terminal closes when the update is done: count again
    Process {
        id: runProc
        onExited: {
            topgradeProc.running = true;
            root.check();
        }
    }

    // notify-send prints the chosen action; it waits while the notification
    // lives (also in the history), up to 12 hours. One process each: a
    // waiting one must not swallow the next notification
    Component {
        id: notifier

        Process {
            id: notifyProc
            running: true

            stdout: StdioCollector {
                onStreamFinished: {
                    const action = text.trim();
                    if (action === "update" || action === "default")
                        root.runUpdate();
                    notifyProc.destroy();
                }
            }
        }
    }

    IpcHandler {
        target: "systemupdates"

        function check(): void {
            root.check();
        }

        function update(): void {
            root.runUpdate();
        }
    }
}
