"""Prepare a Mac-only GitHub Release from a fresh pack/build.sh output. Never publish."""
import argparse
import hashlib
from pathlib import Path
import plistlib
import re
import shutil
import stat
import subprocess
import tempfile
import zipfile


def require(value, message):
    if not value:
        raise ValueError(message)


def architectures(path):
    require(path.is_file() and not path.is_symlink(), f'缺少可执行文件 {path.name}')
    return set(subprocess.check_output(['/usr/bin/lipo', '-archs', path], text=True).split())


def bundle(path, identifier, executable):
    info = plistlib.loads((path / 'Contents/Info.plist').read_bytes())
    require(info['CFBundleIdentifier'] == identifier and info['CFBundleExecutable'] == executable,
            '应用标识或可执行文件不符')
    return info, architectures(path / 'Contents/MacOS' / executable)


def asset_names(version, architectures):
    require(re.fullmatch(r'(?:0|[1-9][0-9]{0,5})(?:\.(?:0|[1-9][0-9]{0,5})){2}', version), '需要三段式版本号')
    require(architectures and architectures <= {'arm64', 'x86_64'}, '无法识别 Mac 芯片架构')
    arch = 'universal' if len(architectures) == 2 else next(iter(architectures))
    return (f'macos-v{version}', f'ScenePack-macOS-{version}-{arch}.zip',
            f'ScenePack-Skill-macOS-{version}.zip')


def verify_skill(path, engine, directory):
    with zipfile.ZipFile(path) as files:
        names = files.namelist()
        require(len(names) == len(set(names)) and all(
            name.startswith('scene-pack/') and '..' not in name.split('/') and '\\' not in name
            for name in names), '请使用单独构建的 scene-pack.zip')
        require(all(not stat.S_ISLNK(member.external_attr >> 16) for member in files.infolist()),
                '创作工具中出现了符号链接')
        for name in ('SKILL.md', 'scripts/scene.py', 'assets/world/world.json'):
            require('scene-pack/' + name in names, '创作工具不完整')
        # A stale ZIP can contain older guides, starter art or Swift preview sources.
        contents = {}
        for source in directory.rglob('*'):
            require(not source.is_symlink(), '创作工具目录中出现了符号链接')
            if source.is_file():
                contents['scene-pack/' + source.relative_to(directory).as_posix()] = source
        require(set(contents) == {m.filename for m in files.infolist() if not m.is_dir()} and all(
            files.read(name) == source.read_bytes() for name, source in contents.items()),
            '创作工具压缩包与构建目录不一致')
        require((engine / 'pack.py').is_file(), '应用缺少主题引擎')
        for source in engine.rglob('*'):
            if not source.is_file():
                continue
            relative = source.relative_to(engine).as_posix()
            target = 'scene-pack/scripts/' + relative
            if relative.startswith('starter/'):
                target = 'scene-pack/assets/world/' + relative[len('starter/'):]
            elif source.parent == engine and source.suffix == '.md':
                target = 'scene-pack/references/' + relative
            elif not source.suffix:
                # Signed native executables are only shipped inside the app.
                continue
            require(target in names and files.read(target) == source.read_bytes(),
                    '应用和创作工具的引擎版本不一致')
        require(files.testzip() is None, '创作工具压缩包损坏')


def sha(path):
    digest = hashlib.sha256()
    with path.open('rb') as source:
        for data in iter(lambda: source.read(1024 * 1024), b''):
            digest.update(data)
    return digest.hexdigest()


def prepare(source, output):
    app = source / '景匣.app'
    helper = app / 'Contents/Helpers/SceneDesktop.app'
    skill = source / 'scene-pack.zip'
    directory = source / 'scene-pack'
    for target in (app, helper, skill, directory):
        require(not target.is_symlink(), '请从实际构建目录打包')
    verify = ['/usr/bin/codesign', '--verify', '--strict', '--deep']
    subprocess.run([*verify, app], check=True)
    info, archs = bundle(app, 'studio.scenepack.importer', 'Scene')
    _, helper_archs = bundle(helper, 'studio.blockdesk.workshop', 'Workshop')
    require(archs == helper_archs, '景匣和桌面组件的架构不同')
    version = info['CFBundleShortVersionString']
    tag, app_name, skill_name = asset_names(version, archs)
    engine = app / 'Contents/Resources/Engine'
    for name in ('encode', 'extract', 'adapters/finder-host', 'adapters/terminal-helper',
                 'adapters/video-helper', 'adapters/lock-helper', 'adapters/marks-helper'):
        require(archs <= architectures(engine / name), f'{name} 缺少所需的 Mac 芯片架构')
    verify_skill(skill, engine, directory)
    dest = output / tag
    require(not dest.exists() and not dest.is_symlink(), '该版本已打包，请用新的输出位置')
    output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output) as temp:
        root = Path(temp)
        stage = root / tag
        stage.mkdir()
        archive = stage / app_name
        subprocess.run(['/usr/bin/ditto', '-c', '-k', '--norsrc', '--keepParent', app, archive], check=True)
        unpacked = root / 'verify'
        subprocess.run(['/usr/bin/ditto', '-x', '-k', archive, unpacked], check=True)
        subprocess.run([*verify, unpacked / app.name], check=True)
        copy = stage / skill_name
        shutil.copyfile(skill, copy)
        verify_skill(copy, unpacked / app.name / 'Contents/Resources/Engine', directory)
        (stage / f'SHA256SUMS-macOS-{version}.txt').write_text(
            ''.join(f'{sha(file)}  {file.name}\n' for file in (archive, copy)), encoding='utf-8')
        stage.rename(dest)
    return dest


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description='只在本地生成 Mac 发布文件，保留原构建目录。')
    parser.add_argument('build', type=Path, help='pack/build.sh 的输出目录')
    parser.add_argument('output', type=Path, help='按平台和版本分目录存放发布文件')
    args = parser.parse_args()
    try:
        print(prepare(args.build.resolve(), args.output.resolve()))
    except (OSError, ValueError, KeyError, zipfile.BadZipFile, subprocess.CalledProcessError) as error:
        parser.exit(1, f'打包失败，{error}\n')
