// SPDX-License-Identifier: GPL-3.0-or-later
// Windows 11 pinned page, based on the original page by Jeysef.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PC
import org.kde.kirigami as K
import "../components"
import "../code/tools.js" as Tools
import "../code/PinLayout.js" as Pins

FocusScope {
    id: board
    property alias favoritesList: outer
    property var sourceModel
    property var contextMenu
    property string savedLayout: ""
    property var apps: ({})
    property var entries: []
    property string folderKey: ""
    readonly property var folder: entries.find(e => e.key === folderKey && e.apps) || null
    readonly property var childrenList: folder ? folder.apps.map(k => ({key:k})) : []
    property var moving: null
    property bool fromFolder: false
    property point pointer
    property var drop: null
    property bool outside: false
    readonly property color accent: K.Theme.highlightColor
    readonly property color ink: K.Theme.textColor
    signal showAllAppsRequested
    signal keyNavUpFromList
    signal launched
    signal saved(string json)

    // Kicker remains responsible for launching apps and providing all native actions.
    Item {
        visible: false
        Repeater {
            id: records
            model: board.sourceModel
            delegate: Item {
                readonly property int row: index
                readonly property string key: String(Tools.resolveFavoriteId(model.favoriteId, model.url) || model.display || "")
                readonly property string label: model.display || ""
                readonly property var icon: model.decoration || ""
                readonly property bool disabled: !!model.disabled
                function actions() {
                    return Tools.buildAppActions(i18n, board.sourceModel, model.favoriteId, model.url, model.actionList)
                }
                onRowChanged: Qt.callLater(board.syncPins)
                onKeyChanged: Qt.callLater(board.syncPins)
            }
            onItemAdded: Qt.callLater(board.syncPins)
            onItemRemoved: Qt.callLater(board.syncPins)
        }
    }
    onSavedLayoutChanged: Qt.callLater(syncPins)
    onVisibleChanged: if (!visible) dismiss()

    function syncPins() {
        const map = {}, ids = []
        for (let i=0; i<records.count; ++i) {
            const app = records.itemAt(i)
            if (!app || !app.key) continue
            map[app.key] = app
            ids.push(app.key)
        }
        apps = map
        const layout = Pins.reconcile(savedLayout, ids)
        if (JSON.stringify(layout) !== JSON.stringify(entries)) {
            cancelDrag()
            entries = layout
            if (folderKey && !folder) folderKey = ""
        }
    }
    function edit(key, op, target, value) {
        const next = Pins.change(entries, key, op, target, value)
        if (JSON.stringify(next) === JSON.stringify(entries)) return
        entries = next
        saved(JSON.stringify(next))
    }
    function activateSlot(i) {
        const e = entries[i]
        if (e) activate(e)
    }
    function activate(e) {
        if (e.apps) {
            folderKey = e.key
            editor.text = e.name
            inner.positionViewAtBeginning()
            inner.currentIndex = 0
            inner.forceActiveFocus()
        } else {
            const app = apps[e.key]
            if (app && !app.disabled) {
                sourceModel.trigger(app.row, "", null)
                launched()
            }
        }
    }
    function commitName() {
        if (folder && editor.text.trim() !== folder.name) {
            const name = editor.text.trim() || "文件夹"
            edit(folderKey, "rename", "", name)
            editor.text = name
        }
    }
    function dismiss() {
        const handled = !!moving || !!folderKey
        cancelDrag()
        if (folderKey) {
            commitName()
            folderKey = ""
            if (visible) outer.forceActiveFocus()
        }
        return handled
    }
    function perform(op, key) {
        if (op === "rename") {
            const i = entries.findIndex(e => e.key === key)
            if (i < 0) return
            activateSlot(i)
            editor.forceActiveFocus()
            editor.selectAll()
        } else if (op === "out") {
            const dest = folderKey
            dismiss()
            edit(key, "after", dest)
        } else if (op === "dissolve") {
            dismiss()
            edit(key, op)
        }
    }
    function showMenu(tile, x, y) {
        const e = tile.modelData
        const app = apps[e.key]
        const actions = e.apps ? [
            {text:"重命名", icon:"edit-rename", actionId:"_pinboard_rename"},
            {text:"解散文件夹", icon:"folder-open", actionId:"_pinboard_dissolve"}
        ] : app ? app.actions() : []
        if (tile.inside) actions.unshift({text:"移出文件夹", icon:"go-up", actionId:"_pinboard_out"})
        if (!actions.length) return
        const pos = tile.mapToItem(contextMenu, x, y)
        contextMenu.open(actions, pos.x, pos.y, {pinKey:e.key, model:sourceModel, index:app ? app.row : -1})
    }
    function tryActivate(row) {
        const v = folder ? inner : outer
        if (v.count) {
            v.currentIndex = Math.min(row, v.count-1)
            v.forceActiveFocus()
        }
    }
    function navigateUp() {
        if (folder) inner.moveCurrentIndexUp()
        else if (outer.currentIndex < 6) {
            outer.currentIndex = -1
            keyNavUpFromList()
        } else outer.moveCurrentIndexUp()
    }
    function navigateDown() {
        const v = folder ? inner : outer
        if (v.count && v.currentIndex < 0) v.currentIndex = 0
        else v.moveCurrentIndexDown()
    }
    function activateCurrent() {
        if (folder) {
            if (childrenList[inner.currentIndex]) activate(childrenList[inner.currentIndex])
        } else activateSlot(outer.currentIndex)
    }
    function over(item) {
        const p = item.mapFromItem(board, pointer.x, pointer.y)
        return item.contains(p)
    }
    function updateDrop() {
        drop = null
        if (!moving) return
        if (fromFolder && !over(card)) outside = true
        const inside = fromFolder && !outside
        const v = inside ? inner : outer
        if (!over(v)) return
        const p = v.contentItem.mapFromItem(board, pointer.x, pointer.y)
        let i = v.indexAt(p.x, p.y)
        if (i < 0) i = v.count - 1
        const e = (inside ? childrenList : entries)[i]
        if (!e || e.key === moving.key) return
        const col = inside ? 4 : 6
        const y = p.y/v.cellHeight - Math.floor(i/col)
        const x = p.x/v.cellWidth - i%col
        const merge = !inside && !moving.apps && x > .21 && x < .79 && y > .035 && y < .76
        if (merge && fromFolder && e.key === folderKey) return
        const atCenter = (inside || moving.apps) && x >= .25 && x <= .75 && y < 1
        const after = atCenter ? (inside ? childrenList : entries).findIndex(k => k.key === moving.key) < i
                               : x >= .5 || y >= 1
        drop = {key:e.key, op:inside ? "inside" : merge ? "merge" : after ? "after" : "before", after:after}
    }
    function cancelDrag() {
        moving = null
        drop = null
        fromFolder = false
        outside = false
    }
    function finishDrag() {
        const target = drop, item = moving
        cancelDrag()
        if (!item || !target) return
        if (folder && target.op !== "inside") dismiss()
        edit(item.key, target.op, target.key, target.after)
    }
    Timer {
        running: !!board.moving
        repeat: true
        interval: 180
        onTriggered: {
            const v = board.fromFolder && !board.outside ? inner : outer
            if (!board.over(v)) return
            const y = v.mapFromItem(board, board.pointer.x, board.pointer.y).y
            const step = y < 16 ? -1 : y > v.height-16 ? 1 : 0
            if (!step) return
            v.contentY = v.originY + Math.max(0, Math.min(v.contentHeight-v.height, v.contentY-v.originY+step*v.cellHeight))
            board.updateDrop()
        }
    }
    component Badge: Item {
        id: badge
        required property var entry
        width: K.Units.iconSizes.medium
        height: width
        K.Icon {
            anchors.fill: parent
            visible: !(badge.entry && badge.entry.apps)
            source: (badge.entry && board.apps[badge.entry.key]) ? board.apps[badge.entry.key].icon : ""
        }
        Rectangle {
            anchors.centerIn: parent
            width: parent.width + 6
            height: width
            radius: 9
            visible: !!(badge.entry && badge.entry.apps)
            color: Qt.rgba(board.ink.r, board.ink.g, board.ink.b, .085)
            border.color: Qt.rgba(1,1,1,.42)
            Grid {
                anchors.centerIn: parent
                columns: 2
                spacing: 2
                Repeater {
                    model: badge.entry && badge.entry.apps ? badge.entry.apps.slice(0,4) : []
                    K.Icon {
                        required property string modelData
                        width: Math.floor(badge.width/2)-1
                        height: width
                        source: board.apps[modelData] ? board.apps[modelData].icon : ""
                    }
                }
            }
        }
    }

    component Tile: Item {
        id: tile
        required property int index
        required property var modelData
        property bool inside: false
        readonly property var view: GridView.view
        readonly property var app: board.apps[modelData.key]
        readonly property bool target: !!board.drop && board.drop.key === modelData.key
        readonly property bool merging: target && board.drop.op === "merge"
        readonly property bool selected: view.activeFocus && view.currentIndex === index
        width: view.cellWidth
        height: view.cellHeight
        opacity: board.moving && board.moving.key === modelData.key ? .3 : 1
        Accessible.role: Accessible.Button
        Accessible.name: title.text
        Accessible.onPressAction: board.activate(modelData)
        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            radius: 8
            color: tile.merging ? Qt.rgba(board.accent.r,board.accent.g,board.accent.b,.15)
                 : (hit.containsMouse && !board.moving) || tile.selected ? Qt.rgba(board.ink.r,board.ink.g,board.ink.b,.07) : "transparent"
            border.color: tile.merging || (tile.selected && !board.moving) ? board.accent : "transparent"
            border.width: tile.merging ? 2 : 1
        }
        Rectangle {
            visible: tile.target && !tile.merging
            color: board.accent
            width: 3
            radius: 1.5
            height: parent.height*.72
            anchors.verticalCenter: parent.verticalCenter
            x: tile.target && board.drop.after ? parent.width-width : 0
        }
        Badge {
            id: glyph
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(6, (tile.height-height-2*title.fontMetricsHeight-5)/2)
            entry: tile.modelData
            scale: tile.merging ? .88 : hit.pressed && !board.moving ? .94 : 1
            Behavior on scale { NumberAnimation {duration: 80} }
        }
        PC.Label {
            id: title
            readonly property real fontMetricsHeight: metrics.height
            FontMetrics { id: metrics; font: title.font }
            y: glyph.y+glyph.height+5
            width: parent.width-6
            anchors.horizontalCenter: parent.horizontalCenter
            text: tile.modelData.name || (tile.app ? tile.app.label : "")
            font.pointSize: K.Theme.smallFont.pointSize
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
        }
        MouseArea {
            id: hit
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            property point start
            property bool dragged
            onPressed: mouse => {
                start = mapToItem(board, mouse.x, mouse.y)
                dragged = false
                tile.view.currentIndex = tile.index
                tile.view.forceActiveFocus()
            }
            onPositionChanged: mouse => {
                if (!(pressedButtons & Qt.LeftButton)) return
                const pt = mapToItem(board, mouse.x, mouse.y)
                if (!dragged && Math.hypot(pt.x-start.x, pt.y-start.y) >= Qt.styleHints.startDragDistance) {
                    dragged = true
                    board.fromFolder = tile.inside
                    board.moving = tile.modelData
                }
                if (board.moving) {
                    board.pointer = pt
                    board.updateDrop()
                }
            }
            onReleased: mouse => {
                if (dragged) {
                    board.pointer = mapToItem(board, mouse.x, mouse.y)
                    board.updateDrop()
                    board.finishDrag()
                } else if (contains(Qt.point(mouse.x,mouse.y))) {
                    if (mouse.button === Qt.RightButton) board.showMenu(tile,mouse.x,mouse.y)
                    else board.activate(tile.modelData)
                }
            }
            onCanceled: board.cancelDrag()
        }
    }
    component PinGrid: GridView {
        id: grid
        clip: true
        currentIndex: -1
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: true
        snapMode: GridView.SnapToRow
        highlightMoveDuration: 0
        cacheBuffer: Math.max(500, contentHeight)
        PC.ScrollBar.vertical: PC.ScrollBar { policy: PC.ScrollBar.AsNeeded }
        Keys.onReturnPressed: board.activateCurrent()
        Keys.onEnterPressed: board.activateCurrent()
        Keys.onEscapePressed: event => { event.accepted = board.dismiss() }
    }
    ColumnLayout {
        anchors.fill: parent
        spacing: K.Units.largeSpacing
        RowLayout {
            Layout.fillWidth: true
            PC.Label {
                text: i18n("Pinned")
                font.pointSize: K.Theme.defaultFont.pointSize * .95
                font.weight: Font.DemiBold
            }
            Item { Layout.fillWidth: true }
            AToolButton {
                buttonHeight: 25
                flat: true
                iconName: "go-next"
                text: i18n("All apps")
                Layout.rightMargin: K.Units.mediumSpacing
                onClicked: board.showAllAppsRequested()
            }
        }
        PinGrid {
            id: outer
            Layout.fillWidth: true
            Layout.fillHeight: true
            readonly property int fitRows: Math.max(1, Math.floor(height/(K.Units.gridUnit*4.25)))
            cellHeight: Math.max(1, Math.floor(height/fitRows))
            cellWidth: Math.max(1, Math.floor(width/6))
            model: board.entries
            delegate: Tile {}
            Keys.onUpPressed: board.navigateUp()
        }
    }
    Item {
        anchors.fill: parent
        visible: !!board.folder
        opacity: board.outside ? 0 : 1
        onVisibleChanged: if (visible) pop.restart()
        NumberAnimation { id: pop; target: card; property: "scale"; from: .94; to: 1; duration: 114; easing.type: Easing.OutCubic }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: board.dismiss()
            onWheel: wheel => { wheel.accepted = true }
        }
        Rectangle {
            anchors.fill: parent
            color: "#20000000"
            radius: 12
        }
        Rectangle {
            id: card
            layer.enabled: visible
            anchors.centerIn: parent
            width: Math.min(420, parent.width-24)
            height: Math.min(parent.height-14, 70+Math.max(1,Math.min(3, Math.ceil(inner.count/4)))*94)
            color: K.Theme.backgroundColor
            border.color: Qt.rgba(board.ink.r, board.ink.g, board.ink.b,.18)
            radius: 14
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
            PC.TextField {
                id: editor
                objectName: "folderName"
                anchors.top: parent.top
                anchors.topMargin: 12
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width*.64
                maximumLength: 36
                placeholderText: "文件夹名称"
                horizontalAlignment: TextInput.AlignHCenter
                selectByMouse: true
                onAccepted: { board.commitName(); inner.forceActiveFocus() }
                onEditingFinished: board.commitName()
                Keys.onEscapePressed: {
                    text = board.folder ? board.folder.name : ""
                    inner.forceActiveFocus()
                }
            }
            PC.ToolButton {
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: editor.verticalCenter
                icon.name: "window-close"
                Accessible.name: "关闭文件夹"
                onClicked: board.dismiss()
            }
            PinGrid {
                id: inner
                objectName: "folderGrid"
                anchors { top: editor.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12 }
                cellWidth: Math.max(1, Math.floor(width/4))
                cellHeight: Math.max(1, Math.floor(height/Math.max(1,Math.round(height/94))))
                model: board.childrenList
                delegate: Tile { inside: true }
            }
        }
    }
    Badge {
        visible: !!board.moving
        entry: board.moving
        x: board.pointer.x-width/2
        y: board.pointer.y-height/2
        scale: 1.13
        opacity: .92
    }
}
