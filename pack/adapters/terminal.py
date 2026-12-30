"""Apple Terminal adapter. Only artwork and three RGB values come from a pack."""
import json
import re
import subprocess
import sys
from pathlib import Path

_DEFAULT = {"fg": "#E0E8F4", "bg": "#090E1A", "cursor": "#8FCAFF"}


def _art(path: Path, options: dict):
    if not isinstance(options, dict) or options.keys() - _DEFAULT.keys():
        raise ValueError("终端仅接受 fg、bg 和 cursor 三种颜色。")
    colors = [options.get(k, v) for k, v in _DEFAULT.items()]
    if not all(isinstance(c, str) and re.fullmatch("#[a-fA-F0-9]{6}", c) for c in colors):
        raise ValueError("终端颜色应写成 #RRGGBB。")
    return [str(Path(path).absolute()), *colors]


def _run(action, *args):
    if sys.platform != "darwin":
        raise ValueError("终端配置需要 macOS。")
    here = Path(__file__).resolve().parent
    helper = here / "terminal-helper"
    cmd = [str(helper)] if helper.is_file() else ["/usr/bin/swift", str(here / "terminal.swift")]
    try:
        out = subprocess.run([*cmd, action, *args], stdin=subprocess.DEVNULL,
                             capture_output=True, encoding="utf-8", timeout=90)
        answer = json.loads(out.stdout)
    except (OSError, subprocess.SubprocessError, ValueError) as exc:
        raise ValueError("未能运行终端适配器。请检查工具安装和 Swift 支持。") from exc
    if out.returncode or answer["status"] == "blocked":
        raise ValueError(answer["detail"])
    return answer


def plan(path: Path, options: dict) -> dict:
    try:
        return _run("plan", *_art(path, options))
    except ValueError as exc:
        return {"status": "blocked", "detail": str(exc)}


def apply(path: Path, options: dict, backup_dir: Path) -> dict:
    import lifecycle
    from archive import digest
    # Restrict reuse to checked journals which actually own a profile with
    # identical artwork. Swift checks current settings before selecting one.
    image=digest(path)
    entries=[(folder,step) for folder,step in lifecycle._journals(exclude=backup_dir.parent)
             if step['key']=='terminal' and step.get('artwork')==image
             and not step.get('receipt',{}).get('reused')]
    candidates=lifecycle.terminal_records(entries[:24])
    return _run("apply", *_art(path, options), str(Path(backup_dir).absolute()), *candidates)


def undo(receipt: dict, backup_dir: Path) -> str:
    if receipt.get("changed") is False or receipt.get("status") == "same":
        return "终端原本就在使用此样式，未修改。"
    # Empty receipt supports recovery after a crash, using the private journal.
    if not receipt and not (Path(backup_dir) / "terminal" / "Restore.plist").exists():
        return "终端配置尚未写入。"
    token = receipt.get("token", "")
    if not isinstance(token, str):
        raise ValueError("终端恢复凭据无效。")
    return _run("undo", str(Path(backup_dir).absolute()), token)["detail"]
