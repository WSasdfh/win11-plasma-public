# 来源与许可

安装器与本项目原创代码按 [GPL-3.0](LICENSE) 提供。上游代码和素材各自保留原有声明和许可证。这里列出主要组成和改动。

| 组件 | 来源及修改 |
| --- | --- |
| 桌面主题、Kvantum、Aurorae、开始菜单、任务视图、切换器与部分图标 | [KDE Windows Modern](https://github.com/Jeysef/KDE-Windows-Modern/tree/e211171add1422fee8b7c160a74742cad5197c93)，调整浅色外观、面板、开始菜单文件夹、动画和中文界面。[上游声明](share/plasma/look-and-feel/local.windowsmodern.light/ATTRIBUTION.md)也列有上游完整发行版使用的其他素材。 |
| 网络小组件与桌面文字补丁 | [plasma-nm](https://invent.kde.org/plasma/plasma-nm)、[libplasma](https://invent.kde.org/plasma/libplasma) 与 [plasma-desktop](https://invent.kde.org/plasma/plasma-desktop) 的 Plasma 6.8.4 版本，调整无线信号图形、百分比及桌面阴影。各源文件保留上游 SPDX 声明。 |
| 窗口和弹出动画 | 由 [KWin](https://invent.kde.org/plasma/kwin) 效果改编，授权见各效果目录。 |
| 部分应用与类别图标 | [Microsoft Fluent System Icons](https://github.com/microsoft/fluentui-system-icons) 1.1.348，按用途重命名，[MIT 许可](share/icons/PlasmaFluentLight/Fluent-LICENSE)。 |
| 天气图标 | Percho 的 macos-weather 组件，[MIT 许可](share/plasma/plasmoids/local.win11.weather/contents/icons/LICENSE)。 |

译文源码位于 `po/`，可用 GNU gettext 的 `msgfmt` 生成 `share/locale/zh_CN/LC_MESSAGES/` 中的同名 .mo 文件。GPL 和 LGPL 文本见 [LICENSES](LICENSES/) 及各组件目录。
