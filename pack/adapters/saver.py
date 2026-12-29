"""macOS 27, current user only. Install a local screen saver without selecting it."""
import ctypes
import hashlib
import json
import os
from pathlib import Path
import platform
import plistlib
import re
import stat
import subprocess
import sys
import tempfile

from archive import digest, need
from . import lock

OUT = Path.home() / "Library/Screen Savers"
SOURCE = Path(__file__).resolve().with_name("Saver.m")
JOURNAL = "saver-receipt.json"
MOVIE = "Contents/Resources/aerial.mov"
FILES = {MOVIE, "Contents/Resources/poster.png", "Contents/Info.plist",
         "Contents/MacOS/Saver", "Contents/_CodeSignature/CodeResources"}
CHOOSE = "请在「系统设置 → 墙纸 → 屏幕保护程序 → 自定义 → 其他」手动选择。"


def available():
    return sys.platform == "darwin" and platform.mac_ver()[0].split(".")[0] == "27"


def _directory(path):
    info = path.lstat()
    need(path.resolve() == path and stat.S_ISDIR(info.st_mode) and info.st_uid == os.getuid()
         and not info.st_mode & 0o022, "屏保目录或恢复记录目录不安全，已保留现状。")


def _home():
    need(os.geteuid() != 0 and os.geteuid() == os.getuid(), "请以当前普通用户操作屏幕保护程序。")
    _directory(OUT.parent)
    if os.path.lexists(OUT):
        _directory(OUT)


def _target(key):
    need(isinstance(key, str) and re.fullmatch("[0-9a-f]{64}", key), "屏保摘要无效。")
    return OUT / ("景匣 · " + key[:8] + ".saver")


def _info(key):
    return dict(CFBundleName=_target(key).stem, CFBundleIdentifier="studio.scenepack.movie." + key[:16],
                CFBundleExecutable="Saver", CFBundlePackageType="BNDL", CFBundleVersion="1",
                CFBundleShortVersionString="1.0.0", NSPrincipalClass="SPSceneView_" + key[:16])


def _run(args, message):
    try:
        result = subprocess.run(args, stdin=subprocess.DEVNULL, capture_output=True, timeout=90)
    except (OSError, subprocess.SubprocessError) as exc:
        raise ValueError(message) from exc
    need(result.returncode == 0, message)


def _verify(bundle):
    _run(["/usr/bin/codesign", "--verify", "--strict", "--deep", bundle],
         "屏保签名无法通过验证，已保留现有文件。")


def _snapshot(bundle):
    """Refuse extra files, links or edits, including those inside a signed bundle."""
    _directory(bundle)
    files = {}
    for path in bundle.rglob("*"):
        rel = path.relative_to(bundle).as_posix()
        info = path.lstat()
        if stat.S_ISDIR(info.st_mode):
            need(any(f.startswith(rel + "/") for f in FILES), "屏保目录已变动。")
            _directory(path)
        else:
            need(rel in FILES and stat.S_ISREG(info.st_mode) and info.st_nlink == 1
                 and info.st_uid == os.getuid() and not info.st_mode & 0o022, "屏保文件已变动。")
            files[rel] = digest(path)
    need(set(files) == FILES, "同名屏保不完整，已保留现状。")
    need(files["Contents/Info.plist"] == hashlib.sha256(plistlib.dumps(_info(files[MOVIE]))).hexdigest(),
         "已有其他同名屏保，已保留现状。")
    _verify(bundle)
    return files


def preview(key):
    # Only return a verified local movie, never execute a screen saver for preview.
    _home()
    target = _target(key)
    need(_snapshot(target)[MOVIE] == key, "屏保画面不匹配，无法预览。")
    return target / MOVIE


def _assess(path, poster):
    need(available(), "独立屏保适配目前支持 macOS 27。")
    _home()
    description = lock.inspect_asset(path, poster)
    key = digest(path)
    target = _target(key)
    if os.path.lexists(target):
        files = _snapshot(target)
        need(files[MOVIE] == key, "已有其他同名屏保，已保留现状。")
        return key, dict(status="same", folder=str(OUT), detail=f"已安装「{target.stem}」。" + CHOOSE)
    need(SOURCE.is_file() and not SOURCE.is_symlink(), "请使用带屏保模板的完整景匣。")
    _run(["/usr/bin/xcode-select", "-p"], "生成屏保需要 Xcode 命令行工具。")
    return key, dict(status="ready", detail=f"仅为当前用户安装屏保「{target.stem}」。"
                     + CHOOSE + "不会更改登录、密码或现有屏保选择。" + description)


