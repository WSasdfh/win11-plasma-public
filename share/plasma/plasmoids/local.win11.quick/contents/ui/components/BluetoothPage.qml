import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.bluezqt as BluezQt
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kcmutils
import "../lib" as Lib

Lib.DetailPage {
    id: page

    title: "蓝牙"
    switchChecked: page.btOn
    emptyText: page.btOn ? "没有已配对的设备" : "蓝牙已关闭"

    footer: Lib.MoreSettingsLink {
        text: "更多蓝牙设置"
        onClicked: KCMLauncher.openSystemSettings("kcm_bluetooth")
    }

    readonly property QtObject btManager: BluezQt.Manager
    readonly property bool btOn: btManager.bluetoothOperational

    function toggleBluetooth() {
        var enable = !btManager.bluetoothOperational;
        btManager.bluetoothBlocked = !enable;
        for (var i = 0; i < btManager.adapters.length; ++i) {
            btManager.adapters[i].powered = enable;
        }
    }

    onSwitchToggled: page.toggleBluetooth()

    listView.header: PlasmaComponents3.Button {
        width: listView.width
        height: 32
        text: "添加设备"
        icon.name: "list-add"
        flat: true
        visible: page.btOn

        onClicked: KCMLauncher.openSystemSettings("kcm_bluetooth")
    }

    listView.model: btManager.devices
    listView.delegate: Item {
        width: listView.width
        height: 44

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            radius: 4
            color: ma.containsMouse ? Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.08) : "transparent"

            MouseArea {
                id: ma
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (modelData.connected) {
                        modelData.disconnectFromDevice();
                    } else {
                        modelData.connectToDevice();
                    }
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 8

                Kirigami.Icon {
                    width: 20
                    height: 20
                    source: modelData.icon || "bluetooth"
                    color: Kirigami.Theme.textColor
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    PlasmaComponents3.Label {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: modelData.name
                        color: Kirigami.Theme.textColor
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }

                    PlasmaComponents3.Label {
                        text: modelData.connected ? "已连接" : "未连接"
                        color: Kirigami.Theme.textColor
                        opacity: modelData.connected ? 0.5 : 0.3
                        font.pixelSize: 11
                    }
                }
            }
        }
    }
}
