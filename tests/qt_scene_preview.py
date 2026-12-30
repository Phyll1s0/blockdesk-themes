"""Optional Qt6 offscreen runtime smoke test for the real generated QML demo.

Requires PySide6-Essentials, not Plasma or SDDM. Pass the generated native
export directory. Never interacts with a logged-in host or greeter.
"""
import argparse
from pathlib import Path
import os
import sys
import tempfile
import json

p=argparse.ArgumentParser(description=__doc__)
p.add_argument("native",type=Path)
p.add_argument("--screenshot",type=Path)
args=p.parse_args()
os.environ.setdefault("QT_QPA_PLATFORM","offscreen")
os.environ.setdefault("QT_QUICK_BACKEND","software")
from PySide6.QtCore import QObject, QUrl, QEventLoop, QTimer, QPoint, Qt, qVersion, qInstallMessageHandler
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine, QQmlComponent
from PySide6.QtQuick import QQuickWindow
from PySide6.QtTest import QTest
warnings=[]
def handler(mode, context, message):
    warnings.append(message)
    print("Qt:",message,file=sys.stderr)
qInstallMessageHandler(handler)
with tempfile.TemporaryDirectory() as runtime:
    os.environ["XDG_RUNTIME_DIR"]=runtime
    app=QGuiApplication([])
    engine=QQmlApplicationEngine()
    engine.load(QUrl.fromLocalFile(str((args.native/"greeter-background/ui/Preview.qml").resolve())))
    assert len(engine.rootObjects())==1, warnings
    window=engine.rootObjects()[0]
    assert isinstance(window,QQuickWindow), type(window)
    surface=window.findChild(QObject,"sceneSurface")
    art=window.findChild(QObject,"sceneArt")
    motion=window.findChild(QObject,"motionSwitch")
    night=window.findChild(QObject,"nightSwitch")
    ticker=window.findChild(QObject,"sceneTicker")
    assert all(x is not None for x in (surface,art,motion,night,ticker))
    def wait(ms):
        loop=QEventLoop()
        QTimer.singleShot(ms,loop.quit)
        loop.exec()
    def image_ready():
        # Read resource URL and dimensions, and actually grab the frame.
        for _ in range(30):
            wait(80)
            if surface.property("imageReady"):
                break
        assert surface.property("imageReady"), "image not loaded"
        wait(150)
        frame=window.grabWindow()
        assert frame.width()>0 and frame.height()>0 and not frame.isNull()
        return frame
    dark=image_ready()
    assert surface.property("effectiveNight")
    assert art.property("source").toLocalFile().endswith("night.png")
    assert not ticker.property("running")
    night.setProperty("checked",False)
    light=image_ready()
    assert not surface.property("effectiveNight")
    assert art.property("source").toLocalFile().endswith("day.png")
    assert light.pixelColor(80,80)!=dark.pixelColor(80,80), "day/night frame did not change"
    motion.setProperty("checked",True)
    wait(180)
    assert ticker.property("running")
    phase=surface.property("phase")
    wait(300)
    assert surface.property("phase")!=phase
    window.hide()
    wait(150)
    assert not ticker.property("running"), "motion was not paused while hidden"
    window.show()
    motion.setProperty("checked",False)
    night.setProperty("checked",True)
    final=image_ready()
    assert not ticker.property("running")
    assert not surface.property("hotspotsEnabled"), "greeter lab must never enable hotspot input"
    # Test actual four local-clock frame sources and transition in the shared native renderer.
    clock=window.findChild(QObject,"clockSwitch")
    assert clock is not None
    clock.setProperty("checked",True)
    motion.setProperty("checked",True)
    phase_frames=[]
    for minute,name in ((400,"dawn"),(520,"day"),(1080,"dusk"),(1230,"night")):
        surface.setProperty("previewMinute",minute)
        assert surface.property("phaseName")==name
        frame=image_ready()
        wait(800)
        assert art.property("source").toLocalFile().endswith(name+".png")
        assert art.property("opacity")>.99
        phase_frames.append(window.grabWindow().pixelColor(80,80).name())
    assert len(set(phase_frames))>=3,phase_frames
    motion.setProperty("checked",False)
    surface.setProperty("previewMinute",0)
    assert surface.property("phaseName")=="night"
    assert art.property("opacity")==1.0
    clock.setProperty("checked",False)
    window.close()
    # Shared desktop renderer, independent of KDE: validate actual local
    # hit-testing in a synthetic window, plus non-hotspot click behavior.
    ui=args.native/"plasma/contents/ui"
    test_component=QQmlComponent(engine)
    test_component.setData(b"""import QtQuick 2.15
import QtQuick.Window 2.15
Window {
    width: 800; height: 450; visible: true
    SceneSurface { anchors.fill: parent; night: true; hotspotsEnabled: true }
}
""",QUrl.fromLocalFile(str((ui/"Harness.qml").resolve())))
    desktop=test_component.create()
    assert isinstance(desktop,QQuickWindow), [e.toString() for e in test_component.errors()]
    desktop_surface=desktop.findChild(QObject,"sceneSurface")
    desktop_art=desktop.findChild(QObject,"sceneArt")
    events=[]
    desktop_surface.actionPreview.connect(events.append)
    for _ in range(30):
        wait(80)
        if desktop_surface.property("imageReady"):
            break
    assert desktop_surface.property("imageReady")
    zones=json.loads((args.native/"plasma/contents/scene-data.json").read_text())["hotspots"]
    lightzone=next(z for z in zones if z["action"]=="light")
    x,y,w,h=lightzone["rect"]
    pw,ph=desktop_art.property("paintedWidth"),desktop_art.property("paintedHeight")
    point=QPoint(round((desktop.width()-pw)/2+(x+w/2)*pw),round((desktop.height()-ph)/2+(y+h/2)*ph))
    QTest.mouseClick(desktop,Qt.LeftButton,Qt.NoModifier,point)
    wait(200)
    assert events==["light"],events
    assert not desktop_surface.property("effectiveNight")
    QTest.mouseClick(desktop,Qt.LeftButton,Qt.NoModifier,QPoint(1,1))
    assert events==["light"], "blank desktop click activated a hotspot"
    desktop.close()
    assert not warnings, warnings
    if args.screenshot:
        assert not args.screenshot.exists()
        assert final.save(str(args.screenshot),"JPEG",90)
    print("PASS Qt",qVersion(),"offscreen native QML scene",final.width(),final.height(),
          "day/night frame change, opt-in motion, hidden pause, login lab no hotspots, local desktop light hotspot")
