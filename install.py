#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Restore a curated Plasma desktop in the current user's profile."""
import argparse
import compat
import contextlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess as sp
import tempfile
from datetime import datetime

BASE = Path(__file__).resolve().parent
SHARE = Path('.local/share')
CFG = Path('.config')
LAYOUT = CFG / 'plasma-org.kde.plasma.desktop-appletsrc'
BACKUPS = Path('.local/state/win11-plasma-public')
DESKTOP = Path('plasma/plasmoids/org.kde.desktopcontainment')
HOME = Path.home().resolve()


def load(name):
    return json.loads((BASE / name).read_text())


def read(path):
    return path.read_text() if path.exists() else ''


def groups(text):
    # Retain opaque KConfig values, including escapes and nested groups.
    parts = re.split(r'(?m)^(?=\[[^\n]+\]$)', text)
    return {block.partition('\n')[0]: block for block in parts}


def value(block, key, default=''):
    match = re.search(r'(?m)^' + re.escape(key) + '=(.*)$', block)
    return match[1] if match else default


def merge(text, settings):
    blocks = groups(text)
    for name, keys in settings.items():
        title = '[' + name + ']'
        lines = blocks.get(title, title).rstrip('\n').split('\n')
        lines = [line for line in lines if line.partition('=')[0] not in keys]
        lines.extend(f'{k}={v}' for k, v in keys.items())
        blocks[title] = '\n'.join(lines) + '\n\n'
    return '\n'.join(block.rstrip('\n')+'\n' for block in blocks.values() if block)


def app_exists(app):
    if app.startswith('preferred://'):
        return True
    name = app.removeprefix('applications:')
    paths = [HOME / SHARE, *map(Path, os.getenv('XDG_DATA_DIRS','/usr/local/share:/usr/share').split(':'))]
    return any((d / 'applications' / name).is_file() for d in paths)


def layout(options, settings):
    blocks = groups(read(HOME / LAYOUT))
    ids = [int(n) for k in blocks for n in re.findall(r'\[(\d+)\]', k)]
    panel = load('panel.json')
    remap = {}
    for k in panel:
        for n in re.findall(r'\[(\d+)\]', k):
            if n not in remap:
                remap[n] = str(max(ids or [0]) + 1 + len(remap))
    desktops = []
    for k, body in list(blocks.items()):
        if not re.fullmatch(r'\[Containments\]\[\d+\]', k):
            continue
        if value(body, 'lastScreen', '0') != '0':
            continue
        if value(body,'plugin') == 'org.kde.panel' and value(body,'location') == '4':
            for sub in list(blocks):
                if sub.startswith(k):
                    del blocks[sub]
        elif value(body,'plugin') in ('org.kde.plasma.folder','org.kde.desktopcontainment'):
            desktops.append(k)
    if not desktops:
        raise RuntimeError('请在主屏幕完成一次 Plasma 桌面登录后再安装。')
    cfg = {}
    for key, vals in panel.items():
        if 'AppletOrder' in vals:
            vals['AppletOrder'] = ';'.join(remap[i] for i in vals['AppletOrder'].split(';'))
        if 'launchers' in vals:
            vals['launchers'] = ','.join(a for a in vals['launchers'].split(',') if app_exists(a))
        if 'menuLayout' in vals:
            logo = HOME / SHARE / 'plasma/plasmoids/org.kde.windowsmodern.startmenu/contents/ui/start11.svg'
            pins = load('pins.json')
            apps = [a for item in pins for a in item.get('apps',[item['key']]) if app_exists(a)]
            for app in ['org.kde.dolphin','systemsettings','org.kde.konsole','org.kde.plasma-systemmonitor','org.kde.kate','firefox']:
                name = 'applications:' + app + '.desktop'
                if len(apps) < 6 and name not in apps and app_exists(name):
                    apps.append(name)
            vals.update(icon=str(logo), customButtonImage=logo.as_uri(),
                        favoriteApps=','.join(a.removeprefix('applications:') for a in apps),
                        favoritesPortedToKAstats='false',
                        pinnedLayout=json.dumps(pins,ensure_ascii=False,separators=(',',':')))
        new = re.sub(r'\[(\d+)\]', lambda m:'['+remap[m[1]]+']',key)
        cfg[new[1:-1]] = vals
        if vals.get('plugin') == 'local.win11.weather':
            cfg[new[1:-1]+'][Configuration][General'] = {'city':options.city}
    view = 'PlasmaViews][Panel ' + remap['2537']
    settings['plasmashellrc'] = {view:{'floating':'0','panelOpacity':'0','shell':'org.kde.plasma.desktop'},
                                view+'][Defaults':{'thickness':'48'}}
    return merge(''.join(blocks.values()).rstrip()+'\n\n',cfg)


