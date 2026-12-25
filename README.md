# Windows 11 风格桌面 · KDE Plasma 6

这套浅色桌面主题把开始菜单和任务图标放在底栏中央。左侧显示天气、CPU、内存与实时网速，右侧提供 Wi-Fi 信号、快捷设置和通知中心。适合希望保留 KDE 工作方式，同时使用 Windows 11 风格布局的用户。

**参考环境为 CachyOS、Plasma 6.8.4、Qt 6.12.1 和 Wayland。** 安装器会替换主屏底部的面板，合并当前用户的外观配置，并自动备份受影响的文件。保留原壁纸、系统声音、光标、Dolphin 和系统设置。其他 Plasma 版本的托盘和私有 QML 接口可能不同，建议先演练。

## 安装

在完整的 KDE Plasma 6 桌面中登录一次，主屏采用文件夹视图。使用默认 XDG 路径、Python 3.10 以上版本和 systemd 用户会话。在已安装 Plasma 的 Arch 系发行版上可按需补齐依赖。

```bash
sudo pacman -S --needed git python patch xdg-user-dirs procps-ng kvantum aurorae plasma-nm plasma-pa ksystemstats kscreen milou bluez-qt qt6-5compat dolphin konsole plasma-systemmonitor
```

其他发行版请按本机软件包名称安装同类组件。用普通用户克隆并检查环境。

```bash
git clone https://github.com/WSasdfh/win11-plasma-public.git
cd win11-plasma-public
python3 install.py
python3 install.py --test
```

仅运行上面两条 Python 命令不会修改桌面。演练会在临时目录中连续安装和还原两次，检查面板、快捷方式和配置文件。确认环境合适后，运行以下命令。**请勿用 sudo 运行安装器。**

```bash
python3 install.py --apply
```

按提示填写天气城市，也可留空。安装时任务栏会短暂消失，完成后请注销并重新登录。

| 常用操作 | 命令 |
| --- | --- |
| 指定天气城市 | `python3 install.py --apply --city 上海` |
| 保留原桌面文字效果，不添加快捷方式 | `python3 install.py --apply --stock-desktop --no-shortcuts` |
| 恢复最近一次安装前的状态 | `python3 install.py --restore` |

## 还原与注意事项

- 备份保存在 `~/.local/state/win11-plasma-public/时间戳/`。还原会整份恢复受影响的配置文件。安装后新改动的版本会转存至该目录的 `after/`。确认桌面稳定前请保留备份。
- 如果图形桌面无法正常启动，注销后切换至 TTY，使用同一用户进入项目目录并运行还原命令。非 systemd 管理的 Plasma Shell 也请在注销后操作。
- 默认添加中文“此电脑”和“回收站”入口，保留已有同名文件。补丁会在用户目录中应用于本机桌面组件，版本不匹配时自动跳过。升级 Plasma 后如遇兼容问题，可先还原并加上 `--stock-desktop` 重新安装。
- 开始菜单支持将图标拖到一起组成文件夹、重命名及重新排序。默认的“工具”分组依赖已安装的应用，固定项示例见 [pins.json](pins.json)。
- Wi-Fi 使用 NetworkManager 和 plasma-nm 数据。亮度、音量、蓝牙和传感器依赖相应硬件和服务。天气组件会将填写的城市或站号发给中央气象台，查询失败时使用 Open-Meteo。留空不发起查询。

## 主题与代码来源

桌面采用 Kvantum、Aurorae、窗口与菜单动画、Alt+Tab 切换器和蓝色渐变欢迎屏幕。Fluent 浅色图标集缺少的图标由 Breeze 提供。欢迎屏幕在登录时读取本机账户头像。仓库不含个人资料、音频、第三方壁纸或字体。

主题基于 [KDE Windows Modern](https://github.com/Jeysef/KDE-Windows-Modern)，网络组件和桌面补丁基于 KDE Plasma。详见 [来源与许可](NOTICE.md)。本项目为社区定制，与微软及 KDE 官方无隶属关系。
