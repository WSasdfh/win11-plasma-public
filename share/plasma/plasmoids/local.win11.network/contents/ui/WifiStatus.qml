import QtQuick
import org.kde.plasma.networkmanagement as NM

// Observe NetworkManager role changes. Only the open network page requests scans.
Instantiator {
    id: watcher
    property int strength: -1
    function refresh() {
        let best = -1
        for (let i=0; i<count; ++i) {
            const ap=objectAt(i)
            if (ap && ap.connected && ap.quality >= 0) best=Math.max(best,Math.min(100,ap.quality))
        }
        strength=best
    }
    onObjectAdded: Qt.callLater(refresh)
    onObjectRemoved: Qt.callLater(refresh)
    delegate: QtObject {
        readonly property bool connected: model.Type === NM.Enums.Wireless && model.ConnectionState === NM.Enums.Activated
        readonly property int quality: connected && typeof model.Signal === "number" ? model.Signal : -1
        onQualityChanged: Qt.callLater(watcher.refresh)
        onConnectedChanged: Qt.callLater(watcher.refresh)
    }
}
