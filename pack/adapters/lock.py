"""Optional Sequoia 15 aerial adapter. No scripts, destinations or options from skins."""
import hashlib
import json
import os
from pathlib import Path
import platform
import plistlib
import re
import shutil
import signal
import stat
import subprocess
import sys

ASSET = "6D6834A4-2F0F-479A-B053-7D4DC5CB8EB7"
SLOT = Path("/Library/Application Support/com.apple.idleassetsd/Customer/4KSDR240FPS") / (ASSET + ".mov")
INDEX = Path.home() / "Library/Application Support/com.apple.wallpaper/Store/Index.plist"
HISTORY = Path.home() / "Library/Application Support/Blockdesk Workshop/Packs/transactions"
EXTENSION = "/System/Library/ExtensionKit/Extensions/WallpaperVideoExtension.appex/Contents/MacOS/WallpaperVideoExtension"
MAX_BYTES = 768 * 1024 * 1024
# Exact assets observed during development. Unknown downloads must not be overwritten.
KNOWN = {
    "8eb91b34f9cb10f510e8284409cfb44c0ec7578073c912b37c0f757e94898186",  # Apple
    "b97538c0e0dc4c4f29aa3b8079fa78d2010d13dd1e13d2e8b59f8b40c6532295",  # pilot
}
BEFORE = "lock-before.mov"
JOURNAL = "lock-receipt.json"
LINK = "请在系统设置 → 屏幕保护程序选「红杉国家公园日出」，开启「显示为墙纸」和「在所有空间中显示」，再重新检查。"


def _regular(path):
    try:
        info = path.lstat()
    except OSError as exc:
        raise ValueError("无法读取锁屏视频或备份。") from exc
    if not stat.S_ISREG(info.st_mode) or not 16 <= info.st_size <= MAX_BYTES:
        raise ValueError("请使用不超过 768 MiB 的本地 MOV 文件，不支持链接。")
    return info


