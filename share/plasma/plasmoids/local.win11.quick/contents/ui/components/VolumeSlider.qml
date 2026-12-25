import QtQuick
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.private.volume as Vol
import "../lib" as Lib
import "../js/funcs.js" as Funcs

Lib.Slider {
    id: root

    property var sink: Vol.PreferredDevice.sink
    readonly property bool sinkAvailable: sink && !(sink.name === "auto_null")

    iconSource: Funcs.volIconName(sinkAvailable ? sink.volume : 0, sinkAvailable ? sink.muted : true)
    showArrow: true

    readonly property int maxVol: 65536

    visible: sinkAvailable
    from: 0
    to: maxVol
    value: sinkAvailable ? sink.volume : 0
    stepSize: Math.round(maxVol / 100)

    onMoved: function (v) {
        if (!sinkAvailable) return;
        sink.volume = v;
        sink.muted = v === 0;
        if (!pressed && sinkAvailable)
            feedback.play(sink.index);
    }

    onReleased: {
        if (sinkAvailable)
            feedback.play(sink.index);
    }

    Vol.VolumeFeedback {
        id: feedback
    }

    onIconClicked: {
        if (sinkAvailable)
            sink.muted = !sink.muted;
    }

    onRightClicked: volumeMenu.popup()

    onMiddleClicked: {
        if (sinkAvailable)
            sink.muted = !sink.muted;
    }

    PlasmaComponents3.Menu {
        id: volumeMenu

        PlasmaComponents3.MenuItem {
            text: sinkAvailable && sink.muted ? "取消静音" : "静音"
            icon.name: sinkAvailable && sink.muted ? "audio-volume-muted" : "audio-volume-high"
            onClicked: {
                if (sinkAvailable)
                    sink.muted = !sink.muted;
            }
        }
        PlasmaComponents3.MenuItem {
            text: "测试声音"
            icon.name: "audio-volume-high"
            onClicked: feedback.play(sink.index)
        }
        PlasmaComponents3.MenuItem {
            text: "声音设置"
            icon.name: "configure"
            onClicked: Qt.openUrlExternally("systemsettings://kcm_pulseaudio")
        }
    }
}
