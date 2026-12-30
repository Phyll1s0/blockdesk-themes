"""Build from this checkout and upgrade only identifiable ScenePack components."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'pack'))
import uninstall
from archive import need


def verify_bundle(path):
    subprocess.run(['/usr/bin/codesign', '--verify', '--strict', '--deep', path], check=True)


def check_destination(target):
    parent = next(p for p in target.parents if p.exists())
    need(parent.is_dir() and os.access(parent, os.W_OK), f'没有写入权限，请检查 {parent}')


def inspect_targets(keys, *, defer_access=False):
    recorded = uninstall.installed()
    previous = {}
    for key in keys:
        target = uninstall.TARGETS[key]
        uninstall._no_links(target)
        old = None
        if os.path.lexists(target):
            old = uninstall.signature(key)
            if key in recorded:
                need(old == recorded[key], f'检测到手动修改，已保留 {target}。请先备份并移开它。')
            elif key in uninstall.BUNDLES:
                verify_bundle(target)
            elif key == 'cli':
                need(old == uninstall.signature('cli', ROOT / 'scripts/scenepack'),
                     f'命令名已占用，请先移开 {target}')
            else:
                need((target / 'scripts/compat/scripts/theme.py').is_file(),
                     f'无法识别旧技能，请先移开 {target}')
        if not defer_access or old is None or key not in recorded:
            check_destination(target)
        previous[key] = old
    return previous


def changed_sources(sources, previous):
    """Keep verified, already managed files in place. Do not infer identity from a version."""
    recorded = uninstall.installed()
    changes = {}
    for key, src in sources.items():
        dest, old = uninstall.TARGETS[key], previous[key]
        uninstall._no_links(dest)
        if old is not None:
            need(uninstall.signature(key) == old, f'构建期间文件有变，保留 {dest}')
            if recorded.get(key) == old and uninstall.signature(key, src) == old:
                if key in uninstall.BUNDLES:
                    verify_bundle(dest)
                continue
        else:
            need(not os.path.lexists(dest), f'目标位置已被占用 {dest}')
        check_destination(dest)
        changes[key] = src
    return changes


def install(sources, previous, trash=uninstall._trash):
    """Stage beside each target, restore all old paths on any pre-receipt failure."""
    staged, moved, placed = {}, set(), set()
    try:
        for key, src in sources.items():
            dest = uninstall.TARGETS[key]
            dest.parent.mkdir(parents=True, exist_ok=True)
            stage = Path(tempfile.mkdtemp(prefix='.scene-install-', dir=dest.parent))
            staged[key] = stage
            new = stage / dest.name
            if src.is_dir():
                shutil.copytree(src, new, copy_function=shutil.copy)
            else:
                shutil.copy(src, new)
            need(uninstall.signature(key, new) == uninstall.signature(key, src), '复制后校验失败')
            if key in uninstall.BUNDLES:
                verify_bundle(new)
        for key, stage in staged.items():
            dest = uninstall.TARGETS[key]
            uninstall._no_links(dest)
            if previous[key] is not None:
                need(uninstall.signature(key) == previous[key], f'安装期间文件有变，保留 {dest}')
                # Keep a complete backup until the new installation receipt is durable.
                backup = stage / 'previous'
                backup.mkdir()
                dest.rename(backup / dest.name)
                moved.add(key)
            need(not os.path.lexists(dest), f'目标位置已被占用 {dest}')
            (stage / dest.name).rename(dest)
            placed.add(key)
            if key in uninstall.BUNDLES:
                verify_bundle(dest)
        uninstall.record(list(sources))
    except BaseException:
        for key, stage in reversed(list(staged.items())):
            dest = uninstall.TARGETS[key]
            if key in placed:
                dest.rename(stage / dest.name)
            if key in moved:
                (stage / 'previous' / dest.name).rename(dest)
            shutil.rmtree(stage)
        raise
    for key, stage in staged.items():
        try:
            if key in moved:
                trash(stage / 'previous' / uninstall.TARGETS[key].name)
                (stage / 'previous').rmdir()
            stage.rmdir()
        except (OSError, ValueError, subprocess.SubprocessError):
            print('旧版已保留在', stage)


def main():
    parser = argparse.ArgumentParser(description='本机编译并安装景匣和 scenepack 命令。')
    parser.add_argument('--with-skill', action='store_true', help='同时安装或更新 Codex 的 scene-pack 技能')
    parser.add_argument('--dry-run', action='store_true', help='只检查并列出安装位置')
    args = parser.parse_args()
    need(os.geteuid() != 0, '请用普通账户运行，无需 sudo。')
    need(sys.version_info >= (3, 9), '需要 Python 3.9 或更高版本。')
    version = subprocess.check_output(['/usr/bin/sw_vers', '-productVersion'], text=True)
    need(int(version.split('.')[0]) >= 14, '需要 macOS 14 或更新版本。')
    uninstall._safe_state()
    keys = ['app', 'cli'] + (['skill'] if args.with_skill else [])
    previous = inspect_targets(keys, defer_access=True)
    for key, digest in previous.items():
        print('检查更新' if digest else '安装', uninstall.TARGETS[key], flush=True)
    legacy = uninstall.TARGETS['workshop']
    old_host = inspect_targets(['workshop'])['workshop'] if os.path.lexists(legacy) else None
    if old_host:
        print('旧版湖畔工坊已合并到景匣，迁移后旧应用将移到废纸篓。')
    if args.dry_run:
        return
    with tempfile.TemporaryDirectory() as tmp:
        out = Path(tmp)
        subprocess.run(['/bin/bash', ROOT / 'pack/build.sh', out], cwd=ROOT, check=True)
        sources = {k: out / uninstall.TARGETS[k].name for k in keys}
        sources['cli'] = ROOT / 'scripts/scenepack'
        verify_bundle(sources['app'])
        changes = changed_sources(sources, previous)
        if not old_host and 'app' not in changes:
            if not changes:
                print('所选组件都已是当前版本，无需重新安装。')
                return
            install(changes, previous)
            print('已更新 ' + '、'.join(uninstall.TARGETS[k].name for k in changes) + '。景匣和桌面保持原样。')
            return
        if subprocess.run(['/usr/bin/pgrep', '-u', str(os.getuid()), '-f',
                           r'^/Applications/景匣\.app/Contents/MacOS/Scene( |$)'],
                          stdout=subprocess.DEVNULL).returncode == 0:
            raise ValueError('景匣仍在运行，请退出后再更新。')
        helper = Path('Contents/Helpers/SceneDesktop.app/Contents/MacOS/Workshop')
        host = sources['app'] / helper
        if old_host:
            status = subprocess.check_output([legacy / 'Contents/MacOS/Workshop', '--status'], text=True, timeout=10)
            need('Login enabled' not in status and 'Login requiresApproval' not in status,
                 '旧版工坊设置了登录启动，请先在旧版工坊关闭登录启动，再运行安装命令。')
        running = subprocess.run(['/usr/bin/pgrep', '-u', str(os.getuid()), '-f',
                                  r'^/Applications/(湖畔工坊|景匣\.app/Contents/Helpers/SceneDesktop)\.app/Contents/MacOS/Workshop( |$)'],
                                 stdout=subprocess.DEVNULL).returncode == 0
        if running:
            subprocess.run([host, '--quit-and-restore'], check=True, timeout=20)
        try:
            if changes:
                install(changes, previous)
            if old_host:
                need(uninstall.signature('workshop') == old_host, '旧版桌面已被修改，已保留。')
                uninstall._trash(legacy)
        finally:
            if running:
                current = uninstall.TARGETS['app'] / helper
                if current.is_file():
                    subprocess.run([current, '--ensure-desktop'], check=True, timeout=20)
                elif legacy.is_dir():
                    subprocess.run(['/usr/bin/open', '-g', legacy], check=True)
    print('已安装。打开「景匣」试用潮汐电台，或运行 ~/.local/bin/scenepack demo。')


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as exc:
        sys.exit(f'安装未完成。{exc}')
