import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as Core
import org.kde.plasma.components as PC
import org.kde.kirigami as K
import org.kde.kcmutils
import org.kde.plasma.networkmanagement as NM
import org.kde.bluezqt as Blue
import org.kde.plasma.private.battery as Battery
import org.kde.plasma.private.volume as Vol
import org.kde.plasma.private.batterymonitor as Power
import org.kde.notificationmanager as Notify
import "lib" as Lib
import "components" as C
import "js/funcs.js" as Funcs

PlasmoidItem {
    id: root
    preferredRepresentation: compactRepresentation
    Plasmoid.status: Core.Types.ActiveStatus
    Plasmoid.backgroundHints: Core.Types.NoBackground
    readonly property var sink: Vol.PreferredDevice.sink
    readonly property var mic: Vol.PreferredDevice.source
    readonly property var bt: Blue.Manager
    readonly property string audioIcon: Funcs.volIconName(sink ? sink.volume : 0,!sink || sink.muted)
    readonly property string netIcon: connection.connectionIcon || "network-offline"
    readonly property bool hasBattery: batt.hasCumulative
    readonly property bool hasProfile: power.isPowerProfileDaemonInstalled && power.profiles.indexOf("power-saver") >= 0
    property string detail: ""
    property string previousProfile: "balanced"
    function settings(kcm) { root.expanded=false; KCMLauncher.openSystemSettings(kcm) }
    NM.ConnectionIcon { id: connection }
    NM.NetworkModel { id: networks }
    Lib.WifiStatus { id: wireless; model: networks }
    readonly property int strength: wifi.wirelessEnabled && hardware.wirelessDeviceAvailable ? wireless.strength : -1
    readonly property bool showWifi: strength >= 0 && netIcon.startsWith("network-wireless") && !connection.connecting
    NM.EnabledConnections { id: wifi }
    NM.AvailableDevices { id: hardware }
    NM.Handler { id: handler }
    Battery.BatteryControlModel { id: batt }
    Power.PowerProfilesControl { id: power }
    Notify.Settings { id: prefs }
    toolTipMainText: "快捷设置"
    toolTipSubText: (strength>=0 ? "Wi-Fi 信号 " + strength + "%  ·  " : "") + (sink ? (sink.muted ? "已静音" : "音量 " + Math.round(sink.volume/655.36) + "%") : "无音频设备") + (hasBattery ? "  ·  电池 " + batt.percent + "%" : "")
    onExpandedChanged: open => { if (!open) detail="" }
    Connections {
        target: Plasmoid.configuration
        function onPreviewChanged() {
            const v=Plasmoid.configuration.preview
            if (v>0) {
                root.detail=["","","Network","Bluetooth","Volume"][v] || ""
                root.expanded=true
                autoClose.restart()
            }
        }
    }
    Timer { id: autoClose; interval: 3500; onTriggered: { root.expanded=false; Plasmoid.configuration.preview=0 } }
    compactRepresentation: Item {
        Layout.preferredWidth: root.hasBattery ? 82 : 56
        Layout.minimumWidth: Layout.preferredWidth
        Layout.maximumWidth: Layout.preferredWidth
        Accessible.role: Accessible.Button
        Accessible.name: root.toolTipMainText
        Accessible.onPressAction: root.expanded=!root.expanded
        Rectangle {
            anchors.fill: parent; anchors.margins: 3; radius: 5
            color: root.expanded || compactMouse.containsMouse ? "#88ffffff" : "transparent"
        }
        Row {
            anchors.centerIn: parent
            spacing: 5
            Lib.WifiSignal { visible:root.showWifi; width:19; height:19; strength:root.strength }
            K.Icon { visible:!root.showWifi; width:19; height:19; source:root.netIcon; isMask:true; color:"#202020" }
            K.Icon { width:19; height:19; source:root.audioIcon; isMask:true; color:"#202020" }
            Item {
                width:20; height:19; visible: root.hasBattery
                Rectangle {
                    width:18; height:11; radius:2.6; anchors.verticalCenter:parent.verticalCenter
                    border.color:"#262626"; color:"transparent"
                    Rectangle { x:2; y:2; radius:1; width:Math.max(0,14*batt.percent/100); height:7; color:batt.pluggedIn ? "#168349" : batt.percent < 15 ? "#bc3421" : "#222222" }
                    Rectangle { x:19; y:4; width:1; height:3; color:"#222222" }
                }
            }
        }
        MouseArea {
            id:compactMouse
            anchors.fill:parent; hoverEnabled:true; acceptedButtons:Qt.LeftButton|Qt.MiddleButton
            onClicked: m=>{ if(m.button===Qt.MiddleButton && root.sink) root.sink.muted=!root.sink.muted; else root.expanded=!root.expanded }
            onWheel: w=>{ if(root.sink && w.angleDelta.y!==0) root.sink.volume=Math.max(0,Math.min(65536,root.sink.volume+Math.sign(w.angleDelta.y)*1311)) }
        }
    }
    fullRepresentation: Item {
        id: pop
        Layout.minimumWidth: 344
        Layout.maximumWidth: 344
        Layout.preferredWidth: 344
        Layout.minimumHeight: root.detail ? 420 : 338
        Layout.maximumHeight: Layout.minimumHeight
        Layout.preferredHeight: Layout.minimumHeight
        Keys.onEscapePressed: { if(root.detail) root.detail=""; else root.expanded=false }
        ColumnLayout {
            anchors.fill:parent
            visible: root.detail===""
            spacing: 0
            GridLayout {
                Layout.fillWidth:true; Layout.leftMargin:12; Layout.rightMargin:12; Layout.topMargin:12
                columns:3; columnSpacing:10; rowSpacing:14
                Lib.SplitTile {
                    label: root.strength>=0 ? "WLAN  " + root.strength + "%" : "WLAN"
                    strength: root.strength
                    tooltipText:active?"关闭 WLAN":"打开 WLAN"
                    iconSource: "network-wireless-offline"
                    active:hardware.wirelessDeviceAvailable && wifi.wirelessEnabled
                    onClicked: { if(hardware.wirelessDeviceAvailable) handler.enableWireless(!active); else root.settings("kcm_networkmanagement") }
                    onArrowClicked: root.detail="Network"
                    onRightClicked:root.settings("kcm_networkmanagement")
                }
                Lib.SplitTile {
                    label:"蓝牙"; tooltipText:active?"关闭蓝牙":"打开蓝牙"
                    iconSource:"network-bluetooth-symbolic"
                    active: root.bt.bluetoothOperational
                    onClicked: Funcs.toggleBluetooth(root.bt)
                    onArrowClicked: root.detail="Bluetooth"
                    onRightClicked:root.settings("kcm_bluetooth")
                }
                Lib.Tile {
                    label:"飞行模式"; tooltipText:label
                    iconSource:"network-flightmode-on-symbolic"
                    active:NM.Configuration.airplaneModeEnabled
                    onClicked:{ const val=!active; handler.enableAirplaneMode(val); NM.Configuration.airplaneModeEnabled=val }
                }
                Lib.Tile {
                    label:"节电模式"; tooltipText:label; visible:root.hasProfile
                    iconSource:"battery-low-symbolic"
                    active:power.activeProfile==="power-saver"
                    onClicked: { if (!active) { root.previousProfile=power.activeProfile || "balanced"; power.setProfile("power-saver") } else power.setProfile(root.previousProfile) }
                    onRightClicked:root.settings("kcm_powerdevilprofilesconfig")
                }
                Lib.Tile {
                    label:"夜间模式"; tooltipText:"打开夜间颜色设置"; visible:!root.hasProfile
                    iconSource:"redshift-status-on-symbolic"
                    onClicked:root.settings("kcm_nightlight")
                }
                Lib.Tile {
                    label:"免打扰"; tooltipText:active?"关闭免打扰":"开启免打扰"
                    iconSource:active?"notifications-disabled":"notifications"
                    active:prefs.notificationsInhibitedUntil.getTime()>Date.now()
                    onClicked: { if(active) prefs.notificationsInhibitedUntil=undefined; else prefs.notificationsInhibitedUntil=new Date(Date.now()+365*86400000); prefs.save() }
                    onRightClicked:root.settings("kcm_notifications")
                }
                Lib.Tile {
                    label:"麦克风静音"; tooltipText:label
                    iconSource:active?"audio-input-microphone-muted":"microphone-sensitivity-high"
                    active: root.mic ? root.mic.muted : false
                    onClicked: { if(root.mic) root.mic.muted=!active; else root.settings("kcm_pulseaudio") }
                    onRightClicked: root.settings("kcm_pulseaudio")
                }
            }
            Item {Layout.fillHeight:true}
            C.BrightnessSlider {
                Layout.fillWidth:true; Layout.leftMargin:14; Layout.rightMargin:12; Layout.preferredHeight:38
                panelScreenGeometry:root.screenGeometry || Qt.rect(0,0,0,0)
                panelScreenIndex:Plasmoid.containment.screen
                showArrow:true
                onArrowClicked:root.settings("kcm_kscreen")
            }
            C.VolumeSlider {
                Layout.fillWidth:true; Layout.leftMargin:14; Layout.rightMargin:12; Layout.topMargin:6; Layout.preferredHeight:38
                onArrowClicked:root.detail="Volume"
            }
            Rectangle {
                Layout.fillWidth:true; Layout.preferredHeight:48; Layout.topMargin:15; Layout.leftMargin:-8; Layout.rightMargin:-8; Layout.bottomMargin:-8
                color:"#0b466092"; radius:5
                Rectangle {height:1; width:parent.width; color:"#14000000"}
                RowLayout {
                    anchors.fill:parent; anchors.leftMargin:12; anchors.rightMargin:12
                    PC.ToolButton {
                        icon.name:"battery-full"; text:root.hasBattery ? batt.percent+"%" + (batt.pluggedIn?"  ·  已接通电源":"") : "电源"
                        onClicked:root.settings("kcm_powerdevilprofilesconfig")
                    }
                    Item {Layout.fillWidth:true}
                    PC.ToolButton {icon.name:"preferences-system"; Accessible.name:"系统设置"; onClicked: {root.expanded=false; KCMLauncher.openSystemSettings("kcm_landingpage")}}
                }
            }
        }
        ColumnLayout {
            anchors.fill:parent; visible:root.detail!==""
            Loader {
                id: body
                Layout.fillHeight:true; Layout.fillWidth:true
                source:root.detail ? "components/"+root.detail+"Page.qml" : ""
                onLoaded: {
                    if (root.detail==="Network") item.networkSource=networks
                    item.back.connect(function(){root.detail=""})
                }
            }
            Loader {Layout.fillWidth:true; sourceComponent:body.item ? body.item.footer : null}
            PC.Button { visible:body.status===Loader.Error; text:"返回"; onClicked:root.detail="" }
        }
    }
}
