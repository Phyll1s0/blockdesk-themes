"""Fixed Finder artwork. The pack provides only static PNGs, never a process or a command.

The session helper is disposable and separate from Finder and the installed
0.4 companion. No Finder settings, login items, or app bundles are rewritten.
"""
import ctypes
import hashlib
import json
import os
import plistlib
import re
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
ART = {"image": "background.png", "dark": "background-dark.png"}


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
    runtime = ROOT / "active.txt"
    files = {k: ROOT / filename for k, filename in ART.items()}
    _assert(not any(f.is_symlink() for f in (*files.values(), exe, runtime)), "发现不受支持的链接")
    state = {"image": None, "running": bool(host_ids),
             "host": _sha(_data(exe)) if exe.exists() else None,
             "legacy": _legacy() if old_ids else None}
    for key, path in files.items():
        if path.exists():
            state[key] = _sha(_png(path))
    if host_ids:
        record = _data(runtime, 256).decode("ascii").split()
        hashes = [state[k] for k in ART if k in state]
        _assert(record == [str(host_ids[0]), *hashes, "1"], "访达背景已手动更改或隐藏，请先退出访达街景")
    return state


def _artwork(path):
    # Unpacking has already required an exact match with the manifest inventory.
    art = {"image": _png(path)}
    dark = path.with_name("window-dark.png")
    if dark.exists() or dark.is_symlink():
        art["dark"] = _png(dark)
    return art


def _managed(state, skip=None):
    """Require the latest active Finder transaction and its independent adapter record."""
    history = SUPPORT / "Packs/transactions"
    error = "原访达组件与最近一次受管导入不一致，保留现状"
    _assert(history.is_dir() and not history.is_symlink() and not history.parent.is_symlink(), error)
    latest = None
    for folder in history.iterdir():
        if folder == skip or not re.fullmatch(r"\d{8}-\d{6}-[0-9a-f]{10}", folder.name):
            continue
        _assert(not folder.is_symlink(), error)
        record = folder / "receipt.json"
        if not record.exists():
            continue
        transaction = json.loads(_data(record, 1024 * 1024))
        _assert(isinstance(transaction, dict) and isinstance(transaction.get("steps"), list), error)
        for step in transaction["steps"]:
            _assert(isinstance(step, dict), error)
            if step.get("key") != "finder" or step.get("undone") or not step.get("changed", True):
                continue
            if "receipt" not in step and transaction.get("state") == "applying":
                continue
            order = transaction.get("created_ns", folder.stat().st_mtime_ns)
            _assert(type(order) is int, error)
            if latest is None or latest[0] < order:
                latest = order, folder, transaction.get("state"), step.get("receipt")
    _assert(latest and latest[2] == "installed" and isinstance(latest[3], dict), error)
    _, folder, _, receipt = latest
    backup = folder / "finder/finder-backup"
    _assert(not backup.parent.is_symlink() and not backup.is_symlink(), error)
    _assert(json.loads(_data(backup / "receipt.json", 8192)) == receipt, error)
    after = receipt.get("after")
    _assert(isinstance(after, dict) and after.get("host") and
            state in (after, dict(after, running=False)), error)


def _verified_host(path, expected):
    data = _data(path)
    _assert(_sha(data) == expected, "访达辅助程序摘要不符")
    result = subprocess.run(["/usr/bin/codesign", "--verify", "--strict", str(path)],
                            capture_output=True, timeout=6)
    _assert(result.returncode == 0, "访达辅助程序未通过签名检查")
    return data


def plan(path: Path) -> dict:
    if sys.platform != "darwin":
        return {"status": "blocked", "detail": "访达背景仅适用于 macOS"}
    try:
        hashes = {key: _sha(data) for key, data in _artwork(path).items()}
        now = _live()
        upgrade = now["host"] and BUNDLED.is_file() and now["host"] != _sha(_data(BUNDLED))
        if upgrade:
            _managed(now)
            _verified_host(ROOT / BINARY, now["host"])
        elif now["running"] and all(now.get(k) == hashes.get(k) for k in ART):
            return {"status": "same", "detail": "访达街景正使用相同背景，随系统外观切换"}
        if not BUNDLED.is_file():
            _assert(SOURCE.is_file() and subprocess.run(["/usr/bin/xcode-select", "-p"],
                    capture_output=True, timeout=4).returncode == 0, "需要访达辅助程序或 Xcode 命令行工具")
        pause = "将更新访达背景组件，" if upgrade else ("将暂停旧版访达街景，" if now["legacy"] else "")
        mode = "在浅色和深色背景间切换" if "dark" in hashes else "自动调整色调和透明度"
        return {"status": "ready", "detail": pause + "本次登录期间随系统外观" + mode + "，不改访达和登录项"}
    except (OSError, ValueError, subprocess.SubprocessError, plistlib.InvalidFileException) as exc:
        return {"status": "blocked", "detail": "无法确认访达背景状态：" + str(exc)}


