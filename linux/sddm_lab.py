"""Exercise the shared scene renderer in SDDM's documented test mode only.

No login controls, SDDM system settings, root, socket, service, or installer.
The temporary test theme is deliberately not part of the portable export.
"""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

import native_export

METADATA = """[SddmGreeterTheme]
Name=ScenePack background laboratory
Description=Disposable test-mode renderer; no authentication UI
Author=ScenePack
License=MIT
Type=sddm-theme
Version=1.0
MainScript=Main.qml
QtVersion=6
Theme-Id=scenepack-disposable-lab
"""
MAIN = """import QtQuick
import "ui"
Rectangle {
    width: 1280; height: 720; color: "#172331"
    SceneSurface {
        id: surface
        anchors.fill: parent
        night: true
        motionEnabled: true
        hotspotsEnabled: false
        quality: 0
        onImageReadyChanged: if (imageReady) console.log("SCENEPACK_SDDM_LAB_READY")
    }
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 36
        width: Math.min(parent.width - 24, label.implicitWidth + 48); height: 46
        radius: 12; color: "#d9172331"
        Text {
            id: label; anchors.centerIn: parent
            text: "ScenePack · TEST MODE ONLY · No login"
            color: "#ffffff"; font.pixelSize: 16
        }
    }
    Timer {
        interval: 400; running: true; repeat: true
        onTriggered: {
            if (surface.imageReady && surface.phase > 0) {
                console.log("SCENEPACK_SDDM_LAB_ANIMATING")
                stop()
            }
        }
    }
}
"""


def smoke(scene, binary=None):
    if os.geteuid() == 0:
        raise ValueError("Do not run the lab as root.")
    chosen = binary or shutil.which("sddm-greeter-qt6")
    if not chosen:
        raise ValueError("SDDM Qt6 greeter not found. Pass --binary with your independently verified SDDM executable.")
    binary = Path(chosen).absolute()
    if not binary.is_file() or not os.access(binary, os.X_OK):
        raise ValueError("Greeter binary is not executable.")
    with tempfile.TemporaryDirectory(prefix="scenepack-sddm-lab-") as tmp:
        root = Path(tmp)
        native_export.export(scene, root/"native")
        theme = root/"native"/"greeter-background"
        (theme/"metadata.desktop").write_text(METADATA, encoding="utf-8")
        (theme/"Main.qml").write_text(MAIN, encoding="utf-8")
        env = {"PATH": os.defpath, "LANG": "C.UTF-8", "QT_QPA_PLATFORM": "offscreen",
               "QT_QUICK_BACKEND": "software", "HOME": str(root/"home")}
        for key in ("RUNTIME_DIR", "CONFIG_HOME", "DATA_HOME", "CACHE_HOME", "STATE_HOME"):
            folder = root/key.lower()
            folder.mkdir(mode=0o700)
            env["XDG_"+key] = str(folder)
        Path(env["HOME"]).mkdir(mode=0o700)
        # Fixed test-mode arguments, never a real greeter/session or auth channel.
        proc = subprocess.Popen([str(binary), "--test-mode", "--theme", str(theme)],
                                cwd=str(root), env=env, stdin=subprocess.DEVNULL,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        try:
            out, _ = proc.communicate(timeout=6)
        except subprocess.TimeoutExpired:
            proc.terminate()
            try:
                out, _ = proc.communicate(timeout=2)
            except subprocess.TimeoutExpired:
                proc.kill()
                out, _ = proc.communicate(timeout=2)
        ready = b"SCENEPACK_SDDM_LAB_READY" in out
        animated = b"SCENEPACK_SDDM_LAB_ANIMATING" in out
        if not (ready and animated):
            # Only ephemeral, trusted-theme diagnostics printed on error.
            last = out.decode("utf-8", "replace").replace(str(root), "<lab>")[-1600:]
            raise ValueError("SDDM offscreen test did not prove the image/animation loaded: " + last)
    return {"format": "scene.sddm-lab/1", "status": "passed", "image_ready": ready,
            "animation_advanced": animated, "mode": "offscreen --test-mode",
            "message": "Actual Qt6 SDDM greeter test process loaded a disposable no-auth background. No production login configuration was changed."}
