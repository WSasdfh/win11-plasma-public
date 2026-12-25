import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as Core
import org.kde.kirigami as K

PlasmoidItem {
    id: root
    preferredRepresentation: compactRepresentation
    Plasmoid.status: Core.Types.ActiveStatus
    Plasmoid.backgroundHints: Core.Types.NoBackground

    readonly property string city: (Plasmoid.configuration.city || "").trim() || ""
    readonly property int refreshMs: 15 * 60 * 1000

    property var loc: null            // { city, stationId, name, admin1, latitude, longitude }
    property var report: null         // normalized forecast (Open-Meteo-like shape)
    property var activeRequest: null
    property var pendingFail: null
    property string problem: ""
    property bool busy: false
    property double cachedAt: 0
    property double lastAttempt: 0

    readonly property var now: report ? report.current : null
    readonly property string locationText: loc ? ((loc.admin1 && loc.admin1 !== loc.name ? loc.admin1 + " · " : "") + loc.name) : city
    readonly property string degrees: now ? Math.round(now.temperature_2m) + "°C" : "天气"
    readonly property string condition: now ? (now.cond_text || describe(now.weather_code)[0]) : (problem ? "未更新" : "更新中")
    readonly property string provider: report && report.provider ? report.provider : "中央气象台"
    readonly property string updateTime: now && now.time ? now.time.slice(5).replace("T", " ") : ""

    readonly property var cmaWmo: ({
        0: 0, 1: 2, 2: 3, 3: 80, 4: 95, 5: 96, 6: 66,
        7: 61, 8: 63, 9: 65, 10: 65, 11: 65, 12: 65,
        13: 85, 14: 71, 15: 73, 16: 75, 17: 75,
        18: 45, 19: 67, 20: 45, 21: 63, 22: 65,
        23: 65, 24: 65, 25: 65, 26: 73, 27: 75,
        28: 75, 29: 45, 30: 45, 31: 45, 53: 45
    })
    readonly property var municipalityCenter: ({
        "ABJ": "54511", "ATJ": "54517_tj", "ASH": "58367", "ACQ": "57516"
    })

    function pad2(n) {
        return (n < 10 ? "0" : "") + n
    }
    function normName(s) {
        return String(s || "").replace(/\s+/g, "").replace(/(特别行政区|自治区|自治州|地区|省|市|县|区)$/g, "")
    }
    function describe(code, day = true) {
        if (code === 0) return ["晴", day ? "clear" : "clear-night"]
        if (code === 1) return ["少云", day ? "few-clouds" : "few-clouds-night"]
        if (code === 2) return ["多云", day ? "clouds" : "clouds-night"]
        if (code === 3) return ["阴", "overcast"]
        if (code === 45 || code === 48) return ["雾", "fog"]
        if (code >= 95) return ["雷雨", "storm"]
        if (code === 56 || code === 57 || code === 66 || code === 67) return ["冻雨", "freezing-rain"]
        if ((code >= 71 && code <= 77) || code === 85 || code === 86) return ["降雪", "snow"]
        if (code >= 80 && code <= 82) return ["阵雨", "showers-scattered"]
        if (code >= 51 && code <= 55) return ["毛毛雨", "showers-scattered"]
        if (code >= 61 && code <= 65) return [code === 61 ? "小雨" : code === 63 ? "中雨" : "大雨", "showers"]
        return ["未知", "none-available"]
    }
    function pic(code, day = true) {
        return Qt.resolvedUrl("../icons/weather-" + describe(code, day)[1] + ".svg")
    }
    readonly property url iconUrl: now ? pic(now.weather_code, now.is_day === 1) : pic(-1)

    function parseRows(blob, sep) {
        var out = []
        if (!blob) return out
        var list = Array.isArray(blob) ? blob : String(blob).split("|")
        for (var i = 0; i < list.length; i++) {
            if (!list[i]) continue
            out.push(String(list[i]).split(sep))
        }
        return out
    }

    function isFiniteNum(v) {
        if (v === null || v === undefined || v === "") return false
        return isFinite(Number(v))
    }

    function restore() {
        try {
            const saved = JSON.parse(Plasmoid.configuration.lastForecast || "{}")
            if (saved.city === city && saved.value && saved.value.current &&
                saved.value.daily && saved.value.daily.time && saved.value.daily.time.length &&
                Date.now() - saved.ts < 86400000) {
                root.loc = saved.loc || null
                root.report = saved.value
                root.cachedAt = saved.ts
                root.problem = "缓存"
            }
        } catch (e) {}
    }

    function accept(res) {
        if (!res || !res.current || !isFiniteNum(res.current.temperature_2m) ||
            !res.current.time || !res.daily || !res.daily.time || !res.daily.time.length) {
            root.fail("未收到天气预报")
            return
        }
        root.report = res
        root.problem = ""
        root.busy = false
        retry.stop()
        root.cachedAt = Date.now()
        root.lastAttempt = root.cachedAt
        Plasmoid.configuration.lastForecast = JSON.stringify({ city: root.city, loc: root.loc, ts: root.cachedAt, value: res })
    }

    function acceptCma(d, stationId) {
        var cur = d.now
        var days = d.daily || []
        if (!cur || !isFiniteNum(cur.temperature) || !days.length)
            throw new Error("bad cma data")

        var locInfo = d.location || {}
        var tz = isFiniteNum(locInfo.timezone) ? Number(locInfo.timezone) : 8
        var stationNow = new Date(Date.now() + tz * 3600000)
        var todayIso = stationNow.getUTCFullYear() + "-" + pad2(stationNow.getUTCMonth() + 1) + "-" + pad2(stationNow.getUTCDate())

        var dates = []
        var codes = []
        var texts = []
        var highs = []
        var lows = []
        for (var i = 0; i < days.length && dates.length < 5; i++) {
            var parts = String(days[i].date || "").split("/")
            if (parts.length !== 3) continue
            var iso = parts[0] + "-" + pad2(Number(parts[1])) + "-" + pad2(Number(parts[2]))
            if (iso < todayIso) continue
            var hi = Number(days[i].high)
            var lo = Number(days[i].low)
            if (!isFinite(hi) || !isFinite(lo)) continue
            dates.push(iso)
            codes.push(days[i].dayCode)
            texts.push(days[i].dayText || "")
            highs.push(hi)
            lows.push(lo)
        }
        if (!dates.length)
            throw new Error("bad cma daily")

        var hour = stationNow.getUTCHours()
        var isDay = hour >= 6 && hour < 18
        var todayCode = isDay ? codes[0] : (days[0].nightCode !== undefined ? days[0].nightCode : codes[0])
        var condText = (isDay ? texts[0] : (days[0].nightText || texts[0])) || describe(convertCmaCode(todayCode))[0]

        var wmoCodes = []
        var dayTexts = []
        for (var j = 0; j < codes.length; j++) {
            wmoCodes.push(convertCmaCode(codes[j]))
            dayTexts.push(texts[j] || describe(convertCmaCode(codes[j]))[0])
        }

        var timeIso = ""
        var m = String(d.lastUpdate || "").match(/(\d{4})\/(\d{1,2})\/(\d{1,2})\s+(\d{1,2}):(\d{2})/)
        if (m) {
            timeIso = m[1] + "-" + pad2(Number(m[2])) + "-" + pad2(Number(m[3])) + "T" + pad2(Number(m[4])) + ":" + m[5]
        } else {
            timeIso = stationNow.getUTCFullYear() + "-" + pad2(stationNow.getUTCMonth() + 1) + "-" + pad2(stationNow.getUTCDate()) +
                "T" + pad2(stationNow.getUTCHours()) + ":" + pad2(stationNow.getUTCMinutes())
        }

        var pathParts = String(locInfo.path || "").split(/[,，]/)
        var admin1 = ""
        for (var p = 0; p < pathParts.length; p++) pathParts[p] = pathParts[p].trim()
        if (pathParts.length >= 3) admin1 = pathParts[pathParts.length - 2]
        var stationName = locInfo.name || (pathParts.length ? pathParts[pathParts.length - 1] : root.city)

        root.loc = {
            city: root.city,
            stationId: String(stationId),
            name: stationName,
            admin1: admin1,
            latitude: Number(locInfo.latitude),
            longitude: Number(locInfo.longitude)
        }

        var windMs = Number(cur.windSpeed)
        root.accept({
            source: "cma",
            provider: "中央气象台",
            current: {
                temperature_2m: Number(cur.temperature),
                weather_code: convertCmaCode(todayCode),
                cond_text: condText,
                time: timeIso,
                is_day: isDay ? 1 : 0,
                apparent_temperature: isFiniteNum(cur.feelst) ? Number(cur.feelst) : Number(cur.temperature),
                relative_humidity_2m: isFiniteNum(cur.humidity) ? Number(cur.humidity) : 0,
                wind_speed_10m: isFinite(windMs) ? Math.round(windMs * 3.6 * 10) / 10 : NaN
            },
            daily: {
                time: dates,
                weather_code: wmoCodes,
                weather_text: dayTexts,
                temperature_2m_max: highs,
                temperature_2m_min: lows
            }
        })
    }

    function convertCmaCode(c) {
        var v = root.cmaWmo[Number(c)]
        return v === undefined ? 3 : v
    }

    function request(url, callback, fallback) {
        var xhr = new XMLHttpRequest()
        activeRequest = xhr
        pendingFail = fallback || null
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE || root.activeRequest !== xhr) return
            root.activeRequest = null
            timeout.stop()
            root.pendingFail = null
            if (xhr.status !== 200) {
                if (fallback) fallback()
                else root.fail("暂时无法连接天气服务")
                return
            }
            var data
            try {
                data = JSON.parse(xhr.responseText)
            } catch (e) {
                if (fallback) fallback()
                else root.fail("天气数据暂不可用")
                return
            }
            if (data && data.code !== undefined && data.code !== 0) {
                if (fallback) fallback()
                else root.fail("天气数据暂不可用")
                return
            }
            try {
                callback(data)
            } catch (e2) {
                console.warn("win11-weather:", e2)
                if (fallback) fallback()
                else root.fail("天气数据暂不可用")
            }
        }
        xhr.open("GET", url)
        timeout.restart()
        xhr.send()
    }

    function lookupProvince(cityName, cb) {
        var wanted = normName(cityName)
        request("https://weather.cma.cn/api/dict/province", function (resp) {
            var provs = parseRows(resp && resp.data, ",")
            var code = ""
            for (var i = 0; i < provs.length; i++) {
                var pn = normName(provs[i][1])
                if (!pn) continue
                if (pn === wanted || (wanted.length > 1 && wanted.indexOf(pn) >= 0)) {
                    code = provs[i][0]
                    break
                }
            }
            if (!code) { cb(null); return }
            request("https://weather.cma.cn/api/dict/province/" + code, function (cresp) {
                var stations = parseRows(cresp && cresp.data, ",")
                for (var j = 0; j < stations.length; j++) {
                    if (normName(stations[j][1]) === wanted) {
                        cb(stations[j][0])
                        return
                    }
                }
                var center = root.municipalityCenter[code]
                if (center) {
                    cb(center)
                    return
                }
                cb(stations.length ? stations[0][0] : null)
            }, function () { cb(null) })
        }, function () { cb(null) })
    }

    function resolveStation(cb) {
        var raw = root.city
        if (/^\d{5,6}$/.test(raw) || /^[Kk]\d{4}$/.test(raw)) {
            cb(raw)
            return
        }
        if (root.loc && root.loc.stationId && root.loc.city === raw) {
            cb(root.loc.stationId)
            return
        }
        var wanted = normName(raw)
        var wantedAscii = raw.toLowerCase().replace(/[^a-z]/g, "")
        request("https://weather.cma.cn/api/autocomplete?q=" + encodeURIComponent(raw), function (resp) {
            var hits = parseRows(resp && resp.data, "|")
            var exact = ""
            var pinyin = ""
            var firstChina = ""
            for (var i = 0; i < hits.length; i++) {
                var rid = hits[i][0]
                var nm = hits[i][1] || ""
                var py = String(hits[i][2] || "").toLowerCase().replace(/[^a-z]/g, "")
                var country = String(hits[i][3] || "")
                if (country && country.indexOf("中国") < 0) continue
                if (!firstChina) firstChina = rid
                if (normName(nm) === wanted) { exact = rid; break }
                if (!pinyin && wantedAscii.length >= 3 && py === wantedAscii) pinyin = rid
            }
            if (exact || pinyin) {
                cb(exact || pinyin)
                return
            }
            lookupProvince(raw, function (id) {
                if (id) { cb(id); return }
                cb(firstChina || null)
            })
        }, function () {
            lookupProvince(raw, function (id) { cb(id) })
        })
    }

    function fetchCma(stationId) {
        request("https://weather.cma.cn/api/weather/view?stationid=" + encodeURIComponent(stationId), function (resp) {
            if (!resp || !resp.data || !resp.data.now || !resp.data.daily || !resp.data.daily.length) {
                root.fallbackOpenMeteo()
                return
            }
            root.acceptCma(resp.data, stationId)
        }, function () {
            root.fallbackOpenMeteo()
        })
    }

    function fallbackOpenMeteo() {
        function callForecast() {
            var url = "https://api.open-meteo.com/v1/forecast?latitude=" + loc.latitude +
                "&longitude=" + loc.longitude +
                "&current=temperature_2m,weather_code,is_day,wind_speed_10m,apparent_temperature,relative_humidity_2m" +
                "&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=5"
            request(url, function (res) {
                if (res && res.current) {
                    res.source = "open-meteo"
                    res.provider = "Open-Meteo"
                }
                root.accept(res)
            }, function () {
                root.fail("暂时无法连接天气服务")
            })
        }
        if (root.loc && isFiniteNum(root.loc.latitude) && isFiniteNum(root.loc.longitude)) {
            root.loc.latitude = Number(root.loc.latitude)
            root.loc.longitude = Number(root.loc.longitude)
            callForecast()
            return
        }
        request("https://geocoding-api.open-meteo.com/v1/search?name=" + encodeURIComponent(root.city) + "&count=5&language=zh", function (res) {
            if (!res.results || !res.results.length) {
                root.fail("请检查城市名")
                return
            }
            var r = res.results[0]
            root.loc = { city: root.city, name: r.name, admin1: r.admin1, latitude: r.latitude, longitude: r.longitude }
            callForecast()
        }, function () {
            root.fail("暂时无法连接天气服务")
        })
    }

    function fail(msg) {
        timeout.stop()
        root.pendingFail = null
        root.busy = false
        root.problem = msg || "暂时无法更新"
        if (root.cachedAt && Date.now() - root.cachedAt >= 86400000)
            root.report = null
        retry.restart()
    }

    function refresh() {
        if (!city) { problem = "请设置城市"; return }
        if (busy) return
        root.busy = true
        root.lastAttempt = Date.now()
        resolveStation(function (id) {
            if (id) {
                root.fetchCma(id)
            } else {
                root.fallbackOpenMeteo()
            }
        })
    }

    Timer {
        id: timeout
        interval: 11000
        onTriggered: {
            var req = root.activeRequest
            root.activeRequest = null
            if (req) req.abort()
            var f = root.pendingFail
            root.pendingFail = null
            if (f) f()
            else root.fail("天气更新超时")
        }
    }
    Timer { id: retry; interval: 120000; onTriggered: root.refresh() }
    Timer {
        id: watchdog
        interval: 60000
        repeat: true
        running: true
        onTriggered: {
            if (root.busy) return
            if (!root.lastAttempt || Date.now() - root.lastAttempt >= root.refreshMs)
                root.refresh()
        }
    }

    Component.onCompleted: {
        root.restore()
        Qt.callLater(root.refresh)
    }

    Connections {
        target: Plasmoid.configuration
        function onCityChanged() {
            let req = root.activeRequest
            root.activeRequest = null
            root.pendingFail = null
            if (req) req.abort()
            timeout.stop()
            retry.stop()
            root.busy = false
            root.report = null
            root.loc = null
            root.problem = ""
            root.cachedAt = 0
            root.lastAttempt = 0
            Qt.callLater(root.refresh)
        }
        function onPreviewChanged() {
            if (Plasmoid.configuration.preview > 0) {
                root.expanded = true
                dismiss.restart()
            }
        }
    }
    Timer {
        id: dismiss
        interval: 3200
        onTriggered: {
            root.expanded = false
            Plasmoid.configuration.preview = 0
        }
    }

    toolTipMainText: locationText + "  " + degrees + "  " + condition
    toolTipSubText: problem && now
        ? "上次更新 " + updateTime + " · " + problem
        : problem || (now
            ? "体感 " + Math.round(now.apparent_temperature) + "°C · 湿度 " + now.relative_humidity_2m + "% · " + provider
            : "正在获取天气")

    compactRepresentation: Item {
        Layout.preferredWidth: 105
        Layout.maximumWidth: Layout.preferredWidth
        Layout.minimumWidth: Layout.preferredWidth
        Accessible.role: Accessible.Button
        Accessible.name: root.toolTipMainText
        Accessible.onPressAction: root.expanded = !root.expanded
        Rectangle {
            anchors.fill: parent
            anchors.margins: 3
            radius: 5
            color: root.expanded || mouse.containsMouse ? "#90ffffff" : "transparent"
            Behavior on color { ColorAnimation { duration: 100 } }
        }
        Image {
            x: 13
            anchors.verticalCenter: parent.verticalCenter
            width: 33
            height: 33
            source: root.iconUrl
            sourceSize: Qt.size(76, 76)
        }
        Column {
            x: 52
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0
            Text {
                text: root.degrees
                font.pixelSize: 13
                font.weight: Font.Medium
                color: "#15191f"
                height: 17
                verticalAlignment: Text.AlignVCenter
            }
            Text {
                text: root.problem && root.now ? "缓存" : root.condition
                font.pixelSize: 12
                color: "#27313c"
                height: 16
                verticalAlignment: Text.AlignVCenter
            }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.expanded = !root.expanded
        }
    }

    fullRepresentation: Item {
        Layout.preferredWidth: 340
        Layout.minimumWidth: 340
        Layout.maximumWidth: 340
        Layout.preferredHeight: 364
        Layout.minimumHeight: 364
        Layout.maximumHeight: 364
        Keys.onEscapePressed: root.expanded = false

        Rectangle {
            x: 8
            y: 8
            width: 324
            height: 145
            radius: 10
            gradient: Gradient {
                GradientStop { position: 0; color: "#d5e9fc" }
                GradientStop { position: 1; color: "#edf5fe" }
            }
            Text {
                x: 16
                y: 12
                text: root.locationText
                color: "#17304a"
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }
            Rectangle {
                x: 280
                y: 6
                width: 34
                height: 32
                radius: 6
                color: rr.containsMouse ? "#90ffffff" : "transparent"
                K.Icon {
                    anchors.centerIn: parent
                    width: 17
                    height: 17
                    source: "view-refresh"
                    isMask: true
                    color: "#164971"
                }
                MouseArea {
                    id: rr
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.refresh()
                }
                Accessible.name: "更新天气"
                Accessible.role: Accessible.Button
                Accessible.onPressAction: root.refresh()
            }
            Image {
                x: 10
                y: 39
                width: 69
                height: 69
                source: root.iconUrl
                sourceSize: Qt.size(152, 152)
            }
            Text {
                x: 88
                y: 45
                text: root.degrees
                font.pixelSize: 36
                color: "#12283d"
                font.weight: Font.Medium
            }
            Text {
                x: 212
                y: 59
                text: root.condition
                color: "#173554"
                font.pixelSize: 17
            }
            Text {
                x: 16
                y: 112
                text: root.now
                    ? "体感 " + Math.round(root.now.apparent_temperature) + "°C     湿度 " + root.now.relative_humidity_2m +
                      "%     风速 " + Math.round(root.now.wind_speed_10m) + " km/h"
                    : root.problem || "正在获取天气"
                color: "#334f6b"
                font.pixelSize: 13
            }
        }
        Column {
            x: 14
            y: 162
            Repeater {
                model: root.report && root.report.daily && root.report.daily.time ? Math.min(5, root.report.daily.time.length) : 0
                delegate: Item {
                    required property int index
                    readonly property var d: root.report.daily
                    width: 310
                    height: 33
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 10
                        text: index === 0 ? "今天" : index === 1 ? "明天" : ["周日", "周一", "周二", "周三", "周四", "周五", "周六"][new Date(d.time[index] + "T12:00:00").getDay()]
                        font.pixelSize: 13
                        color: "#252b32"
                    }
                    Image {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 90
                        width: 27
                        height: 27
                        source: root.pic(d.weather_code[index])
                        sourceSize: Qt.size(60, 60)
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 125
                        text: d.weather_text && d.weather_text[index] ? d.weather_text[index] : root.describe(d.weather_code[index])[0]
                        font.pixelSize: 13
                        color: "#354253"
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 200
                        width: 44
                        horizontalAlignment: Text.AlignRight
                        text: Math.round(d.temperature_2m_min[index]) + "°"
                        color: "#56687a"
                        font.pixelSize: 13
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 250
                        width: 45
                        horizontalAlignment: Text.AlignRight
                        text: Math.round(d.temperature_2m_max[index]) + "°"
                        color: "#172432"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                }
            }
        }
        Text {
            x: 19
            y: 335
            width: 220
            elide: Text.ElideRight
            color: "#56677f"
            text: root.busy
                ? "更新中…"
                : root.now
                    ? root.updateTime + (root.problem ? " · " + root.problem : " 更新")
                    : (root.problem || "正在获取天气")
            font.pixelSize: 11
        }
        Text {
            x: 245
            y: 335
            text: root.provider
            color: "#1564a0"
            font.pixelSize: 11
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: Qt.openUrlExternally(root.report && root.report.source === "open-meteo"
                    ? "https://open-meteo.com/"
                    : "https://weather.cma.cn/")
            }
        }
    }
}
