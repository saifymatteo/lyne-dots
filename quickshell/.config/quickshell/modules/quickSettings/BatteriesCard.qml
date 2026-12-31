pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.config
import qs.services
import "../../components/"

// Batteries of the connected Bluetooth devices and of the KDE Connect ones in
// reach, as tiles like the toggles' with a ring for the level around the
// icon. A click on a Bluetooth one opens its page
Card {
    id: root

    readonly property var phones: PhoneService.devices.filter(dev => dev.reachable && dev.battery >= 0).map(dev => ({
                name: dev.name,
                icon: PhoneService.deviceIcon(dev.type),
                level: dev.battery,
                charging: dev.charging,
                page: ""
            }))
    // Bluetooth doesn't tell whether a device is charging
    readonly property var batteries: BluetoothService.batteries.map(dev => Object.assign({
                charging: false,
                page: "bluetooth"
            }, dev)).concat(phones)
    readonly property int count: batteries.length

    CardHeader {
        icon: "\u{f0079}" // md-battery
        title: I18n.tr("Batteries")
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        uniformCellWidths: true
        columnSpacing: Config.spacing
        rowSpacing: Config.spacing

        Repeater {
            // By index: a new array on every level change would rebuild the
            // tiles instead of animating their rings
            model: root.count

            Rectangle {
                id: tile

                required property int index
                readonly property var battery: root.batteries[index] ?? null
                readonly property int level: battery?.level ?? 0
                readonly property bool charging: battery?.charging ?? false
                readonly property bool low: level < 20 && !charging
                readonly property string page: battery?.page ?? ""
                readonly property bool hovered: tileMouse.containsMouse
                readonly property int ringSize: Config.fontSizeIconSmall * 2

                Layout.fillWidth: true
                implicitHeight: ringSize + Config.padding * 2
                radius: Config.radiusLarge
                color: hovered ? Config.surface2Color : Config.surface1Color

                Behavior on color {
                    enabled: !Config.themeTransitioning
                    ColorAnimation {
                        duration: Config.animDurationShort
                    }
                }

                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    // Not `enabled`: a disabled MouseArea still sets the cursor
                    visible: tile.page !== ""
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: QuickSettingsService.showPage(tile.page)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Config.padding
                    anchors.rightMargin: Config.padding
                    spacing: Config.spacing

                    ProgressRing {
                        implicitWidth: tile.ringSize
                        implicitHeight: tile.ringSize
                        strokeWidth: 3
                        value: tile.level
                        color: tile.charging ? Config.successColor : tile.low ? Config.errorColor : Config.accentColor
                        // The default track is the tile's hover color
                        trackColor: tile.hovered ? Config.surface3Color : Config.surface2Color

                        Text {
                            anchors.centerIn: parent
                            text: tile.battery?.icon ?? ""
                            font.family: Config.font
                            font.pixelSize: Config.fontSizeNormal
                            color: Config.textColor
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        Text {
                            Layout.fillWidth: true
                            text: tile.battery?.name ?? ""
                            elide: Text.ElideRight
                            font.family: Config.font
                            font.pixelSize: Config.fontSizeNormal
                            font.bold: true
                            color: Config.textColor
                        }

                        Text {
                            Layout.fillWidth: true
                            text: tile.level + "%"
                            font.family: Config.font
                            font.pixelSize: Config.fontSizeSmall
                            color: tile.low ? Config.errorColor : Config.subtextColor
                        }
                    }
                }
            }
        }

        // Keeps a single tile at half the row, like the toggles
        Item {
            visible: root.count === 1
            Layout.fillWidth: true
        }
    }
}
