import QtQuick
import QtQuick.Layouts
import org.kde.kitemmodels as KItemModels
import QtQuick.Controls
import org.kde.plasma.networkmanagement as PlasmaNM
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.kcmutils
import "../lib" as Lib

Lib.DetailPage {
    id: page

    property var networkSource: null
    title: "WLAN"
    switchChecked: page.wifiOn
    emptyText: page.wifiOn ? "没有可用网络" : "WLAN 已关闭"

    footer: Lib.MoreSettingsLink {
        text: "更多 WLAN 设置"
        onClicked: KCMLauncher.openSystemSettings("kcm_networkmanagement")
    }

    PlasmaNM.Handler { id: handler }
    PlasmaNM.NetworkStatus { id: netStatus }
    PlasmaNM.AvailableDevices { id: availableDevices }
    PlasmaNM.EnabledConnections { id: enabledConnections }

    PlasmaNM.AppletProxyModel {
        id: appletProxyModel
        sourceModel: page.networkSource
    }

    readonly property bool wifiAvailable: availableDevices.wirelessDeviceAvailable
    readonly property bool wifiOn: wifiAvailable && enabledConnections.wirelessEnabled

    onSwitchToggled: {
        if (wifiAvailable) {
            handler.enableWireless(!wifiOn);
        }
    }

    Component.onCompleted: if (wifiOn) handler.requestScan()

    Timer {
        interval: 10200
        repeat: true
        running: page.wifiOn && page.visible
        onTriggered: handler.requestScan()
    }

    listView.model: KItemModels.KSortFilterProxyModel {
        sourceModel: appletProxyModel
        filterRowCallback: (row, parent) => {
            const index = sourceModel.index(row,0,parent)
            return sourceModel.data(index,sourceModel.KItemModels.KRoleNames.role("Type")) === PlasmaNM.Enums.Wireless
        }
    }
    listView.spacing: 2

    listView.delegate: Item {
        id: delegate
        width: listView.width
        height: container.height + 2

        readonly property bool predictableWirelessPassword: !Uuid && Type === PlasmaNM.Enums.Wireless &&
            (SecurityType === PlasmaNM.Enums.StaticWep ||
             SecurityType === PlasmaNM.Enums.WpaPsk ||
             SecurityType === PlasmaNM.Enums.Wpa2Psk ||
             SecurityType === PlasmaNM.Enums.SAE)

        readonly property bool isWifi: model.Type === PlasmaNM.Enums.Wireless
        readonly property int quality: isWifi && typeof model.Signal === "number" ? Math.min(100,model.Signal) : -1
        property int connectionState: ConnectionState
        property bool expanded: false
        property string phase: "idle"
        property string password: ""
        property bool showPassword: false

        readonly property color subtleBg: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.06)
        readonly property color hoverBg: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.08)
        readonly property color pressBg: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12)
        readonly property color btnBg: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.05)

        function statusText() {
            if (connectionState === PlasmaNM.Enums.Activated) {
                return SecurityType === PlasmaNM.Enums.NoneSecurity ? "已连接，开放" : "已连接，安全";
            }
            if (connectionState === PlasmaNM.Enums.Activating || phase === "connecting") {
                return "正在验证并连接";
            }
            if (phase === "password") {
                return "输入网络安全密钥";
            }
            return "";
        }

        function toggleExpand() {
            if (expanded) {
                expanded = false;
                phase = "idle";
            } else {
                expanded = true;
                phase = (connectionState === PlasmaNM.Enums.Activating) ? "connecting" : "idle";
            }
        }

        function doConnect() {
            if (predictableWirelessPassword) {
                phase = "password";
            } else if (!predictableWirelessPassword && !Uuid) {
                handler.addAndActivateConnection(DevicePath, SpecificPath);
                phase = "connecting";
            } else {
                handler.activateConnection(ConnectionPath, DevicePath, SpecificPath);
                phase = "connecting";
            }
        }

        function doNext() {
            handler.addAndActivateConnection(DevicePath, SpecificPath, password);
            phase = "connecting";
        }

        function doDisconnect() {
            handler.deactivateConnection(ConnectionPath, DevicePath);
            expanded = false;
        }

        onConnectionStateChanged: {
            if (connectionState === PlasmaNM.Enums.Activated) {
                phase = "idle";
            } else if (connectionState === PlasmaNM.Enums.Deactivated && phase === "connecting") {
                phase = "idle";
            }
        }

        Rectangle {
            id: container
            anchors.left: parent.left
            anchors.right: parent.right
            height: contentLayout.implicitHeight
            radius: 4
            color: delegate.expanded ? delegate.subtleBg
                 : (headerMA.containsMouse ? delegate.hoverBg : "transparent")
            Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }

            ColumnLayout {
                id: contentLayout
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 0

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: delegate.statusText().length ? 46 : 39

                    MouseArea {
                        id: headerMA
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: delegate.toggleExpand()
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 8

                        Lib.WifiSignal {
                            visible: delegate.quality >= 0
                            Layout.preferredWidth: 25
                            Layout.preferredHeight: 20
                            strength: delegate.quality
                            ink: Kirigami.Theme.textColor
                            secured: model.SecurityType !== PlasmaNM.Enums.NoneSecurity
                        }
                        Kirigami.Icon {
                            visible: delegate.quality < 0
                            Layout.preferredWidth: 25
                            Layout.preferredHeight: 20
                            source: model.ConnectionIcon
                            color: Kirigami.Theme.textColor
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            PlasmaComponents3.Label {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: model.ItemUniqueName
                                color: Kirigami.Theme.textColor
                                font.pixelSize: 13
                                font.bold: connectionState === PlasmaNM.Enums.Activated
                                elide: Text.ElideRight
                            }

                            PlasmaComponents3.Label {
                                visible: delegate.statusText().length > 0
                                text: delegate.statusText()
                                color: Kirigami.Theme.textColor
                                opacity: 0.5
                                font.pixelSize: 11
                            }
                        }

                        PlasmaComponents3.Label {
                            visible: delegate.quality >= 0
                            text: delegate.quality + "%"
                            font.pixelSize: 12
                            font.weight: delegate.connectionState === PlasmaNM.Enums.Activated ? Font.DemiBold : Font.Normal
                            color: Kirigami.Theme.textColor
                            opacity: delegate.connectionState === PlasmaNM.Enums.Activated ? 1 : .8
                            horizontalAlignment: Text.AlignRight
                            Layout.minimumWidth: 38
                        }
                        Item {
                            visible: delegate.connectionState === PlasmaNM.Enums.Activated
                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 24
                            opacity: infoMA.containsMouse ? 1 : .78
                            Accessible.role: Accessible.Button
                            Accessible.name: "网络设置"
                            Accessible.onPressAction: KCMLauncher.openSystemSettings("kcm_networkmanagement")
                            Rectangle {
                                width: 16; height: 16; radius: 8
                                anchors.centerIn: parent
                                border.color: Kirigami.Theme.textColor
                                color: "transparent"
                                Text { anchors.centerIn: parent; text: "i"; font.pixelSize: 11; font.bold: true; color: Kirigami.Theme.textColor }
                            }

                            MouseArea {
                                id: infoMA
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: KCMLauncher.openSystemSettings("kcm_networkmanagement")
                            }
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: delegate.expanded ? expandedCol.implicitHeight : 0
                    clip: true
                    Behavior on Layout.preferredHeight { NumberAnimation { duration: 180; easing.type: Easing.OutQuad } }

                    ColumnLayout {
                        id: expandedCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 0

                        Item { Layout.fillWidth: true; Layout.preferredHeight: 8 }

                        // Idle: Connect button
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            visible: delegate.expanded && delegate.phase === "idle"
                                    && connectionState !== PlasmaNM.Enums.Activated
                                    && connectionState !== PlasmaNM.Enums.Activating

                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 30

                                Rectangle {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 90
                                    height: 30
                                    radius: 4
                                    color: connectBtnMA.containsPress ? delegate.pressBg
                                         : connectBtnMA.containsMouse ? delegate.hoverBg
                                         : delegate.btnBg
                                    Behavior on color { ColorAnimation { duration: 100 } }

                                    PlasmaComponents3.Label {
                                        anchors.centerIn: parent
                                        text: "连接"
                                        color: Kirigami.Theme.textColor
                                        font.pixelSize: 13
                                    }

                                    MouseArea {
                                        id: connectBtnMA
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: delegate.doConnect()
                                    }
                                }
                            }
                        }

                        // Password phase
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            visible: delegate.expanded && delegate.phase === "password"

                            PlasmaComponents3.Label {
                                text: "输入网络安全密钥"
                                color: Kirigami.Theme.textColor
                                opacity: 0.7
                                font.pixelSize: 12
                            }

                            TextField {
                                id: pwField
                                Layout.fillWidth: true
                                echoMode: delegate.showPassword ? TextInput.Normal : TextInput.Password
                                text: delegate.password
                                onTextEdited: delegate.password = text
                                font.pixelSize: 13
                                placeholderText: "密码"
                                validator: RegularExpressionValidator {
                                    regularExpression: SecurityType === PlasmaNM.Enums.StaticWep
                                        ? /^(?:.{5}|[0-9a-fA-F]{10}|.{13}|[0-9a-fA-F]{26}){1}$/
                                        : /^(?:.{8,64}){1}$/
                                }
                                onAccepted: if (acceptableInput) delegate.doNext()

                                Item {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 22
                                    height: 22

                                    Kirigami.Icon {
                                        anchors.centerIn: parent
                                        width: 20
                                        height: 20
                                        source: delegate.showPassword ? "view-visible" : "view-hidden"
                                        color: Kirigami.Theme.textColor
                                        isMask: true
                                        opacity: eyeMA.containsMouse ? 1 : 0.6
                                    }

                                    MouseArea {
                                        id: eyeMA
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: delegate.showPassword = !delegate.showPassword
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Item { Layout.fillWidth: true }

                                // Cancel
                                Item {
                                    Layout.preferredWidth: 80
                                    Layout.preferredHeight: 30

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 4
                                        color: cancelBtnMA.containsPress ? delegate.pressBg
                                             : cancelBtnMA.containsMouse ? delegate.hoverBg
                                             : delegate.btnBg
                                        Behavior on color { ColorAnimation { duration: 100 } }

                                        PlasmaComponents3.Label {
                                            anchors.centerIn: parent
                                            text: "取消"
                                            color: Kirigami.Theme.textColor
                                            font.pixelSize: 13
                                        }

                                        MouseArea {
                                            id: cancelBtnMA
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: { delegate.phase = "idle"; delegate.password = ""; }
                                        }
                                    }
                                }

                                // Next (primary)
                                Item {
                                    Layout.preferredWidth: 80
                                    Layout.preferredHeight: 30

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 4
                                        color: nextBtnMA.containsPress ? Qt.darker(Kirigami.Theme.highlightColor, 1.1)
                                             : Kirigami.Theme.highlightColor
                                        opacity: pwField.acceptableInput ? 1 : 0.4
                                        Behavior on color { ColorAnimation { duration: 100 } }

                                        PlasmaComponents3.Label {
                                            anchors.centerIn: parent
                                            text: "下一步"
                                            color: "#FFFFFF"
                                            font.pixelSize: 13
                                        }

                                        MouseArea {
                                            id: nextBtnMA
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: if (pwField.acceptableInput) delegate.doNext()
                                        }
                                    }
                                }
                            }
                        }

                        // Connecting phase
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            visible: delegate.expanded && delegate.phase === "connecting"

                            PlasmaComponents3.Label {
                                text: "正在验证并连接"
                                color: Kirigami.Theme.textColor
                                opacity: 0.7
                                font.pixelSize: 12
                            }

                            PlasmaComponents3.ProgressBar {
                                Layout.fillWidth: true
                                indeterminate: true
                            }
                        }

                        // Connected phase
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            visible: delegate.expanded && connectionState === PlasmaNM.Enums.Activated

                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 30

                                Rectangle {
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 100
                                    height: 30
                                    radius: 4
                                    color: discBtnMA.containsPress ? delegate.pressBg
                                         : discBtnMA.containsMouse ? delegate.hoverBg
                                         : delegate.btnBg
                                    Behavior on color { ColorAnimation { duration: 100 } }

                                    PlasmaComponents3.Label {
                                        anchors.centerIn: parent
                                        text: "断开连接"
                                        color: Kirigami.Theme.textColor
                                        font.pixelSize: 13
                                    }

                                    MouseArea {
                                        id: discBtnMA
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: delegate.doDisconnect()
                                    }
                                }
                            }
                        }

                        Item { Layout.fillWidth: true; Layout.preferredHeight: 8 }
                    }
                }
            }
        }
    }
}
