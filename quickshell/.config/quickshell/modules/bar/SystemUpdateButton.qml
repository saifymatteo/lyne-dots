pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.services
import "../../components/"

// Pending system and app updates (SystemUpdateService), shown only when there
// are some: the count beside md-update. Click: update everything in the
// floating terminal; right click: count again
BarButton {
    id: root

    visible: SystemUpdateService.enabled && (SystemUpdateService.total > 0 || SystemUpdateService.running)
    active: SystemUpdateService.running
    contentItem: content
    onClicked: SystemUpdateService.runUpdate()
    onRightClicked: SystemUpdateService.check()

    RowLayout {
        id: content
        anchors.centerIn: parent
        spacing: Math.round(Config.padding / 2)

        // md-update
        Text {
            text: "\u{f06b0}"
            font.family: Config.font
            font.pixelSize: Config.fontSizeNormal
            color: root.active ? Config.accentColor : Config.subtextColor
        }

        Text {
            text: SystemUpdateService.total > 999 ? "999+" : SystemUpdateService.total
            font.family: Config.font
            font.pixelSize: Config.fontSizeSmall
            font.bold: true
            color: root.active ? Config.accentColor : Config.textColor
        }
    }

    QsToolTip {
        text: I18n.trn("%n update available", "%n updates available", SystemUpdateService.total)
        shown: root.hovered && !SystemUpdateService.running
    }
}
