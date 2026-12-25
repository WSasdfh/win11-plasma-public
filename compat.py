# SPDX-License-Identifier: GPL-3.0-only
"""Read-only Plasma and Qt probes. A version number never authorizes a panel on its own."""
from dataclasses import dataclass
import json
import os
from pathlib import Path
import re
import shutil
import subprocess as sp

BASE = Path(__file__).resolve().parent


def query(*args):
    try:
        result = sp.run(args, text=True, errors='replace', stdout=sp.PIPE, stderr=sp.DEVNULL,
                        stdin=sp.DEVNULL, timeout=4, env={**os.environ, 'LC_ALL':'C'})
        return result.stdout.strip() if result.returncode == 0 else ''
    except (OSError, sp.TimeoutExpired):
        return ''


def version(text):
    match = re.search(r'(?<![\d.])(\d+)\.(\d+)(?:\.(\d+))?', text)
    return tuple(int(n or 0) for n in match.groups()) if match else ()


def pretty(numbers):
    return '.'.join(map(str, numbers)) if numbers else '未知'


def plasma_version(shell):
    if not shell:
        return ()
    # Query the installed workspace without starting a second graphical shell.
    for args in [('pacman','-Q','plasma-workspace'),
                 ('dpkg-query','-W','-f=${Version}','plasma-workspace'),
                 ('rpm','-q','--qf','%{VERSION}','plasma-workspace'),
                 ('apk','info','-v','plasma-workspace')]:
        if shutil.which(args[0]):
            numbers = version(query(*args))
            if numbers:
                return numbers
    if 'DISPLAY' in os.environ or 'WAYLAND_DISPLAY' in os.environ:
        return version(query(shell, '--version'))
    return ()


def qt_info(shell, plasma):
    # Prefer the Qt major linked to plasmashell on machines with multiple SDKs.
    linked = query('readelf','-d',shell) if shell and shutil.which('readelf') else ''
    match = re.search(r'libQt(\d+)Core\.so', linked)
    major = match[1] if match else str(plasma[0]) if plasma else ''
    names = [f'qtpaths{major}', f'qtpaths-qt{major}', f'qmake{major}', f'qmake-qt{major}',
             f'/usr/lib/qt{major}/bin/qtpaths', f'/usr/lib64/qt{major}/bin/qtpaths',
             'qtpaths','qmake']
    for name in dict.fromkeys(names):
        tool = shutil.which(name)
        if not tool:
            continue
        flag = '-query' if 'qmake' in name else '--query'
        qt = version(query(tool,flag,'QT_VERSION'))
        if qt and (not major or str(qt[0]) == major):
            return qt, query(tool,flag,'QT_INSTALL_QML'), query(tool,flag,'QT_INSTALL_PLUGINS')
    # Runtime-only systems need not have qmake or qtpaths installed.
    if match and shutil.which('ldconfig'):
        for line in query('ldconfig','-p').splitlines():
            if line.strip().startswith(f'libQt{major}Core.so.{major} '):
                lib = Path(line.split(' => ')[-1]).resolve()
                qt = version(lib.name.partition('.so.')[2])
                if qt:
                    return qt, '', ''
    return (), '', ''


@dataclass(frozen=True)
class Plan:
    mode: str
    plasma: tuple
    qt: tuple
    reasons: tuple = ()
    adapter: str = ''

    @property
    def full(self):
        return self.mode == 'full'

    @property
    def portable(self):
        return self.mode == 'portable'

    @property
    def assets(self):
        return self.mode == 'assets'

    def describe(self):
        print(f'Plasma {pretty(self.plasma)} / Qt {pretty(self.qt)}')
        if self.full:
            print(f'完整模式（{self.adapter}）。替换主屏底部面板，应用主题、小组件和动效。')
        elif self.portable:
            print('通用模式。只更新现有图标与配色键，保留面板、窗口管理器和所有桌面插件。')
        elif self.assets:
            print('资源模式。只复制通用资源，不改配置、不重启桌面。请在系统设置中选择已安装的图标和配色。')
        else:
            print('主题模式。应用图标、配色与浅色桌面主题，保留面板、窗口效果和桌面组件。')
        for reason in self.reasons:
            print('  •', reason)


