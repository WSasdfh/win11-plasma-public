import QtQuick

// Dot plus three arcs. Disabled arcs stay visible even on the blue quick tile.
Item {
    id: icon
    property int strength: -1
    property color ink: "#202020"
    property bool secured: false
    readonly property int level: strength < 0 ? 0 : strength < 30 ? 1 : strength < 55 ? 2 : strength < 78 ? 3 : 4
    implicitWidth: 20
    implicitHeight: 20
    Accessible.role: Accessible.Indicator
    Accessible.name: strength >= 0 ? "Wi-Fi 信号 " + strength + "%" : "未连接 Wi-Fi"
    Canvas {
        id: arcs
        anchors.fill: parent
        anchors.rightMargin: icon.secured ? 5 : 0
        onPaint: {
            const c = getContext("2d")
            c.reset()
            c.clearRect(0,0,width,height)
            c.save()
            const s = Math.min(width,height)/20
            c.translate(width/2,height/2 + 6.1*s)
            c.scale(s,s)
            c.strokeStyle=icon.ink
            c.fillStyle=icon.ink
            c.lineCap="round"
            c.lineWidth=1.75
            for(let i=1; i<=3; ++i) {
                c.globalAlpha = icon.level > i ? 1 : .27
                c.beginPath()
                c.arc(0,0,1.3 + i*3.72,-Math.PI*.744,-Math.PI*.256)
                c.stroke()
            }
            c.globalAlpha=icon.level > 0 ? 1 : .35
            c.beginPath()
            c.arc(0,0,1.6,0,Math.PI*2)
            c.fill()
            c.restore()
        }
    }
    onLevelChanged: arcs.requestPaint()
    onInkChanged: arcs.requestPaint()
    Item {
        visible: icon.secured
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 7; height: 9
        Rectangle { x:1; y:0; width:5; height:7; radius:2.5; border.color: icon.ink; color:"transparent" }
        Rectangle { x:0; y:4; width:7; height:5; radius:1; color:icon.ink }
    }
}
