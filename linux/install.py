"""Opt-in source checkout launcher; no root, no application copies or package manager."""
import argparse
import os
from pathlib import Path
import sys

SOURCE = Path(__file__).resolve().with_name("scenepack")


def action(target, source, dry_run=False, remove=False):
    if target.parent.resolve() != target.parent:
        raise ValueError("启动器目录包含符号链接，已保留。")
    exists = os.path.lexists(target)
    ours = target.is_symlink() and target.readlink() == source
    if exists and not ours:
        raise ValueError(f"已存在其他启动器，未覆盖：{target}")
    if remove:
        if not ours:
            print("没有登记的启动器。")
        elif dry_run:
            print(f"将移除启动器链接：{target}")
        else:
            target.unlink()
            print(f"已移除启动器链接：{target}")
    elif ours:
        print(f"启动器已就位：{target}")
    elif dry_run:
        print(f"将创建启动器链接：{target} → {source}")
    else:
        target.parent.mkdir(mode=0o755, parents=True, exist_ok=True)
        target.symlink_to(source)
        print(f"已安装：{target}\n源码目录必须保留。使用 {target} --help。")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--dry-run", action="store_true")
    p.add_argument("--remove", action="store_true", help="仅移除本次安装的启动器；先还原主题")
    args = p.parse_args()
    try:
        if os.geteuid() == 0 or os.getuid() != os.geteuid():
            raise ValueError("请使用当前普通用户，不要运行 sudo。")
        action(Path.home() / ".local/bin/scenepack", SOURCE, args.dry_run, args.remove)
    except (OSError, ValueError) as exc:
        print(str(exc), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