def select(plasma, qt, problems=(), assets_only=False, globals_text=""):
    profiles = json.loads((BASE/'profiles.json').read_text())
    if assets_only:
        return Plan('assets',plasma,qt,('指定仅安装资源。',))
    for profile in profiles['full']:
        if (plasma[:2] == tuple(profile['plasma']) and qt[:1] == (profile['qt_major'],)
                and qt >= tuple(profile['qt_min'])):
            if not problems:
                return Plan('full',plasma,qt,adapter=profile['id'])
            return Plan('theme',plasma,qt,tuple(problems))
    pair = [plasma[0] if plasma else None, qt[0] if qt else None]
    if pair in profiles['theme']:
        return Plan('theme',plasma,qt,('该版本组合尚无完整面板适配。',))
    if (plasma and plasma[0] >= profiles['portable_from'] and qt
            and supports_palette(globals_text)):
        return Plan('portable',plasma,qt,('检测到现有 KDE 图标和配色设置。',))
    return Plan('assets',plasma,qt,('未找到匹配的桌面适配方案，跳过版本相关组件。',))


def supports_palette(text):
    # Do not guess the schema of an unknown shell or write to locked KConfig entries.
    if '[$' in text:
        return False
    blocks = re.split(r'(?m)^\[([^\n]+)\]$', text)
    names = blocks[1::2]
    if len(set(names)) != len(names):
        return False
    groups = dict(zip(names,blocks[2::2]))
    return all(len(re.findall(r'(?m)^'+key+r'=[^\r\n]+$', groups.get(group,''))) == 1
               for group,key in [('General','ColorScheme'),('Icons','Theme')])


def full_problems(qml, plugins, layout):
    problems = []
    tools = [name for name in ('systemctl','pgrep','xdg-user-dir') if not shutil.which(name)]
    if tools:
        problems.append('缺少命令 ' + ', '.join(tools))
    if not Path('/usr/share/plasma/plasmoids/org.kde.desktopcontainment/metadata.json').is_file():
        problems.append('未发现桌面组件元数据。')
    sections = re.split(r'(?m)^\[([^\n]+)\]$',layout)
    primary = any(re.fullmatch(r'Containments\]\[\d+', name)
                  and re.search(r'(?m)^plugin=org\.kde\.(?:plasma\.folder|desktopcontainment)$',body)
                  and not re.search(r'(?m)^lastScreen=(?!0$)',body)
                  for name,body in zip(sections[1::2],sections[2::2]))
    if not primary:
        problems.append('未识别文件夹视图。请登录一次 Plasma 桌面后重试。')
    roots = [Path(path) for path in (qml, '/usr/lib/qt6/qml','/usr/lib64/qt6/qml') if path]
    roots.extend(Path('/usr/lib').glob('*/qt6/qml'))
    modules = set()
    for file in (BASE/'share').rglob('*.qml'):
        modules.update(re.findall(r'(?m)^\s*import\s+([a-zA-Z][.\w]*)',file.read_text()))
    modules.discard('org.kde.kwin')  # supplied by the switcher engine
    missing = sorted(name for name in modules if not any(
        (root/name.replace('.','/')/'qmldir').is_file() for root in roots))
    if missing:
        problems.append('找不到 QML 模块 ' + ', '.join(missing))
    roots = [Path(p) for p in (plugins,'/usr/lib/qt6/plugins','/usr/lib64/qt6/plugins') if p]
    roots.extend(Path('/usr/lib').glob('*/qt6/plugins'))
    for label, glob in [('Kvantum','styles/*kvantum*.so'),
                        ('Aurorae','org.kde.kdecoration*/org.kde.kwin.aurorae.v2.so')]:
        if not any(any(root.glob(glob)) for root in roots):
            problems.append('找不到插件 ' + label)
    return problems


def detect(layout, assets_only=False, globals_text=""):
    shell = shutil.which('plasmashell')
    plasma = plasma_version(shell)
    qt, qml, plugins = qt_info(shell, plasma)
    choice = select(plasma,qt,assets_only=assets_only,globals_text=globals_text)
    if choice.full:
        return select(plasma,qt,full_problems(qml,plugins,layout))
    return choice
