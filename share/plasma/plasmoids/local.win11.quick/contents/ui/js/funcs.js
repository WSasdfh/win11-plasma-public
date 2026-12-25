.pragma library

function btStatus(btManager) {
    var connectedDevices = [];
    for (var i = 0; i < btManager.devices.length; ++i) {
        var device = btManager.devices[i];
        if (device.connected) {
            connectedDevices.push(device);
        }
    }

    if (btManager.bluetoothBlocked) {
        return { active: false, message: QT_TR_NOOP("Disabled"), icon: "network-bluetooth-inactive-symbolic" };
    } else if (!btManager.bluetoothOperational) {
        if (!btManager.adapters.length) {
            return { active: false, message: QT_TR_NOOP("Unavailable"), icon: "network-bluetooth-inactive-symbolic" };
        }
        return { active: false, message: QT_TR_NOOP("Offline"), icon: "network-bluetooth-inactive-symbolic" };
    } else if (connectedDevices.length >= 1) {
        return { active: true, message: connectedDevices[0].name, icon: "network-bluetooth-activated-symbolic" };
    }
    return { active: true, message: QT_TR_NOOP("Not Connected"), icon: "network-bluetooth-symbolic" };
}

function toggleBluetooth(btManager) {
    var enable = !btManager.bluetoothOperational;
    btManager.bluetoothBlocked = !enable;
    for (var i = 0; i < btManager.adapters.length; ++i) {
        btManager.adapters[i].powered = enable;
    }
}

function volIconName(volume, muted) {
    var percent = volume / 65536;
    if (percent <= 0.0 || muted) {
        return "audio-volume-muted-symbolic";
    } else if (percent <= 0.25) {
        return "audio-volume-low-symbolic";
    } else if (percent <= 0.75) {
        return "audio-volume-medium-symbolic";
    }
    return "audio-volume-high-symbolic";
}

