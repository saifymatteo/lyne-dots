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
// systemUpdates.check turns it off
Singleton {
    id: root

    readonly property string script: Quickshell.shellDir + "/scripts/system-updates.sh"
    readonly property bool enabled: StateService.get("systemUpdates.check", true)
    readonly property int intervalHours: StateService.get("systemUpdates.intervalHours", 6)

    property int system: 0
    property int aur: 0
    property int flatpak: 0
    readonly property int total: system + aur + flatpak
    property bool checking: false
    readonly property bool running: runProc.running

    function check() {
        if (!enabled || countProc.running || runProc.running)
            return;
        checking = true;
        countProc.running = true;
    }

    function runUpdate() {
        if (runProc.running)
            return;
        runProc.command = AppsService.floatingTerminalArgv(["bash", script, "run"]);
        runProc.running = true;
    }

    // Once per count: a new update since the last notification notifies again
    function _maybeNotify() {
        if (total <= 0 || StateService.get("systemUpdates.notified", 0) === total)
            return;
        StateService.set("systemUpdates.notified", total);
        const parts = [];
        if (system > 0)
            parts.push(I18n.tr("System: %1", system));
        if (aur > 0)
            parts.push(I18n.tr("AUR: %1", aur));
        if (flatpak > 0)
            parts.push(I18n.tr("Flatpak: %1", flatpak));
        notifyProc.command = ["timeout", "12h", "notify-send", "-a", I18n.tr("Updates"), "-i", "system-software-update", "-A", "default=" + I18n.tr("Update"), "-A", "update=" + I18n.tr("Update"), I18n.trn("%n update available", "%n updates available", total), parts.join(" · ")];
        notifyProc.running = true;
    }

    onEnabledChanged: {
        if (enabled)
            check();
        else
            system = aur = flatpak = 0;
    }

    Timer {
        running: root.enabled
        interval: 2 * 60 * 1000
        onTriggered: root.check()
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
                for (const line of text.split("\n")) {
                    const i = line.indexOf("=");
                    if (i > 0)
                        counts[line.slice(0, i)] = parseInt(line.slice(i + 1)) || 0;
                }
                root.system = counts.system ?? 0;
                root.aur = counts.aur ?? 0;
                root.flatpak = counts.flatpak ?? 0;
                root.checking = false;
                if (root.total === 0)
                    StateService.set("systemUpdates.notified", 0);
                else
                    root._maybeNotify();
            }
        }
    }

    // The terminal closes when the update is done: count again
    Process {
        id: runProc
        onExited: root.check()
    }

    // notify-send prints the chosen action; it waits while the notification
    // lives (also in the history), up to 12 hours
    Process {
        id: notifyProc

        stdout: StdioCollector {
            onStreamFinished: {
                const action = text.trim();
                if (action === "update" || action === "default")
                    root.runUpdate();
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