def xdg(key):
    p = Path(sp.check_output(['xdg-user-dir',key],text=True).strip())
    return p if p.is_absolute() else HOME


def shortcuts(put, test):
    desk = HOME/'Desktop' if test else xdg('DESKTOP')
    if desk == HOME or not desk.resolve().is_relative_to(HOME):
        print('桌面已禁用或位于家目录外，跳过快捷方式。')
        return
    pc = SHARE/'此电脑'

    def link(path, name, icon, url, extra=''):
        if os.path.lexists(HOME/path):
            print('保留已有条目',path)
            return
        put(path, f'[Desktop Entry]\nType=Link\nName={name}\nIcon={icon}\nURL={url}\n'+extra,0o755)

    if not (HOME/pc/'.directory').exists():
        put(pc/'.directory','[Desktop Entry]\nType=Directory\nName=此电脑\nIcon=computer\n')
    for key, label, icon in [('DESKTOP','桌面','user-desktop'),('DOCUMENTS','文档','folder-documents'),
                            ('DOWNLOAD','下载','folder-downloads'),('MUSIC','音乐','folder-music'),
                            ('PICTURES','图片','folder-pictures'),('VIDEOS','视频','folder-videos')]:
        dest = desk if test else xdg(key)
        if dest != HOME and dest.is_dir():
            link(pc/label,label,icon,dest.as_uri())
    link(pc/'本地磁盘','本地磁盘','drive-harddisk','file:///')
    link(pc/'网络','网络','folder-network','remote:/')
    link(desk.relative_to(HOME)/'此电脑.desktop','此电脑','computer',(HOME/pc).as_uri())
    link(desk.relative_to(HOME)/'回收站.desktop','回收站','user-trash-full','trash:/',
         'EmptyIcon=user-trash\n')


def portable_palette(text, kde):
    """Only touch recognized keys that the running desktop already uses."""
    if not compat.supports_palette(text):
        raise RuntimeError('KDE 配置已变化。请重新检查安装模式。')
    lines = text.splitlines(keepends=True)
    group = ''
    for index,line in enumerate(lines):
        if line.startswith('['):
            group = line.rstrip('\r\n')[1:-1]
            continue
        key, sep, old = line.partition('=')
        if not sep or key not in kde.get(group, {}):
            continue
        if ((group,key) in (('Icons','Theme'),('General','ColorScheme'))
                or group.startswith(('Colors:', 'ColorEffects:'))):
            end = old[len(old.rstrip('\r\n')):]
            lines[index] = key+'='+kde[group][key]+end
    return ''.join(lines)


def stage(directory, options, plan):
    targets = []

    def put(path, text, mode=0o600):
        file = directory/path
        file.parent.mkdir(parents=True,exist_ok=True)
        file.write_text(text)
        file.chmod(mode)
        targets.append(path)

    patterns = ['color-schemes/*.colors']
    patterns.append('icons/PlasmaFluentLight')
    if plan.mode in ('full','theme'):
        patterns.append('plasma/desktoptheme/*')
    if plan.full:
        patterns += ['plasma/plasmoids/*','plasma/look-and-feel/*','aurorae/themes/*',
                     'kwin/*/*','locale/*/LC_MESSAGES/*.mo']
    for pattern in patterns:
        for src in sorted((BASE/'share').glob(pattern)):
            path = SHARE/src.relative_to(BASE/'share')
            dest = directory/path
            dest.parent.mkdir(parents=True,exist_ok=True)
            if src.is_dir():
                shutil.copytree(src,dest)
            else:
                shutil.copyfile(src,dest)
            targets.append(path)
    if plan.full:
        kv = Path('Kvantum/Windows-modern')
        shutil.copytree(BASE/kv,directory/CFG/kv)
        targets.append(CFG/kv)
    if plan.full and not options.stock_desktop and shutil.which('patch') and (Path('/usr/share')/DESKTOP).exists():
        dest = directory/SHARE/DESKTOP
        shutil.copytree(Path('/usr/share')/DESKTOP,dest)
        res = sp.run(['patch','--batch','--fuzz=0','-p0','-i',BASE/'assets/desktop.patch'],cwd=dest/'contents/ui')
        if not res.returncode:
            targets.append(SHARE/DESKTOP)
        else:
            print('桌面组件版本不同，跳过文字阴影补丁。')
    settings = load('settings.json')
    if not plan.full:
        # Use a whitelist so that new effect and applet settings cannot leak into fallback modes.
        kde = settings['kdeglobals']
        settings = {'kdeglobals':{k:v for k,v in kde.items()
                                  if k in ('Icons','General') or k.startswith(('Colors:', 'ColorEffects:'))},
                    'plasmarc':settings['plasmarc']}
    if plan.full and not options.test and shutil.which('fc-match'):
        font = sp.check_output(['fc-match','-f','%{family}','HarmonyOS Sans SC'],text=True)
        if 'HarmonyOS Sans SC' in font:
            spec='HarmonyOS Sans SC,10,-1,5,50,0,0,0,0,0'
            settings['kdeglobals']['General'].update(dict.fromkeys(
                ['font','menuFont','smallestReadableFont','taskbarFont','toolBarFont'],spec))
            settings['kdeglobals']['WM']['activeFont']=spec
    if plan.portable:
        path = CFG/'kdeglobals'
        put(path,portable_palette(read(HOME/path),settings['kdeglobals']))
    if plan.assets or plan.portable:
        settings = {}
    if plan.full:
        put(LAYOUT,layout(options,settings))
    for file, changes in settings.items():
        put(CFG/file,merge(read(HOME/CFG/file),changes))
    if plan.full and not options.no_shortcuts:
        shortcuts(put,options.test)
    if len(set(targets)) != len(targets):
        raise RuntimeError('重复的安装路径')
    return targets