def plan(path, poster=None):
    try:
        return _assess(Path(path), poster)[1]
    except (OSError, ValueError) as exc:
        return dict(status="blocked", detail=str(exc))


def _build(bundle, key):
    contents = bundle / "Contents"
    binary = contents / "MacOS/Saver"
    binary.parent.mkdir(mode=0o700)
    info = _info(key)
    (contents / "Info.plist").write_bytes(plistlib.dumps(info))
    _run(["/usr/bin/clang", "-fobjc-arc", "-O2", "-bundle", "-DSPSceneView=" + info["NSPrincipalClass"],
          "-framework", "ScreenSaver", "-framework", "AVFoundation", "-framework", "AppKit",
          "-framework", "Foundation", "-framework", "QuartzCore", SOURCE, "-o", binary],
         "本机编译屏保失败，请检查 Xcode 命令行工具。")
    _run(["/usr/bin/codesign", "-s", "-", "--timestamp=none", bundle], "屏保本机签名失败。")


def _move(src, dest):
    # Darwin renamex_np(RENAME_EXCL) publishes atomically without replacing even an empty folder.
    rename = ctypes.CDLL(None, use_errno=True).renamex_np
    rename.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_uint]
    if rename(os.fsencode(src), os.fsencode(dest), 0x00000004) != 0:
        raise ValueError("无法移动屏保，已保留现有文件。")


def apply(path, backup):
    path, backup = Path(path), Path(backup).absolute()
    _directory(backup)
    with tempfile.TemporaryDirectory(dir=backup) as tmp:
        poster = Path(tmp) / "poster.png"
        key, row = _assess(path, poster)
        if row["status"] == "same":
            return dict(changed=False, adapter="saver", detail=row["detail"])
        target = _target(key)
        bundle = Path(tmp) / target.name
        movie = bundle / MOVIE
        movie.parent.mkdir(mode=0o700, parents=True)
        poster.rename(movie.with_name("poster.png"))
        lock._copy(path, movie, key)
        _build(bundle, key)
        receipt = dict(adapter="saver", changed=True, asset=key, files=_snapshot(bundle),
                       inode=bundle.stat().st_ino, folder=str(OUT),
                       detail=f"已为当前用户安装屏保「{target.stem}」。" + CHOOSE)
        # Recovery also works after an interruption between publishing and the engine's receipt.
        with (backup / JOURNAL).open("x", encoding="utf-8") as journal:
            os.fchmod(journal.fileno(), 0o600)
            json.dump(receipt, journal, ensure_ascii=False)
            journal.flush()
            os.fsync(journal.fileno())
        _home()
        OUT.mkdir(mode=0o700, exist_ok=True)
        _directory(OUT)
        _move(bundle, target)
        return receipt


def undo(receipt, backup):
    if receipt.get("changed") is False:
        return "屏保未更改。"
    backup = Path(backup).absolute()
    journal = backup / JOURNAL
    if not receipt and not os.path.lexists(journal):
        return "屏保未写入。"
    _home()
    _directory(backup)
    info = journal.lstat()
    need(stat.S_ISREG(info.st_mode) and info.st_size <= 8192 and info.st_uid == os.getuid()
         and not info.st_mode & 0o022, "屏保恢复记录不可用。")
    data = json.loads(journal.read_bytes())
    need(isinstance(data, dict) and data.get("adapter") == "saver" and data.get("changed") is True
         and (not receipt or data == receipt), "屏保恢复记录不匹配。")
    target = _target(data.get("asset"))
    if not os.path.lexists(target):
        return "本次安装的屏保已移除。"
    need(target.lstat().st_ino == data.get("inode") and _snapshot(target) == data.get("files"),
         "屏保后来已变动，已保留当前文件。")
    _move(target, backup / "removed.saver")
    return "已移除本次安装的屏保。如果已手动启用，请在系统设置中另选屏保。"