def _digest(path):
    _regular(path)
    h = hashlib.sha256()
    with path.open("rb") as file:
        for block in iter(lambda: file.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def inspect_asset(path: Path, poster=None) -> str:
    """Check the local movie without enabling playback or contacting other resources."""
    path = Path(path).absolute()
    _regular(path)
    helper = Path(__file__).with_name("lock-helper")
    try:
        with path.open("rb") as file:
            if path.suffix.lower() != ".mov" or file.read(12)[4:] != b"ftypqt  ":
                raise ValueError("锁屏需要独立的 QuickTime MOV 文件。")
        if sys.platform != "darwin":
            raise ValueError("请在 macOS 检查原生锁屏视频。")
        if helper.is_file() and not helper.is_symlink() and os.access(helper, os.X_OK):
            cmd = [str(helper)]
        elif subprocess.run(["/usr/bin/xcode-select", "-p"], capture_output=True).returncode == 0:
            cmd = ["/usr/bin/swift", "-suppress-warnings", str(helper.with_name("lockcheck.swift"))]
        else:
            raise ValueError("缺少锁屏检查工具，请使用完整版或安装 Xcode 命令行工具。")
        proc = subprocess.run(cmd + [str(path)] + ([str(poster)] if poster else []), text=True, capture_output=True, timeout=90)
    except (OSError, subprocess.SubprocessError) as exc:
        raise ValueError("无法完成锁屏视频检查。") from exc
    if proc.returncode != 0 or not proc.stdout.strip():
        raise ValueError(proc.stdout.strip()[:160] or "锁屏视频检查失败。")
    return proc.stdout.strip()


def _linked():
    try:
        data = plistlib.loads(INDEX.read_bytes())
        choice = data["AllSpacesAndDisplays"]
        if choice["Type"] != "linked" or data.get("Spaces") or data.get("Displays"):
            return False
        picked, = choice["Linked"]["Content"]["Choices"]
        config = picked.get("Configuration")
        if picked["Provider"] == "default" and not config:
            return Path("/System/Library/CoreServices/DefaultDesktop.heic").resolve().name == "Sequoia Sunrise.heic"
        return plistlib.loads(config).get("assetID") == ASSET
    except (OSError, TypeError, KeyError, ValueError, AttributeError, plistlib.InvalidFileException):
        return False


def _live():
    if platform.mac_ver()[0].split(".")[0] != "15":
        raise ValueError("原生航拍适配目前只支持 macOS 15。")
    info = _regular(SLOT)
    if (SLOT.resolve() != SLOT or info.st_uid != 0 or info.st_gid != 80
            or stat.S_IMODE(info.st_mode) != 0o644 or info.st_nlink != 1):
        raise ValueError("航拍位置或权限与预期不符，停止操作。")
    return _digest(SLOT)


def _record(folder):
    # Only consider local, user-owned records. Never take paths from receipt data.
    path = folder / JOURNAL
    info = path.lstat()
    if (not stat.S_ISREG(info.st_mode) or info.st_size > 8192 or info.st_uid != os.getuid()
            or info.st_mode & 0o022 or path.resolve() != path.absolute()):
        raise ValueError("锁屏恢复记录不可用。")
    data = json.loads(path.read_text(encoding="utf-8"))
    if (not isinstance(data, dict) or data.get("slot") != ASSET or data.get("changed") is not True
            or data.get("before") == data.get("after")
            or not all(re.fullmatch(r"[0-9a-f]{64}", str(data.get(k))) for k in ("before", "after"))):
        raise ValueError("锁屏恢复记录不完整。")
    return data


def _known(digest):
    if digest in KNOWN:
        return True
    for journal in HISTORY.glob("*/lock/" + JOURNAL):
        try:
            receipt = _record(journal.parent)
            if receipt["after"] == digest and _digest(journal.parent / BEFORE) == receipt["before"]:
                return True
        except (ValueError, OSError):
            continue
    return False


def _assess(path, poster=None):
    description = inspect_asset(path, poster) if poster else inspect_asset(path)
    if platform.mac_ver()[0].split(".")[0] != "15":
        raise ValueError("此原生锁屏组件目前只适配 macOS 15。")
    if not SLOT.exists():
        return "manual", "请先下载「红杉国家公园日出」。" + LINK, None, None
    before, after = _live(), _digest(path)
    if not _linked():
        return "manual", LINK, before, after
    if before == after:
        return "same", "原生锁屏已联动，无需授权或写入。" + description, before, after
    if not _known(before):
        raise ValueError("共享航拍已经变化，无法确认来源，保留现状。")
    return "ready", "将备份并替换共享航拍「红杉国家公园日出」，影响同机使用它的账户。需管理员授权。" + description, before, after


def plan(path: Path, poster=None) -> dict:
    try:
        status, detail, _, _ = _assess(Path(path),poster)
        return {"status": status, "detail": detail}
    except (ValueError, OSError) as exc:
        return {"status": "blocked", "detail": str(exc)}


def _players():
    """Identify only our user's Apple video renderer reading this exact slot."""
    try:
        result = subprocess.run(["/usr/sbin/lsof", "-a", "-u", str(os.getuid()), "-t", str(SLOT)],
                                text=True, capture_output=True, timeout=5)
        return {int(p) for p in result.stdout.splitlines() if p.isdecimal() and int(p) > 1}
    except (OSError, subprocess.SubprocessError):
        return set()


def _refresh(old):
    # The app extension can retain a descriptor pointing at the displaced inode.
    for pid in old - _players():
        try:
            cmd = subprocess.run(["/bin/ps", "-p", str(pid), "-o", "comm="],
                                 capture_output=True, text=True, timeout=3)
            if cmd.stdout.strip() == EXTENSION:
                os.kill(pid, signal.SIGTERM)
        except (OSError, subprocess.SubprocessError):
            pass


def _write(source, before, after):
    if os.geteuid() == 0 or not os.isatty(0):
        raise ValueError("请以普通用户在本机终端运行，授权由系统处理。")
    old = _players()
    if _digest(source) != after or _live() != before:
        raise ValueError("视频或航拍在确认后发生了变化，停止写入。")
    # Only install runs as administrator. No shell, password handling, retained
    # credentials or package-defined arguments. -S uses an atomic rename.
    result = subprocess.run(["/usr/bin/sudo", "-k", "/usr/bin/install", "-S", "-o", "root",
                             "-g", "admin", "-m", "0644", str(source), str(SLOT)])
    if _live() != after:
        if result.returncode:
            raise ValueError("锁屏授权取消或写入失败，已保留原片备份。")
        raise ValueError("航拍写入后校验不符，请保留备份，停止继续修改。")
    _refresh(old)


def _copy(src, dst, expected):
    with src.open("rb") as f, dst.open("xb") as out:
        os.fchmod(out.fileno(), 0o600)
        shutil.copyfileobj(f, out, 1024 * 1024)
        out.flush()
        os.fsync(out.fileno())
    if _digest(dst) != expected:
        raise ValueError("锁屏文件复制后校验不符，未替换航拍。")


def apply(path: Path, backup_dir: Path) -> dict:
    path = Path(path).absolute()
    state, detail, before, after = _assess(path)
    if state == "same":
        return {"changed": False, "detail": detail}
    if state != "ready":
        raise ValueError(detail)
    folder = Path(backup_dir).absolute()
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    info = folder.lstat()
    if folder.resolve() != folder or info.st_uid != os.getuid() or info.st_mode & 0o022:
        raise ValueError("需要当前用户专有的本机备份目录。")
    receipt = {"slot": ASSET, "changed": True, "before": before, "after": after,
               "detail": "已安装并核对共享航拍。若仍是旧画面，请重选「红杉国家公园日出」。"}
    _copy(SLOT, folder / BEFORE, before)
    stage = folder / "lock-next.mov"
    _copy(path, stage, after)
    try:
        # Persist recovery intent before asking for authorization. If interrupted,
        # undo({}, backup_dir) can determine which file is actually installed.
        with (folder / JOURNAL).open("x", encoding="utf-8") as out:
            os.fchmod(out.fileno(), 0o600)
            json.dump(receipt, out, ensure_ascii=False)
            out.flush()
            os.fsync(out.fileno())
        if not _linked():
            raise ValueError(LINK)
        _write(stage, before, after)
    finally:
        stage.unlink(missing_ok=True)
    return receipt


def undo(receipt: dict, backup_dir: Path) -> str:
    if receipt.get("changed") is False:
        return "锁屏未更改。"
    folder = Path(backup_dir).absolute()
    if not receipt and not (folder / JOURNAL).exists():
        return "锁屏未写入。"
    data = _record(folder)
    if receipt and any(receipt.get(k) != data[k] for k in ("before", "after", "slot")):
        raise ValueError("恢复记录不匹配，已保留当前航拍。")
    live = _live()
    if live == data["before"]:
        return "锁屏已是导入前的版本。"
    if live != data["after"]:
        raise ValueError("共享航拍已被更新或另选，已保留当前文件。")
    _write(folder / BEFORE, data["after"], data["before"])
    return "已恢复并核对导入前的航拍文件。"
