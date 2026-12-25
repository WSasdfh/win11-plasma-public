import QtQuick
import QtQuick.Shapes
import org.kde.coreaddons as KCore

Rectangle {
    id: splash
    property int stage: 0
    property bool preview: false
    color: "#284e83"
    readonly property real metric: Math.max(.68,Math.min(1.22,Math.min(height/850,width/1240)))
    KCore.KUser {id:account}

    gradient: Gradient {
        GradientStop { position: 0.0; color: "#72b7f9" }
        GradientStop { position: 0.42; color: "#3879ce" }
        GradientStop { position: 1.0; color: "#132e62" }
    }

    Item {
        id: welcome
        anchors.centerIn:parent
        anchors.verticalCenterOffset: -14*splash.metric
        width: Math.min(700,parent.width)
        height: 348
        scale: splash.metric
        opacity: splash.stage>=1 ? 1 : 0
        Behavior on opacity { NumberAnimation {duration:220;easing.type:Easing.OutCubic} }

        Rectangle {
            id: face
            anchors.horizontalCenter:parent.horizontalCenter
            width:178;height:width;radius:width/2
            color:"#42ffffff"
            Canvas {
                id: circle
                anchors.centerIn:parent
                width:356;height:356;scale:0.5
                property string portrait: splash.preview?"":account.faceIconUrl.toString()
                onPortraitChanged: if(portrait){loadImage(portrait)}else requestPaint()
                Component.onCompleted:if(portrait && !isImageLoaded(portrait))loadImage(portrait)
                onImageLoaded:requestPaint()
                onPaint:{
                    const c=getContext("2d"),r=canvasSize.width/2
                    c.reset()
                    c.save()
                    c.beginPath()
                    c.arc(r,r,r,0,2*Math.PI);c.clip()
                    if(portrait && isImageLoaded(portrait)){
                        c.drawImage(portrait,0,0,2*r,2*r)
                    }else{
                        c.lineWidth=8;c.lineCap="round";c.strokeStyle="#f7faff"
                        c.beginPath();c.arc(r,128,53,0,2*Math.PI);c.stroke()
                        c.beginPath();c.arc(r,298,95,Math.PI+0.10,Math.PI*2-0.10);c.stroke()
                    }
                    c.restore()
                }
            }
        }
        Text {
            anchors.horizontalCenter:parent.horizontalCenter
            y:197
            width:parent.width-18
            horizontalAlignment:Text.AlignHCenter
            elide:Text.ElideRight
            text:splash.preview?"Windows":(account.fullName || account.loginName)
            font.pixelSize:32
            font.weight:Font.Medium
            color:"white"
            renderType:Text.QtRendering
        }
        Item {
            anchors.horizontalCenter:parent.horizontalCenter
            width:32;height:32;y:268
            property real sweep:28
            RotationAnimator on rotation {from:0;to:360;duration:970;loops:Animation.Infinite}
            SequentialAnimation on sweep {
                loops:Animation.Infinite
                NumberAnimation {from:28;to:268;duration:780;easing.type:Easing.InOutSine}
                NumberAnimation {from:268;to:28;duration:780;easing.type:Easing.InOutSine}
            }
            Shape {
                id:ring
                anchors.fill:parent
                preferredRendererType:Shape.CurveRenderer
                ShapePath {
                    strokeColor:"white";strokeWidth:3.2;fillColor:"transparent";capStyle:ShapePath.RoundCap
                    PathAngleArc {centerX:16;centerY:16;radiusX:13;radiusY:13;startAngle: -ring.parent.sweep*0.5;sweepAngle:ring.parent.sweep}
                }
            }
        }
        Text {
            anchors.horizontalCenter:parent.horizontalCenter
            y:313; text:"欢迎"; font.pixelSize:19; color:"white"
        }
    }
}
