"""One ScenePack on Mac and Linux. Keep the outer package intact.

The legacy validator never calls back into this module, including for the
embedded base. Only resolved, inert presentation data reaches the Mac host.
"""
import base64
import hashlib
from pathlib import Path
import shutil
import tempfile
import zipfile

import archive
from archive import FILES, need, dump
import skinpack_v4 as v4

OUTER = '.envelope'
RECIPE = 'World.json'
# A normalized working manifest is private to our engine. It is never written
# into either of the two public manifests or handed to archive.build().
WORLD = '_world'
DRAW = {
    'desktop': {'background'}, 'launcher': {'icon', 'frame', 'background', 'map', 'overlay', 'thumbnail'},
    'dock': {'frame', 'background'}, 'app-icons': {'frame'}, 'panel': {'icon'}
}
DETAILS = {
    'desktop': '按本地时间切换景匣桌面和图鉴的背景。',
    'launcher': '场景小地图、主菜单头像和分时背景可由主题提供。应用图鉴使用主题图标、边框、形状、间距和配色。',
    'app-icons': '在景匣里给本机应用套用图案和物品格，保留原应用。',
    'dock': '景匣 Dock 使用底包的布局和图案，可随时段切换底图。',
    'panel': '保留 Mac 菜单，使用景匣的上沿装饰和徽记。',
    'terminal': '终端仍由底包的配色和背景控制。',
    'file-manager': '访达仍使用底包规则，只调整选定的文件夹和文件。',
    'lock': '仅处理底包中另行选中的锁屏视频。',
    'entry': '仅处理底包中另行选中的验证后动画。',
    'boot': '保留 Mac 启动画面。', 'greeter': '保留系统登录和身份验证。',
    'toolkit': '不改全局控件。', 'window': '不改第三方窗口边框。',
    'notification': '保留系统通知。', 'control-center': '保留系统控制中心。'
}


def read(path, root):
    """Return an internal base view, never a silently downgraded v4."""
    root = Path(root)
    need(not any(root.iterdir()), '需要空的临时目录')
    v4._preflight(path, allow_comment=True)
    with zipfile.ZipFile(path) as z:
        extended = v4.BASE in z.namelist()
    if not extended:
        return archive.read(path, root)
    with tempfile.TemporaryDirectory(dir=root.parent) as tmp:
        outer = Path(tmp)
        world, base = v4._read(path, outer, project_base=True)
        inner = outer / ".base"
        for part in inner.iterdir():
            part.rename(root / part.name)
        inner.rmdir()
        # Retain the exact base and original metadata for unpack and export.
        dest = root / OUTER
        dest.mkdir()
        for child in outer.iterdir():
            child.rename(dest / child.name)
    base[WORLD] = world
    return base


def public(m):
    return m.get(WORLD, m)


def base(m):
    return {k: value for k, value in m.items() if k != WORLD}


def identity(m):
    if WORLD in m:
        return hashlib.sha256(dump(m[WORLD])).hexdigest()
    return m['files'].get(FILES['desktop'],{}).get('sha256')


def validate_card(m):
    archive.inventory(base(m))
    if WORLD in m:
        v4.inventory(m[WORLD], with_files=True)


def build(folder, manifest, dest):
    project = {k: v for k, v in manifest.items() if k != 'files'}
    files = {n: folder / n for n in v4.inventory(project)}
    need(not folder.is_symlink() and all(not p.is_symlink() and not p.parent.is_symlink()
                                         for p in files.values()), '项目中不允许目录链接')
    return v4.build(project, {n: p.resolve() for n, p in files.items()}, dest)


def rebuild(m, root, new_base, dest):
    """Preserve all authored roles when editing or shortening the legacy base."""
    outer = m[WORLD]
    sources = {n: (root / OUTER / n).resolve() for n in outer['files']}
    sources[v4.BASE] = new_base.resolve()
    complete = v4.build({k: v for k, v in outer.items() if k != 'files'}, sources, dest)
    return complete