def _prepare(path, hashes):
    # This comes from the trusted importer only. The archive cannot supply code.
    with tempfile.TemporaryDirectory(dir=ROOT) as tmp:
        exe = Path(tmp) / BINARY
        if BUNDLED.is_file():
            _write(exe, _data(BUNDLED), 0o700)
        else:
            subprocess.run(["/usr/bin/swiftc", "-swift-version", "5", "-O", str(SOURCE),
                            "-o", str(exe)], check=True, capture_output=True, timeout=120)
        args = [str(exe), "--check", str(path)]
        if "dark" in hashes:
            args.append(str(path.with_name("window-dark.png")))
        check = subprocess.run(args, capture_output=True, timeout=30)
        _assert(check.returncode == 0 and check.stdout.decode().split() == list(hashes.values()),
                "访达无法解码背景")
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


def _checked_images(folder, state):
    result = {}
    for key, filename in ART.items():
        if state.get(key):
            data = _png(folder / filename)
            _assert(_sha(data) == state[key], "访达背景校验失败")
            result[key] = data
    return result


def _set_images(art):
    for key, filename in ART.items():
        if key in art:
            _write(ROOT / filename, art[key])
        else:
            (ROOT / filename).unlink(missing_ok=True)


def _restore(before, backup):
    exe = ROOT / BINARY
    art = _checked_images(backup, before)
    previous = None
    if before["host"] and (not exe.exists() or _sha(_data(exe)) != before["host"]):
        # Do not execute backup bytes unless the prior transaction, both digests
        # and the code signature agree. Check them before stopping any helper.
        _managed(before, skip=backup.parent.parent)
        previous = _verified_host(backup / "previous-host", before["host"])
    if before["legacy"]:
        _assert(_legacy() == before["legacy"], "原访达街景已更改，保留当前设置")
    _stop(exe)
    _set_images(art)
    (ROOT / "active.txt").unlink(missing_ok=True)
    if not before["host"]:
        exe.unlink(missing_ok=True)
    elif previous:
        _write(exe, previous, 0o700)
        _verified_host(exe, before["host"])
    if before["running"]:
        _assert(_sha(_data(exe)) == before["host"], "访达辅助程序已改变")
        _launch()
    elif before["legacy"] and not _pids(LEGACY):
        _launch(legacy=True)


def apply(path: Path, backup_dir: Path) -> dict:
    check = plan(path)
    if check["status"] == "same":
        return {"changed": False, "detail": check["detail"]}
    _assert(check["status"] == "ready", check["detail"])
    art = _artwork(path)
    hashes = {key: _sha(data) for key, data in art.items()}
    before = _live()
    ROOT.mkdir(mode=0o700, parents=True, exist_ok=True)
    binary = _prepare(path, hashes)
    host = _sha(binary)
    exe = ROOT / BINARY
    previous = None
    if before["host"] not in (None, host):
        _assert(BUNDLED.is_file() and host == _sha(_data(BUNDLED)), "请使用正式打包的访达组件升级")
        _managed(before)
        previous = _verified_host(exe, before["host"])
    backup = Path(backup_dir) / "finder-backup"
    backup.mkdir(mode=0o700, parents=True, exist_ok=False)
    for key, data in _checked_images(ROOT, before).items():
        _write(backup / ART[key], data)
    if previous:
        _write(backup / "previous-host", previous)
    after = {"running": True, **hashes, "legacy": None, "host": host}
    receipt = {"changed": True, "before": before, "after": after,
               "detail": "已启动随系统外观切换的访达背景，未更改登录项"}
    _write(backup / "receipt.json", json.dumps(receipt).encode())
    _assert(_live() == before, "访达背景已变动，请重新检查")
    if before["running"] or before["legacy"]:
        _stop(LEGACY if before["legacy"] else exe)
    try:
        if before["host"] != host:
            _write(exe, binary, 0o700)
        _set_images(art)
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
                   and all(now.get(k) in (before.get(k), after.get(k)) for k in (*ART, "host")))
    if now != after and not interrupted:
        return "已跳过访达，保留后来更改的背景或运行状态"
    _restore(before, backup)
    _assert(_live() == before, "访达原有背景未能通过验证")
    return "已恢复访达原有背景和运行状态"
