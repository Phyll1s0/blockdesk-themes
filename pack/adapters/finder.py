"""Fixed Finder artwork. The pack provides one PNG, never a process or a command.

The session helper is disposable and separate from Finder and the installed
0.4 companion. No Finder settings, login items, or app bundles are rewritten.
"""
import ctypes
import hashlib
import json
import os
import plistlib
import signal
import struct
import subprocess
import sys
import tempfile
import time
from pathlib import Path

SUPPORT = Path.home() / "Library/Application Support/Blockdesk Workshop"
ROOT = SUPPORT / "PackFinder"
BINARY = "BlockdeskPaper"
BUNDLED = Path(__file__).with_name("finder-host")
SOURCE = Path(__file__).with_name("finder.swift")
OLD = Path("/Applications/访达街景.app/Contents")
LEGACY = OLD / "MacOS/Street"
MOTIFS = {"Desk": "Panorama", "Original": "Desk", "Courier": "Courier", "Street": "Street"}
MAX_PNG = 24 * 1024 * 1024


def _assert(ok, message):
    if not ok:
        raise ValueError(message)


def _data(file, limit=MAX_PNG):
    _assert(not file.is_symlink() and file.is_file() and file.stat().st_size <= limit,
            "访达组件文件缺失、已被链接或超出大小限制")
    return file.read_bytes()


def _sha(data):
    return hashlib.sha256(data).hexdigest()