def support(m):
    if WORLD not in m:
        return []
    report = []
    world = m[WORLD]
    for key, role in sorted(world['components'].items()):
        # Required roles are fail-closed. Don't count a v3 alternative as
        # implementation of the distinct v4 property that the author required.
        has_desktop = 'desktop' in m['components']
        drawn = key in DRAW and has_desktop
        exact = drawn and key == 'desktop'
        for phase in v4.PHASES:
            value = v4.resolve_component(world, key, phase)
            if value['style'] or set(value['assets']) - DRAW.get(key, set()):
                exact = False
        state = 'native' if exact else 'partial' if drawn else 'preserved'
        required = role.get('required', False)
        report.append(dict(key=key, state=state, required=required,
                           blocked=required and not exact, detail=DETAILS[key] if has_desktop or key not in DRAW
                           else '没有桌面底包，保留原设置。'))
    if 'interface' in world:
        design=world['interface']
        labels={'scene':'站台桌面','menu':'频道菜单','inventory':'应用仓库','rail':'快捷侧栏','wheel':'分区轮盘'}
        parts=[v for k,v in labels.items() if k in design]
        if 'entry' in design:
            events=design['entry']['events']
            timing='和'.join(name for key,name in [('switch','换入时'),('unlock','解锁后')] if key in events)
            parts.append(timing+'的电视开机效果')
        note='锁屏和进入视频以预览里勾选的项目为准。' if {'lock','entry'} & set(m['components']) else '系统锁屏和原有解锁视频保留。'
        report.append(dict(key='interface', state='native' if 'desktop' in m['components'] else 'preserved',
                           required=False,blocked=False,detail='、'.join(parts)+'。'+note))
    if 'ui' in world:
        # A live window preview can exercise the portable controls. It cannot
        # promise a persistent edge or native Linux workspace switching.
        must = world['ui'].get('required', True)
        preview = '可在图鉴里操作专属布局。不会替换系统栏或切换 Linux 工作区。'
        report.append(dict(key='layout', state='partial' if 'desktop' in m['components'] else 'preserved',
                           required=must, blocked=must,
                           detail=preview if 'desktop' in m['components'] else '缺少桌面，保留布局定义。'))
    if "play" in world:
        must = world["play"]["required"]
        report.append(dict(key="play",state="preserved",required=must,blocked=must,detail="目前 Mac 仅收藏并保留互动模块；未提供桌面游戏宿主。"))
    return report


def can_apply(m, keys):
    required = [r for r in support(m) if r['required']]
    missing = [r['key'] for r in required if r['blocked'] or 'desktop' not in keys]
    need(not missing, 'Mac 无法完整启用或未选择必需项 ' + '、'.join(missing) + '。仍可预览和收藏。')


def recipe(m, root):
    """Embed only referenced PNGs. The Swift decoder never resolves a path."""
    world = public(m)
    need(WORLD in m and 'desktop' in m['components'], '此包没有可用的世界桌面。')
    assets = set()
    phases = {}
    for phase, start in v4.phase_schedule(world).items():
        parts = {}
        for key, slots in DRAW.items():
            part = v4.resolve_component(world, key, phase)
            if not part:
                continue
            refs = {k: v for k, v in part['assets'].items() if k in slots}
            assets.update(refs.values())
            parts[key] = dict(style=part['style'], assets=refs)
        phases[phase] = dict(start=start, parts=parts)
    if 'ui' in world:
        assets.update(v4.layout_schema.validate(world['ui']))
    images = {key: base64.b64encode((root / OUTER / key).read_bytes()).decode('ascii')
              for key in sorted(assets)}
    result = dict(format='scene.world/1', name=world['name'], phases=phases, images=images,
                  desktopID=m['files'][FILES['desktop']]['sha256'], id=identity(m))
    if 'interface' in world:
        result['interface'] = world['interface']
    if 'setup' in world:
        result['start'] = world['setup']['start']
    if 'apps' in m['components']:
        # Resolve semantic colors for the scene, without configuring any
        # external application or exporting its overrides to the renderer.
        import palette
        scheme = palette.load(root / FILES['apps'])
        desktop = archive.parse((root / FILES['desktop']).read_bytes())['palette']
        result['palettes'] = {name: {key: int(value.lstrip('#'), 16) for key, value in colors.items()}
                              for name, colors in [('original', desktop), ('light', scheme['light']),
                                                   ('dark', scheme['dark'])]}
    if 'ui' in world:
        result['layout'] = world['ui']
    return result


def stage(m, root):
    if WORLD not in m or 'desktop' not in m['components']:
        return None
    dest = root / RECIPE
    with dest.open('xb') as output:
        output.write(dump(recipe(m, root)))
    return dest


def preview(m, root, out, expected=None):
    """No adapter probes, no saved selections and no app launches."""
    import engine
    from adapters import bars
    need('desktop' in m['components'], '这个包没有桌面，可在景匣里查看其他组件。')
    need(not expected or engine.fingerprint(m) == expected, '主题内容已变，请重新打开。')
    if not out.exists() and not out.is_symlink():
        out.mkdir(mode=0o700)
    need(out.is_dir() and not out.is_symlink() and not any(out.iterdir()), '请指定新的或空的预览目录，不能使用链接。')
    views = ['desktop'] + (['bars'] if 'bars' in m['components'] else [])
    target = out / 'verified.blockskin'
    with (root / FILES['desktop']).open('rb') as src, target.open('xb') as f:
        shutil.copyfileobj(src, f)
    if 'bars' in views:
        bars.preview(root / FILES['bars'], out)
        shutil.copyfile(root / FILES['bars'], out / 'bars.json')
    if WORLD in m:
        with (out / RECIPE).open('xb') as file:
            file.write(dump(recipe(m, root)))
    return dict(name=public(m)['name'], format=public(m)['format'], digest=engine.fingerprint(m),
                components=views, available=list(m['components']), roles=support(m))
