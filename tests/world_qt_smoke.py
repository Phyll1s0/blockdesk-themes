"""Actual Qt Widgets offscreen render and clock animation; no compositor claims."""
import argparse
from datetime import datetime,timezone
import os
from pathlib import Path
import sys
import tempfile
os.environ.setdefault("QT_QPA_PLATFORM","offscreen")
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"pack")); sys.path.insert(0,str(ROOT/"linux"))
from PySide6.QtWidgets import QApplication
from PySide6.QtTest import QTest
import world_scene as scene
from world_preview import Preview

def main():
    p=argparse.ArgumentParser(); p.add_argument("--shots",type=Path); args=p.parse_args()
    app=QApplication([])
    with tempfile.TemporaryDirectory() as folder:
        root=Path(folder)/"assets"; scene.materialize(root)
        now=[datetime(2027,1,1,8,30,tzinfo=timezone.utc)]
        ui=Preview(root,now_provider=lambda:now[0]); ui.show(); QTest.qWait(760)
        assert ui.last["mode"]=="auto" and ui.last["phase"]=="day"
        assert ui.art.amount>=.99
        ui.buttons["night"].click(); QTest.qWait(220)
        assert ui.last["phase"]=="night" and ui.last["mode"]=="preview" and 0.<ui.art.amount<1.
        QTest.qWait(560); assert ui.art.amount>=.99
        for phase,minute in scene.SCHEDULE:
            ui.set_minute(minute+20); QTest.qWait(740)
            assert ui.art.amount>=.99 and ui.last["phase"]==phase
            assert ui.buttons[phase].isChecked()
            if args.shots:
                shot=args.shots/f"Blockwild-{phase}-Qt-preview.png"
                if not ui.grab().save(str(shot),"PNG"): raise RuntimeError("screenshot failed")
        ui.auto.click(); QTest.qWait(730)
        assert ui.last["mode"]=="auto" and ui.last["phase"]=="day"
        now[0]=now[0].replace(hour=18); QTest.qWait(1050)
        assert ui.last["phase"]=="dusk",ui.last
        now[0]=now[0].replace(hour=1); QTest.qWait(1050)
        assert ui.last["phase"]=="night",ui.last
        ui.close()
    print("Qt native render: 4 phases, 650ms crossfade, override, auto local clock, clock jumps passed")
if __name__=="__main__": main()
