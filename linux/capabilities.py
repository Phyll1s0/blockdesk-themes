"""Read-only capability hints; never probe credentials or change the session."""
import os
from pathlib import Path
import shutil
import sys


def discover(environ=None, which=None, display_manager=None):
    if environ is None:
        environ = os.environ
    if which is None:
        which = shutil.which
    desktop = environ.get("XDG_CURRENT_DESKTOP", "").lower().split(":")
    session = environ.get("XDG_SESSION_TYPE", "").lower()
    session = session if session in ("x11", "wayland", "tty") else "unknown"
    family = next((name for name in ("kde", "gnome", "hyprland", "sway") if name in desktop), "unknown")
    if display_manager is None:
        # The service link suggests a configured manager, not a running process.
        service = Path("/etc/systemd/system/display-manager.service")
        try:
            name = service.resolve().name if service.is_symlink() else ""
        except (OSError, RuntimeError):
            name = ""
        display_manager = next((manager for manager in ("sddm", "gdm", "gdm3", "lightdm")
                                if manager+".service" == name), "unknown")
    if display_manager not in ("sddm", "gdm", "gdm3", "lightdm"):
        display_manager = "unknown"
    try:
        import PIL
        image_tools = True
    except ImportError:
        image_tools = False
    bus = bool(environ.get("DBUS_SESSION_BUS_ADDRESS"))
    rows = [
        dict(id="pack", status="available", scope="local", detail="打包、校验、解包、离线热点预览"),
        dict(id="palette", status="available" if image_tools else "blocked", scope="local",
             detail="双配色提取/编辑预览" if image_tools else "需要系统 Python 的 Pillow"),
        dict(id="chrome-export", status="available", scope="export", detail="仅生成本地扩展文件，需浏览器手动加载"),
        dict(id="kitty-export", status="available", scope="export", app_detected=bool(which("kitty")),
             detail="兼容声明式颜色块；apps plan/apply/undo 或纯主题导出"),
        dict(id="vscode-export", status="available", scope="export", app_detected=bool(which("code") or which("codium")),
             detail="apps plan/apply/undo 修改公开颜色字段，或纯主题导出"),
        dict(id="gnome-wallpaper", status="probe-required" if family == "gnome" and bus else "blocked", scope="user",
             detail="需有效 GNOME 会话、schema、持久 GSettings 与可写键；plan 才会检查具体导入"),
        dict(id="world-clock", status="available" if image_tools else "blocked", scope="local",
             detail="本地四阶段场景素材及终端/菜单色板; Qt preview 可选"),
        dict(id="nested-wayland-world", status="probe-required" if all(which(x) for x in ("sway","swaymsg","swaybar","swaybg","foot","wofi","grim")) else "blocked", scope="nested-session",
             detail="world run 独立 Sway 会话需核验 Wayland IPC；不触碰实际登录、TTY 或宿主桌面"),
        dict(id="plasma-wallpaper", status="experimental-export", scope="user-shell",
             detail="固定 QML 墙纸包导出；需实机手动安装/选择及验证 Plasma 6"),
        dict(id="app-adapter-registry", status="available", scope="user",
             detail="apps discover/inspect/draft-adapter/plan/apply/verify/undo；检测不等于运行时兼容"),
        dict(id="app-theme-exports", status="available", scope="export",
             detail="明暗十种主题格式；不自动激活"),
        dict(id="freedesktop-icon-theme", status="available", scope="export",
             detail="原生标准图标与显式选中的 app icon 名映射；未选项继承指定父主题，不改启动项"),
        dict(id="plasma-panel-theme", status="experimental-export", scope="user-shell",
             detail="KColorScheme 颜色文件可导出；Plasma Style/面板布局尚未自动管理"),
        dict(id="layer-shell-renderer", status="planned", scope="user-shell",
             detail="需真实 Wayland registry 中相应协议；当前只检测会话提示，不声称支持"),
        dict(id="lock", status="blocked", scope="security-boundary", detail="暂不改变锁屏或认证"),
        dict(id="sddm-background-lab", status="test-mode-only" if which("sddm-greeter-qt6") else "experimental-export", scope="local",
             detail="apps sddm-lab 仅通过真实 Qt6 greeter 的隔离 test-mode 验证背景，不操作认证"),
        dict(id="greeter", status="blocked", scope="administrator", detail="本版仅登录视觉测试台/背景素材，不部署真实 greeter"),
    ]
    return dict(desktop=family, session=session, configured_display_manager_hint=display_manager,
                session_bus_hint=bus, linux=sys.platform.startswith("linux"), capabilities=rows,
                message="只读能力提示；不保证桌面协议、版本或当前登录管理器已实际验证。")
