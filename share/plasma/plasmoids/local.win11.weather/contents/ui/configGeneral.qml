import QtQuick
import QtQuick.Controls as QQ
import org.kde.kirigami as K
K.FormLayout {
    property alias cfg_city: field.text
    QQ.TextField { id: field; K.FormData.label: "城市"; placeholderText: "城市名" }
    QQ.Label { text: "输入城市名，例如北京、上海，也可以直接填气象站号（如 54511）。\n天气数据优先来自中央气象台（国内直连，无需代理），失败时回退 Open-Meteo，每 15 分钟自动更新一次。"; opacity:0.8 }
}