def _png(path):
    data = _data(Path(path))
    _assert(len(data) >= 45 and data.startswith(b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR"),
            "访达背景需要静态 PNG")
    w, h = struct.unpack(">II", data[16:24])
    _assert(0 < w <= 8192 and 0 < h <= 8192 and w * h <= 16777216, "访达背景尺寸超出限制")
    return data


def _write(path, data, mode=0o600):
    _assert(not path.is_symlink(), "访达组件拒绝写入链接")
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as f:
        tmp = Path(f.name)
        try:
            f.write(data)
            f.flush()
            os.fchmod(f.fileno(), mode)
            os.fsync(f.fileno())
            os.replace(tmp, path)
        finally:
            tmp.unlink(missing_ok=True)


def _pids(exe):
    # Limit by user and name, then check the kernel's absolute executable path.
    p = subprocess.run(["/usr/bin/pgrep", "-U", str(os.getuid()), "-x", exe.name],
                       capture_output=True, timeout=4)
    _assert(p.returncode in (0, 1), "无法检查访达背景进程")
    proc = ctypes.CDLL("/usr/lib/libproc.dylib")
    buf = ctypes.create_string_buffer(4096)
    ids = []
    for number in p.stdout.split():
        pid = int(number)
        if proc.proc_pidpath(pid, buf, len(buf)) > 0 and Path(os.fsdecode(buf.value)) == exe:
            ids.append(pid)
    _assert(len(ids) <= 1, "发现重复运行的访达背景组件，请退出重复的实例")
    return ids


def _legacy():
    info = plistlib.loads(_data(OLD / "Info.plist", 65536))
    _assert(info.get("CFBundleIdentifier") == "studio.blockdesk.finderpaper" and
            info.get("CFBundleExecutable") == "Street" and
            info.get("CFBundleShortVersionString") == "0.4", "请先手动退出其他版本的访达街景")
    subprocess.run(["/usr/bin/codesign", "--verify", "--strict", str(OLD.parent)],
                   capture_output=True, check=True, timeout=6)
    result = subprocess.run(["/usr/bin/defaults", "read", "studio.blockdesk.finderpaper", "Motif"],
                            capture_output=True, timeout=4)
    motif = result.stdout.decode().strip() if result.returncode == 0 else "Desk"
    _assert(motif in MOTIFS, "不能确认原访达背景")
    return {"host": _sha(_data(LEGACY)), "motif": motif,
            "image": _sha(_png(OLD / "Resources" / (MOTIFS[motif] + ".png")))}


def _live():
    _assert(not SUPPORT.is_symlink() and not ROOT.is_symlink(), "访达组件目录不能是链接")
    if ROOT.exists():
        info = ROOT.stat()
        _assert(ROOT.is_dir() and info.st_uid == os.getuid() and not info.st_mode & 0o022,
                "需要专用的访达背景目录")
    exe = ROOT / BINARY
    host_ids, old_ids = _pids(exe), _pids(LEGACY)
    _assert(not (host_ids and old_ids), "两个访达背景组件均在运行，请先退出一个")
    asset, runtime = ROOT / "background.png", ROOT / "active.txt"
    digest = _sha(_png(asset)) if asset.exists() else None
    _assert(not any(f.is_symlink() for f in (asset, exe, runtime)), "发现不受支持的链接")
    if host_ids:
        record = _data(runtime, 256).decode("ascii").split()
        _assert(record == [str(host_ids[0]), digest, "1"], "访达背景已手动更改或隐藏，请先退出访达街景")
    return {"image": digest, "running": bool(host_ids),
            "host": _sha(_data(exe)) if exe.exists() else None,
            "legacy": _legacy() if old_ids else None}


def plan(path: Path) -> dict:
    if sys.platform != "darwin":
        return {"status": "blocked", "detail": "访达背景仅适用于 macOS"}
    try:
        digest = _sha(_png(path))
        now = _live()
        active = now["image"] if now["running"] else (now["legacy"] or {}).get("image")
        if active == digest:
            return {"status": "same", "detail": "访达街景正在使用同一张背景"}
        if not BUNDLED.is_file():
            _assert(SOURCE.is_file() and subprocess.run(["/usr/bin/xcode-select", "-p"],
                    capture_output=True, timeout=4).returncode == 0, "需要访达辅助程序或 Xcode 命令行工具")
        pause = "将暂停旧版访达街景，" if now["legacy"] else ""
        return {"status": "ready", "detail": pause + "本次登录期间使用窗口固定背景，不改访达和登录项"}
    except (OSError, ValueError, subprocess.SubprocessError, plistlib.InvalidFileException) as exc:
        return {"status": "blocked", "detail": "无法确认访达背景状态：" + str(exc)}


def _prepare(path, digest):
    # This comes from the trusted importer only. The archive cannot supply code.
    with tempfile.TemporaryDirectory(dir=ROOT) as tmp:
        exe = Path(tmp) / BINARY
        if BUNDLED.is_file():
            _write(exe, _data(BUNDLED), 0o700)
        else:
            subprocess.run(["/usr/bin/swiftc", "-swift-version", "5", "-O", str(SOURCE),
                            "-o", str(exe)], check=True, capture_output=True, timeout=120)
        check = subprocess.run([str(exe), "--check", str(path)], capture_output=True, timeout=15)
        _assert(check.returncode == 0 and check.stdout.decode().strip() == digest, "访达无法解码这张背景")
        return _data(exe)


def _stop(exe):
    for pid in _pids(exe):
        os.kill(pid, signal.SIGTERM)
        for _ in range(45):
            if pid not in _pids(exe):
                break
            time.sleep(0.08)
        else:
            raise RuntimeError("访达背景组件未正常退出")


def _launch(legacy=False):
    exe = LEGACY if legacy else ROOT / BINARY
    args = [str(exe)] if legacy else [str(exe), "--attach"]
    p = subprocess.Popen(args, start_new_session=True, stdin=subprocess.DEVNULL,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    for _ in range(70):
        time.sleep(0.08)
        if p.poll() is not None:
            break
        if legacy:
            if p.pid in _pids(exe):
                return
        else:
            status = ROOT / "active.txt"
            if status.exists() and _data(status, 256).startswith(str(p.pid).encode() + b" "):
                return
    if p.poll() is None:
        p.terminate()
        p.wait(timeout=4)
    raise RuntimeError("访达街景启动失败")


def _restore(before, backup):
    image, exe = ROOT / "background.png", ROOT / BINARY
    if before["image"]:
        data = _png(backup / "background.png")
        _assert(_sha(data) == before["image"], "访达背景备份校验失败")
    if before["legacy"]:
        _assert(_legacy() == before["legacy"], "原访达街景已更改，保留当前设置")
    _stop(exe)
    if before["image"]:
        _write(image, data)
    else:
        image.unlink(missing_ok=True)
    (ROOT / "active.txt").unlink(missing_ok=True)
    if not before["host"]:
        exe.unlink(missing_ok=True)
    if before["running"]:
        _launch()
    elif before["legacy"] and not _pids(LEGACY):
        _launch(legacy=True)


def apply(path: Path, backup_dir: Path) -> dict:
    check = plan(path)
    if check["status"] == "same":
        return {"changed": False, "detail": check["detail"]}
    _assert(check["status"] == "ready", check["detail"])
    data = _png(path)
    digest = _sha(data)
    before = _live()
    ROOT.mkdir(mode=0o700, parents=True, exist_ok=True)
    binary = _prepare(path, digest)
    host = _sha(binary)
    _assert(before["host"] in (None, host), "访达辅助程序版本已变动，请先撤销原主题")
    backup = Path(backup_dir) / "finder-backup"
    backup.mkdir(mode=0o700, parents=True, exist_ok=False)
    if before["image"]:
        old = _png(ROOT / "background.png")
        _assert(_sha(old) == before["image"], "原背景已改变")
        _write(backup / "background.png", old)
    after = {"running": True, "image": digest, "legacy": None, "host": host}
    receipt = {"changed": True, "before": before, "after": after,
               "detail": "已启动本次登录期间的访达固定背景，未更改登录项"}
    _write(backup / "receipt.json", json.dumps(receipt).encode())
    _assert(_live() == before, "访达背景已变动，请重新检查")
    exe = ROOT / BINARY
    if before["running"] or before["legacy"]:
        _stop(LEGACY if before["legacy"] else exe)
    try:
        if not before["host"]:
            _write(exe, binary, 0o700)
        _write(ROOT / "background.png", data)
        _launch()
        _assert(_live() == after, "访达背景启动后校验失败")
    except Exception:
        _restore(before, backup)
        raise
    return receipt


def undo(receipt: dict, backup_dir: Path) -> str:
    if receipt.get("changed") is False:
        return "访达背景没有变化"
    backup = Path(backup_dir) / "finder-backup"
    record = backup / "receipt.json"
    if not receipt and not record.exists():
        return "未写入访达背景"
    _assert(not backup.is_symlink(), "访达恢复目录不可使用链接")
    local = json.loads(_data(record, 8192))
    _assert(not receipt or all(receipt.get(k) == local[k] for k in ("before", "after")),
            "访达恢复记录不匹配")
    before, after = local["before"], local["after"]
    try:
        now = _live()
    except (ValueError, OSError, subprocess.SubprocessError, plistlib.InvalidFileException):
        return "已跳过访达，当前背景或组件已改变"
    if now == before:
        return "访达已处于导入前的状态"
    # The helper ends on logout. If only that process disappeared, undo the
    # matching files without reviving a helper from a previous session.
    if receipt and not now["legacy"] and now == dict(after, running=False):
        inactive = dict(before, running=False, legacy=None)
        _restore(inactive, backup)
        _assert(_live() == inactive, "访达背景文件未能通过恢复验证")
        return "已恢复访达背景文件，组件保持退出"
    # An empty receipt means the caller did not reach the commit. Swapping
    # artwork may have stopped the previous helper before starting this one.
    interrupted = (not receipt and not now["running"] and not now["legacy"]
                   and all(now[k] in (before[k], after[k]) for k in ("image", "host")))
    if now != after and not interrupted:
        return "已跳过访达，保留后来更改的背景或运行状态"
    _restore(before, backup)
    _assert(_live() == before, "访达原有背景未能通过验证")
    return "已恢复访达原有背景和运行状态"