def check_path(path):
    if path.is_absolute() or '..' in path.parts or not path.parts or path.is_relative_to(BACKUPS):
        raise ValueError(f'无效路径 {path}')
    target = HOME/path
    if not target.parent.resolve().is_relative_to(HOME) or target.is_symlink():
        raise ValueError(f'路径为链接或位于家目录外，请先检查 {target}')
    return target


def move(src,dst):
    dst.parent.mkdir(parents=True,exist_ok=True)
    if os.path.lexists(dst):
        raise FileExistsError(dst)
    shutil.move(src,dst)


def restore(backup):
    manifest = backup/'manifest.json'
    paths = [Path(p) for p in json.loads(manifest.read_text())]
    for path in paths:
        check_path(path)
    saved = backup/'after'
    for path in reversed(paths):
        current = HOME/path
        old = backup/'before'/path
        if os.path.lexists(current):
            move(current,saved/path)
        if old.exists():
            move(old,current)
    manifest.rename(backup/'restored.json')
    print('已还原。被替换的内容保存在', saved)


def apply(directory,targets,root):
    for path in targets:
        check_path(path)
    backup = root/datetime.now().strftime('%Y%m%d-%H%M%S-%f')
    backup.mkdir(mode=0o700)
    manifest = backup/'manifest.json'
    done = []
    print('安装前备份', backup,flush=True)
    try:
        for path in targets:
            current = HOME/path
            if current.exists():
                move(current,backup/'before'/path)
            done.append(str(path))
            temp = backup/'next.json'
            temp.write_text(json.dumps(done,ensure_ascii=False))
            temp.replace(manifest)
            move(directory/path,current)
    except BaseException:
        if done:
            manifest.write_text(json.dumps(done,ensure_ascii=False))
            restore(backup)
        raise


@contextlib.contextmanager
def session(skip):
    if skip:
        yield
        return
    unit = ['systemctl','--user']
    service = 'plasma-plasmashell.service'
    active = sp.run(unit+['is-active','--quiet',service]).returncode == 0
    if not active and sp.run(['pgrep','-u',str(os.getuid()),'-x','plasmashell'],stdout=sp.DEVNULL).returncode==0:
        raise RuntimeError('当前桌面未由 systemd 管理，请注销后在 TTY 执行。')
    if active:
        sp.run(unit+['stop',service],check=True)
    try:
        yield
    finally:
        if active:
            sp.run(unit+['start',service],check=True)
            if shutil.which('qdbus6'):
                sp.run(['qdbus6','org.kde.KWin','/KWin','org.kde.KWin.reconfigure'])
    print('请注销并重新登录，使窗口主题、光标和欢迎屏幕完全生效。')


def preview(versions, parser):
    if not all(re.fullmatch(r'\d+\.\d+(?:\.\d+)?', v) for v in versions):
        parser.error('请输入 Plasma 和 Qt 版本，例如 --preview 7.0 7.0')
    print('仅预览版本规则，不检测本机依赖，也不会安装。')
    choice = compat.select(*(compat.version(v) for v in versions))
    choice.describe()
    if choice.assets:
        print('若新版本已有可识别的图标和配色键，实际检测时可进入通用模式。')


