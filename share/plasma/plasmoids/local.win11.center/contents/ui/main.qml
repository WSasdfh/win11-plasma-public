import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as Core
import org.kde.plasma.clock as Time
import org.kde.plasma.components as PC
import org.kde.kirigami as K
import org.kde.notificationmanager as NM
import org.kde.kcmutils

PlasmoidItem {
    id: root
    preferredRepresentation: compactRepresentation
    Plasmoid.status: Core.Types.ActiveStatus
    Plasmoid.backgroundHints: Core.Types.NoBackground
    Time.Clock {id: clock; trackSeconds: false}
    readonly property date today: clock.dateTime
    readonly property bool dnd: prefs.notificationsInhibitedUntil.getTime()>today.getTime() || prefs.notificationsInhibitedByApplication
    readonly property int unread: history.unreadNotificationsCount
    readonly property bool testing: Plasmoid.configuration.preview>0
    property bool inspecting:false
    property date selected: new Date()
    property date month: new Date()
    property bool folded:false
    function resetDate() {
        selected=today
        month=new Date(today.getFullYear(),today.getMonth(),1,12)
    }
    function toggleDnd() {
        if (prefs.notificationsInhibitedUntil.getTime()>Date.now()) prefs.notificationsInhibitedUntil=undefined
        else if (prefs.notificationsInhibitedByApplication) { KCMLauncher.openSystemSettings("kcm_notifications");return }
        else prefs.notificationsInhibitedUntil=new Date(Date.now()+365*86400000)
        prefs.save()
    }
    toolTipMainText:Qt.locale("zh_CN").toString(today,"yyyy年M月d日 dddd")
    toolTipSubText:dnd ? "免打扰已开启" : (unread ? unread+" 条未读通知" : "通知中心和日历")
    onExpandedChanged: open=>{
        if(open) { inspecting=testing; resetDate() }
        else { if(!inspecting && history.unreadNotificationsCount>0) history.lastRead=undefined; inspecting=false }
    }
    Connections {
        target:Plasmoid.configuration
        function onPreviewChanged() {
            if (Plasmoid.configuration.preview>0) {root.inspecting=true;root.expanded=true;autoClose.restart()}
        }
    }
    Timer {id:autoClose; interval:3600; onTriggered:{root.expanded=false;Plasmoid.configuration.preview=0}}
    NM.Settings {id:prefs}
    NM.Notifications {
        id:history
        showExpired:true
        showDismissed:true
        showJobs:prefs.jobsInNotifications
        groupMode:NM.Notifications.GroupDisabled
        sortMode:NM.Notifications.SortByDate
        ignoreBlacklistDuringInhibition:true
        blacklistedDesktopEntries:prefs.historyBlacklistedApplications
        blacklistedNotifyRcNames:prefs.historyBlacklistedServices
        urgencies:NM.Notifications.CriticalUrgency | NM.Notifications.NormalUrgency | (prefs.lowPriorityHistory ? NM.Notifications.LowUrgency : 0)
    }
    compactRepresentation: Item {
        Layout.minimumWidth: 110
        Layout.maximumWidth: 110
        Layout.preferredWidth: 110
        Accessible.role:Accessible.Button
        Accessible.name:root.toolTipMainText+"  "+root.toolTipSubText
        Accessible.onPressAction:root.expanded=!root.expanded
        Rectangle { anchors.fill:parent; anchors.margins:3; radius:5; color:openButton.containsMouse||root.expanded?"#88ffffff":"transparent" }
        Row {
            anchors.centerIn:parent; spacing:7
            Column {
                width:74
                PC.Label {width:parent.width;horizontalAlignment:Text.AlignRight;text:Qt.formatTime(root.today,"HH:mm");font.pixelSize:13}
                PC.Label {width:parent.width;horizontalAlignment:Text.AlignRight;text:Qt.formatDate(root.today,"yyyy/M/d");font.pixelSize:13}
            }
            K.Icon {
                width:17;height:17;anchors.verticalCenter:parent.verticalCenter
                source:root.dnd?"notifications-disabled":"notifications"; isMask:true; color:root.unread?"#0067c0":"#202020"
                Rectangle { visible:root.unread>0 && !root.dnd; width:7;height:7;radius:4;color:"#0067c0"; border.color:"white";anchors.right:parent.right;anchors.top:parent.top }
            }
        }
        MouseArea {id:openButton;anchors.fill:parent;hoverEnabled:true;onClicked:root.expanded=!root.expanded}
    }
    fullRepresentation: Item {
        id:panel
        readonly property int panelHeight:Math.min(646,Math.max(400,root.screenGeometry.height-130))
        Layout.preferredWidth:348
        Layout.minimumWidth:348
        Layout.maximumWidth:348
        Layout.minimumHeight:panelHeight
        Layout.maximumHeight:panelHeight
        Layout.preferredHeight:panelHeight
        ColumnLayout {
            anchors.fill:parent; spacing:10
            RowLayout {
                Layout.fillWidth:true;Layout.leftMargin:10;Layout.rightMargin:5;Layout.topMargin:5;spacing:4
                PC.Label {text:"通知";font.pixelSize:17;font.weight:Font.DemiBold;Layout.fillWidth:true}
                PC.ToolButton {icon.name:root.dnd?"notifications-disabled":"notifications";Accessible.name:root.dnd?"关闭免打扰":"开启免打扰";onClicked:root.toggleDnd();Controls.ToolTip.text:Accessible.name;Controls.ToolTip.visible:hovered}
                PC.ToolButton {icon.name:"preferences-system"; Accessible.name:"通知设置";onClicked:{root.expanded=false;KCMLauncher.openSystemSettings("kcm_notifications")}}
                PC.Button {text:"全部清除"; font.pixelSize:12;visible:history.expiredNotificationsCount>0 && history.count>0; onClicked:history.clear(NM.Notifications.ClearExpired)}
            }
            Item {
                Layout.fillWidth:true;Layout.fillHeight:true;Layout.leftMargin:5;Layout.rightMargin:5
                Column {
                    anchors.centerIn:parent;spacing:10;visible:history.count===0
                    K.Icon {anchors.horizontalCenter:parent.horizontalCenter;width:30;height:30;source:root.dnd?"notifications-disabled":"notifications";isMask:true;color:"#737b85"}
                    PC.Label {anchors.horizontalCenter:parent.horizontalCenter;text:root.dnd?"已开启免打扰":"没有新通知";color:"#565e68";font.pixelSize:14}
                }
                ListView {
                    id:list
                    anchors.fill:parent; clip:true; spacing:6
                    model:history
                    boundsBehavior:Flickable.StopAtBounds
                    Controls.ScrollBar.vertical:PC.ScrollBar {}
                    delegate:Rectangle {
                        id:card
                        required property int index
                        required property string applicationName
                        required property string applicationIconName
                        required property string summary
                        required property string body
                        required property date created
                        required property bool closable
                        required property bool hasDefaultAction
                        required property var actionLabels
                        required property var actionNames
                        readonly property bool masked: root.testing && (summary!=="通知中心已连接" || applicationName!=="桌面设置")
                        property bool more:false
                        width:ListView.view.width-4
                        height:cardBody.implicitHeight+20
                        radius:8;color:hit.containsMouse?"#ffffff":"#d9ffffff";border.color:"#16000000"
                        MouseArea {
                            id:hit;anchors.fill:parent;hoverEnabled:true
                            onClicked: {
                                if(card.hasDefaultAction){history.invokeDefaultAction(history.index(card.index,0));root.expanded=false}
                                else card.more=!card.more
                            }
                        }
                        ColumnLayout {
                            id:cardBody
                            anchors.left:parent.left;anchors.right:parent.right;anchors.top:parent.top;anchors.margins:10;spacing:4
                            RowLayout {
                                Layout.fillWidth:true;spacing:7
                                K.Icon {Layout.preferredWidth:17;Layout.preferredHeight:17;source:card.masked?"notifications":(card.applicationIconName||"notifications")}
                                PC.Label {textFormat:Text.PlainText;text:card.masked?"通知":card.applicationName;Layout.fillWidth:true;font.pixelSize:12;elide:Text.ElideRight}
                                PC.Label {text:Qt.formatTime(card.created,"HH:mm");font.pixelSize:11;color:"#666666"}
                                PC.ToolButton {icon.name:"window-close-symbolic";Layout.preferredWidth:24;Layout.preferredHeight:24;visible:card.closable;Accessible.name:"关闭通知";onClicked:history.close(history.index(card.index,0))}
                            }
                            PC.Label {Layout.fillWidth:true;textFormat:Text.PlainText;text:card.masked?"预览时隐藏通知内容":card.summary;visible:text!=="";font.pixelSize:14;font.weight:Font.DemiBold;elide:Text.ElideRight}
                            PC.Label {
                                Layout.fillWidth:true;textFormat:Text.PlainText
                                text:card.masked?"":card.body.replace(/<br\s*\/?\s*>/gi,"\n").replace(/<[^>]*>/g,"").replace(/&lt;/g,"<").replace(/&gt;/g,">").replace(/&amp;/g,"&").replace(/&quot;/g,'"').trim()
                                visible:text!=="";font.pixelSize:13;color:"#42464b";wrapMode:Text.Wrap;maximumLineCount:card.more?100:3;elide:Text.ElideRight
                            }
                            Flow {
                                Layout.fillWidth:true;spacing:4;visible:!card.masked && card.actionLabels.length>0
                                Repeater {
                                    model:card.masked?[]:card.actionLabels
                                    PC.Button {required property int index;required property string modelData;text:modelData;font.pixelSize:12;onClicked:history.invokeAction(history.index(card.index,0),card.actionNames[index])}
                                }
                            }
                        }
                    }
                }
            }
            Rectangle {Layout.fillWidth:true;Layout.preferredHeight:1;color:"#23000000"}
            RowLayout {
                Layout.leftMargin:10;Layout.rightMargin:6;Layout.fillWidth:true;spacing:6
                PC.Label {
                    text:Qt.locale("zh_CN").toString(root.today,"M月d日  dddd");font.pixelSize:15;font.weight:Font.DemiBold;Layout.fillWidth:true
                    MouseArea {anchors.fill:parent;onClicked:root.resetDate()}
                }
                PC.ToolButton {icon.name:root.folded?"arrow-up":"arrow-down";Accessible.name:root.folded?"展开日历":"收起日历";onClicked:root.folded=!root.folded}
            }
            ColumnLayout {
                visible:!root.folded;Layout.fillWidth:true;Layout.leftMargin:6;Layout.rightMargin:6;Layout.bottomMargin:8;spacing:6
                RowLayout {
                    Layout.fillWidth:true
                    PC.Label {text:Qt.formatDate(root.month,"yyyy年M月");Layout.fillWidth:true;font.pixelSize:14;font.weight:Font.DemiBold;Layout.leftMargin:5}
                    PC.ToolButton {text:"今天";font.pixelSize:12;onClicked:root.resetDate()}
                    PC.ToolButton {icon.name:"go-previous";Accessible.name:"上个月";onClicked:root.month=new Date(root.month.getFullYear(),root.month.getMonth()-1,1,12)}
                    PC.ToolButton {icon.name:"go-next";Accessible.name:"下个月";onClicked:root.month=new Date(root.month.getFullYear(),root.month.getMonth()+1,1,12)}
                }
                GridLayout {
                    columns:7;rowSpacing:2;columnSpacing:0;Layout.fillWidth:true
                    Repeater {
                        model:["一","二","三","四","五","六","日"]
                        PC.Label {required property string modelData;text:modelData;Layout.fillWidth:true;Layout.preferredWidth:1;Layout.preferredHeight:28;horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter;font.pixelSize:12;color:"#636870"}
                    }
                    Repeater {
                        model:42
                        Item {
                            id:day
                            required property int index
                            readonly property date value:new Date(root.month.getFullYear(),root.month.getMonth(),1+index-((root.month.getDay()+6)%7),12)
                            readonly property bool current:value.toDateString()===root.today.toDateString()
                            readonly property bool chosen:value.toDateString()===root.selected.toDateString()
                            Layout.preferredWidth:1;Layout.fillWidth:true;Layout.preferredHeight:panel.panelHeight<560?27:36
                            Rectangle {
                                anchors.centerIn:parent;width:Math.min(34,day.height);height:width;radius:width/2
                                color:day.current?"#0067c0":dateMouse.containsMouse?"#14000000":"transparent"
                                border.color:day.chosen&&!day.current?"#0067c0":"transparent"
                                PC.Label {anchors.centerIn:parent;text:day.value.getDate();font.pixelSize:13;color:day.current?"white":day.value.getMonth()===root.month.getMonth()?"#202020":"#92969b"}
                            }
                            MouseArea {id:dateMouse;anchors.fill:parent;hoverEnabled:true;onClicked:{root.selected=day.value;root.month=new Date(day.value.getFullYear(),day.value.getMonth(),1,12)}}
                        }
                    }
                }
            }
        }
    }
}
