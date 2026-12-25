import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as Core
import org.kde.ksysguard.sensors as Sensors

PlasmoidItem {
    id: root
    preferredRepresentation: compactRepresentation
    Plasmoid.status: Core.Types.ActiveStatus
    Plasmoid.backgroundHints: Core.Types.NoBackground
    Sensors.Sensor { id:cpu; sensorId:"cpu/all/usage"; updateRateLimit:1000 }
    Sensors.Sensor { id:mem; sensorId:"memory/physical/usedPercent"; updateRateLimit:1000 }
    Sensors.Sensor { id:down; sensorId:"network/all/download"; updateRateLimit:1000 }
    Sensors.Sensor { id:up; sensorId:"network/all/upload"; updateRateLimit:1000 }
    function valid(n){return n!==null && n!==undefined && isFinite(n)}
    function pct(n){return valid(n)?Math.round(n)+"%":"—"}
    function rate(v){
        if(!valid(v))return "—"
        let n=v,units=["B/s","KB/s","MB/s","GB/s"],i=0
        while(n>=999.5 && i<3){n/=1000;i++}
        return n.toFixed(i && n<9.95 ? 1:0)+" "+units[i]
    }
    property var hist:[]
    Timer {
        running:true;repeat:true;interval:1000
        onTriggered: {
            if(root.valid(cpu.value)&&root.valid(mem.value))root.hist=root.hist.slice(-59).concat([[Number(cpu.value),Number(mem.value)]])
        }
    }
    Connections { target:Plasmoid.configuration;function onPreviewChanged(){if(Plasmoid.configuration.preview>0){root.expanded=true;dismiss.restart()}} }
    Timer {id:dismiss;interval:3200;onTriggered:{root.expanded=false;Plasmoid.configuration.preview=0}}
    toolTipMainText:"系统监测"
    toolTipSubText:"CPU  "+pct(cpu.value)+"      内存  "+pct(mem.value)+"\n下载  "+rate(down.value)+"      上传  "+rate(up.value)
    component Label: Text {
        color:"#1d2833";font.pixelSize:12;verticalAlignment:Text.AlignVCenter;height:18
    }
    component Meter: Item {
        required property string title
        required property var reading
        required property string tint
        width:74;height:15
        Label { text:title; height:15; font.pixelSize:11; color:"#374555" }
        Rectangle {
            x:25;anchors.verticalCenter:parent.verticalCenter;width:17;height:3;radius:1.5;color:"#26003968"
            Rectangle {width:root.valid(reading)?Math.max(1,Math.min(1,reading/100)*parent.width):0;height:3;radius:1.5;color:tint
                Behavior on width {NumberAnimation{duration:240;easing.type:Easing.OutCubic}}
            }
        }
        Label { x:43;width:31;height:15;text:root.pct(reading);horizontalAlignment:Text.AlignRight;font.pixelSize:11;color:"#243342" }
    }
    component SpeedLine: Item {
        required property var speed
        required property bool download
        property var parts:root.rate(speed).split(" ")
        width:58;height:15
        Label { text:download?"↓":"↑";height:15; font.pixelSize:12;color:download?"#1067a7":"#16806a" }
        Label { x:9;width:20;height:15;horizontalAlignment:Text.AlignRight;text:parts[0];font.pixelSize:10;color:"#283847" }
        Label { x:32;height:15;text:parts[1] || "";font.pixelSize:10;color:"#455665" }
    }
    compactRepresentation: Item {
        Layout.minimumWidth:157
        Layout.preferredWidth:157
        Layout.maximumWidth:157
        Accessible.role:Accessible.Button
        Accessible.name:root.toolTipMainText+" "+root.toolTipSubText
        Accessible.onPressAction:root.expanded=!root.expanded
        Rectangle { x:0;anchors.verticalCenter:parent.verticalCenter; height:24;width:1;color:"#28708294" }
        Rectangle {anchors.fill:parent;anchors.margins:3;radius:5;color:root.expanded||mouse.containsMouse?"#96ffffff":"transparent";Behavior on color{ColorAnimation{duration:100}}}
        Item {
            x:10;anchors.verticalCenter:parent.verticalCenter;height:30;width:140
            Meter { title:"CPU";tint:"#2079c2";reading:cpu.value }
            Meter { y:15;title:"内存";tint:"#8366bb";reading:mem.value }
            SpeedLine {x:83;speed:down.value;download:true}
            SpeedLine {x:83;y:15;speed:up.value;download:false}
        }
        MouseArea {id:mouse;anchors.fill:parent;hoverEnabled:true;onClicked:root.expanded=!root.expanded}
    }
    fullRepresentation: Item {
        id:popup
        Layout.minimumWidth:342
        Layout.maximumWidth:342
        Layout.preferredWidth:342
        Layout.minimumHeight:340
        Layout.maximumHeight:340
        Layout.preferredHeight:340
        Keys.onEscapePressed:root.expanded=false
        Sensors.Sensor {id:temp;enabled:root.expanded;sensorId:"cpu/all/averageTemperature";updateRateLimit:1500}
        Sensors.Sensor {id:gpu;enabled:root.expanded;sensorId:"gpu/gpu0/usage";updateRateLimit:1000}
        Sensors.Sensor {id:disk;enabled:root.expanded;sensorId:"disk/all/usedPercent";updateRateLimit:3000}
        Sensors.Sensor {id:memused;enabled:root.expanded;sensorId:"memory/physical/used";updateRateLimit:1500}
        Sensors.Sensor {id:total;enabled:root.expanded;sensorId:"memory/physical/total";updateRateLimit:5000}
        Label {x:16;y:14;text:"系统监测";font.pixelSize:17;height:24;font.weight:Font.DemiBold}
        Label {x:180;y:18; width:145;horizontalAlignment:Text.AlignRight; text:"最近 60 秒";color:"#536170"}
        Rectangle {
            x:15;y:50;width:312;height:96;radius:7;color:"#9cffffff";border.color:"#1b47658a";clip:true
            Canvas {
                id:graph
                anchors.fill:parent;anchors.margins:6
                property var values:root.hist
                onValuesChanged:if(visible && root.expanded)requestPaint()
                onVisibleChanged:if(visible)requestPaint()
                onPaint: {
                    let ctx=getContext("2d")
                    ctx.clearRect(0,0,width,height)
                    ctx.strokeStyle="#dfeaf3";ctx.lineWidth=1
                    for(let j=1;j<4;j++){ctx.beginPath();ctx.moveTo(0,height*j/4);ctx.lineTo(width,height*j/4);ctx.stroke()}
                    for(let k=0;k<2;k++){
                        ctx.beginPath()
                        for(let i=0;i<values.length;i++){
                            let x=width*(60-values.length+i)/59,y=height-2-(height-4)*values[i][k]/100
                            if(i===0)ctx.moveTo(x,y);else ctx.lineTo(x,y)
                        }
                        ctx.lineWidth=2;ctx.strokeStyle=k===0?"#006fc9":"#7854be";ctx.stroke()
                    }
                }
            }
        }
        Label {x:20;y:157;color:"#006fc9";text:"●  CPU   "+root.pct(cpu.value);font.pixelSize:13;font.weight:Font.Medium}
        Label {x:174;y:157;color:"#7452b6";text:"●  内存   "+root.pct(mem.value);font.pixelSize:13;font.weight:Font.Medium}
        component Info: Item {
            required property string title
            required property string content
            width:151;height:43
            Label {text:title;color:"#546477"}
            Label {y:19;text:content;font.pixelSize:14;font.weight:Font.Medium}
        }
        Grid {
            x:20;y:187;columns:2;columnSpacing:4;rowSpacing:7
            Info {title:"处理器温度";content:temp.formattedValue || "—"}
            Info {title:"已用 / 总内存";content:memused.formattedValue && total.formattedValue ? memused.formattedValue+" / "+total.formattedValue:"—"}
            Info {title:"GPU 占用";content:root.pct(gpu.value)}
            Info {title:"磁盘占用";content:root.pct(disk.value)}
            Info {title:"下载速度";content:root.rate(down.value)}
            Info {title:"上传速度";content:root.rate(up.value)}
        }
    }
}