def show_plan(plan):
    plan.describe()
    if not plan.full:
        print('本次不改面板。若沿用旧家目录，旧组件不会被自动卸载。')
    if plan.assets:
        print('资源目录', HOME/SHARE)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    action = parser.add_mutually_exclusive_group()
    action.add_argument('--apply',action='store_true',help='安装到当前账号')
    action.add_argument('--restore',action='store_true',help='还原最近一次未撤销的安装')
    action.add_argument('--test',action='store_true',help='在临时目录演练安装与还原')
    parser.add_argument('--city',default='',help='天气城市名或气象站号')
    parser.add_argument('--stock-desktop',action='store_true',help='不应用桌面文字补丁')
    parser.add_argument('--no-shortcuts',action='store_true',help='不创建桌面快捷方式')
    action.add_argument('--preview',nargs=2,metavar=('PLASMA','QT'),help='只预览指定版本的匹配结果')
    parser.add_argument('--resources-only',action='store_true',help='只安装资源，不激活或改配置')
    options = parser.parse_args()
    if options.preview:
        return preview(options.preview,parser)
    if not re.fullmatch(r'[\w ·-]{0,48}',options.city):
        parser.error('请提供正常的城市名或气象站号')
    if options.test:
        return test(options)
    if not options.restore:
        plan = compat.detect(read(HOME/LAYOUT),options.resources_only,read(HOME/CFG/'kdeglobals'))
        show_plan(plan)
        if not options.apply:
            print('仅检查，未做修改。安装请使用 --apply。')
            return
    if os.getuid()==0:
        parser.error('请使用普通用户运行，无需 sudo')
    for var,path in [('XDG_CONFIG_HOME',CFG),('XDG_DATA_HOME',SHARE),('XDG_STATE_HOME',BACKUPS.parent)]:
        if Path(os.environ.get(var,HOME/path)) != HOME/path:
            parser.error('暂不支持非标准路径 '+var)
    if options.apply and plan.full and not options.city and os.isatty(0):
        options.city = input('天气城市（留空稍后配置） ').strip()
        if not re.fullmatch(r'[\w ·-]{0,48}',options.city):
            parser.error('城市名无效')
    os.umask(0o077)
    root = HOME/BACKUPS
    if not root.resolve().is_relative_to(HOME):
        parser.error('备份路径在家目录之外')
    root.mkdir(mode=0o700,parents=True,exist_ok=True)
    if options.restore:
        history = sorted(root.glob('*/manifest.json'))
        if not history:
            parser.error('没有待还原的备份')
        # Old backups use the same path list. Only a saved panel requires stopping Plasma.
        paths = json.loads(history[-1].read_text())
        with session(str(LAYOUT) not in paths):
            restore(history[-1].parent)
        if str(LAYOUT) not in paths:
            print('如有需要，请注销后重新登录。')
    else:
        with tempfile.TemporaryDirectory(dir=root) as scratch:
            directory = Path(scratch)
            with session(not plan.full):
                apply(directory,stage(directory,options,plan),root)
        if not plan.full:
            print('安装已完成。可用 --restore 撤销。')
            if not plan.assets:
                print('请注销后重新登录以应用主题。')


def test(options):
    global HOME
    full = compat.select((6,8,4),(6,12,1))
    assert full.full
    with tempfile.TemporaryDirectory(prefix='plasma-test-') as tmp:
        HOME = Path(tmp)/'new user'
        (HOME/CFG).mkdir(parents=True)
        (HOME/'Desktop').mkdir()
        (HOME/'Desktop/回收站.desktop').write_text('existing file')
        (HOME/CFG/'kdeglobals').write_text('[General]\nOther=keep\n\n[Icons]\nTheme=old\n')
        (HOME/CFG/'kcminputrc').write_text('[Mouse]\ncursorTheme=keep\n')
        (HOME/CFG/'plasma_workspace.notifyrc').write_text('[Event/startkde]\nSound=keep\n')
        (HOME/LAYOUT).write_text('[Containments][1]\nplugin=org.kde.plasma.folder\nlastScreen=0\n\n'
                                '[Containments][1][Wallpaper][org.kde.image][General]\nImage=file:///keep.jpg\n\n'
                                '[Containments][33]\nplugin=org.kde.panel\nlocation=4\nlastScreen=0\n\n'
                                '[Containments][33][Applets][55]\nplugin=old\n\n'
                                '[Containments][99]\nplugin=org.kde.panel\nlocation=3\nlastScreen=1\n')
        files = {p:p.read_bytes() for p in HOME.rglob('*') if p.is_file()}
        root = HOME/BACKUPS
        root.mkdir(parents=True)
        with session(True):
            for i in range(2):
                directory = Path(tmp)/str(i)
                apply(directory,stage(directory,options,full),root)
                conf = read(HOME/LAYOUT)
                assert conf.count('plugin=local.win11.network\n')==1
                assert conf.count('plugin=org.kde.panel\n')==2 and 'plugin=old' not in conf
                assert '[Containments][99]' in conf and 'Other=keep' in read(HOME/CFG/'kdeglobals')
                assert (HOME/'Desktop/回收站.desktop').read_text()=='existing file'
                if not options.no_shortcuts:
                    assert (HOME/SHARE/'此电脑').as_uri() in read(HOME/'Desktop/此电脑.desktop')
                assert not any(p.is_symlink() and (not p.exists() or not p.resolve().is_relative_to(HOME))
                               for p in (HOME/SHARE/'icons').rglob('*'))
                assert 'Image=file:///keep.jpg' in conf
                assert 'cursorTheme=keep' in read(HOME/CFG/'kcminputrc')
                assert 'Sound=keep' in read(HOME/CFG/'plasma_workspace.notifyrc')
                assert not (HOME/SHARE/'sounds').exists()
                assert 'customButtonImage=file://' in conf and 'new%20user' in conf
                assert 'city='+options.city+'\n' in conf
                assert (HOME/SHARE/'plasma/plasmoids/local.win11.network/metadata.json').is_file()
                assert (HOME/SHARE/'plasma/plasmoids/org.kde.windowsmodern.startmenu/contents/ui/start11.svg').is_file()
                assert (HOME/SHARE/'icons/PlasmaFluentLight/index.theme').is_file()
                assert read(HOME/CFG/'kdeglobals').count('Theme=PlasmaFluentLight\n')==1
                for block in groups(conf).values():
                    order = value(block,'AppletOrder')
                    if order:
                        assert len(order.split(';'))==12
                        assert all('[Applets]['+n+']' in conf for n in order.split(';'))
            for manifest in sorted(root.glob('*/manifest.json'),reverse=True):
                restore(manifest.parent)
        assert files == {p:p.read_bytes() for p in HOME.rglob('*') if not p.is_relative_to(root) and p.is_file()}
        print('完整模式连续两次安装、图标链接和两次还原验证通过。')
        for index, plan in enumerate([compat.select((6,9,0),(6,12,1)),
                                      compat.select((7,0,0),(7,0,0)),
                                      compat.select((8,0,0),(8,0,0))]):
            directory = Path(tmp)/f'fallback-{index}'
            targets = stage(directory,options,plan)
            assert LAYOUT not in targets and CFG/'kwinrc' not in targets
            assert all('plasmoids' not in p.parts and 'kwin' not in p.parts for p in targets)
            assert any('icons' in p.parts for p in targets)
            assert any('color-schemes' in p.parts for p in targets)
            assert not any(p.suffix in ('.qml','.js','.sh') for p in directory.rglob('*'))
            if index:
                assert plan.assets and all(p.is_relative_to(SHARE) for p in targets)
            else:
                assert plan.mode == 'theme' and CFG/'kdeglobals' in targets
                assert 'LookAndFeelPackage=' not in read(directory/CFG/'kdeglobals')
            apply(directory,targets,root)
            assert read(HOME/LAYOUT) == files[HOME/LAYOUT].decode()
            restore(next(root.glob('*/manifest.json')).parent)
            assert files == {p:p.read_bytes() for p in HOME.rglob('*') if not p.is_relative_to(root) and p.is_file()}
        palette = HOME/CFG/'kdeglobals'
        original = '[General]\nColorScheme=Old\nName=untouched\n[Icons]\nTheme=Old\n[Sounds]\nTheme=keep\n'
        palette.write_text(original)
        plan = compat.select((7,1,0),(7,0,0),globals_text=original)
        assert plan.portable
        directory = Path(tmp)/'portable'
        targets = stage(directory,options,plan)
        assert [p for p in targets if p.is_relative_to(CFG)] == [CFG/'kdeglobals']
        apply(directory,targets,root)
        assert 'ColorScheme=WindowsModernLight' in read(palette)
        assert 'Theme='+load('settings.json')['kdeglobals']['Icons']['Theme'] in read(palette)
        assert 'Name=untouched' in read(palette) and '[Sounds]\nTheme=keep' in read(palette)
        assert read(HOME/LAYOUT) == files[HOME/LAYOUT].decode()
        restore(next(root.glob('*/manifest.json')).parent)
        assert read(palette) == original
        print('模拟 Plasma 6.9、7 和 8 的主题、通用和资源模式验证通过。')


if __name__ == '__main__':
    main()
