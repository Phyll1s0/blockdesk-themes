"""Native Qt preview of the same scene engine; not a simulated desktop shell."""
from pathlib import Path
import sys

from PySide6.QtCore import Qt, QTimer, QVariantAnimation, QEasingCurve, QRect
from PySide6.QtGui import QImage, QPainter, QColor, QFont
from PySide6.QtWidgets import (QApplication,QWidget,QVBoxLayout,QHBoxLayout,QLabel,QPushButton,
                               QSlider,QFrame,QSizePolicy)
import world_scene as scene

class Artwork(QWidget):
    def __init__(self,folder,parent=None):
        super().__init__(parent)
        self.images={p:QImage(str(folder/(p+".png"))) for p in scene.PHASES}
        if any(i.isNull() for i in self.images.values()): raise ValueError("missing scene art")
        self.old=self.images["day"]; self.current=self.old; self.amount=1.
        self.matte=QColor("#101620")
        self.animation=QVariantAnimation(self)
        self.animation.setDuration(650)
        self.animation.setStartValue(0.); self.animation.setEndValue(1.)
        self.animation.setEasingCurve(QEasingCurve.Type.InOutCubic)
        self.animation.valueChanged.connect(self._frame)
        self.setMinimumSize(400,225); self.setSizePolicy(QSizePolicy.Policy.Expanding,QSizePolicy.Policy.Expanding)

    def _frame(self,value):
        self.amount=float(value); self.update()

    def phase(self,name):
        target=self.images[name]
        if target.cacheKey()==self.current.cacheKey(): return
        self.animation.stop()
        # A new target during a fade starts at the visible composited frame.
        blended=QImage(self.current.size(),QImage.Format.Format_RGB32) 
        painter=QPainter(blended)
        painter.drawImage(0,0,self.old); painter.setOpacity(self.amount); painter.drawImage(0,0,self.current); painter.end()
        self.old=blended; self.current=target; self.amount=0.
        self.animation.start(); self.update()

    def paintEvent(self,event):
        p=QPainter(self)
        p.fillRect(self.rect(),self.matte)
        image=self.current
        w,h=self.width(),self.height()
        scale=min(w/image.width(),h/image.height())
        bounds=QRect(int((w-image.width()*scale)/2),int((h-image.height()*scale)/2),
                     int(image.width()*scale),int(image.height()*scale))
        p.setRenderHint(QPainter.RenderHint.SmoothPixmapTransform,False)
        p.drawImage(bounds,self.old)
        p.setOpacity(self.amount); p.drawImage(bounds,self.current)
        p.end()

class Preview(QWidget):
    def __init__(self,folder,clock="auto",now_provider=None):
        super().__init__()
        self.folder=Path(folder)
        self.doc=scene.read_document(self.folder)
        self.now_provider=now_provider
        self.request={"mode":"auto"} if clock=="auto" else {"mode":"preview","time":clock}
        scene.snapshot(self.request)
        self.last=None
        self.setWindowTitle("ScenePack | Blockwild · native scene laboratory")
        self.resize(1120,680)
        outer=QVBoxLayout(self); outer.setContentsMargins(22,18,22,18); outer.setSpacing(14)
        heading=QHBoxLayout()
        title=QLabel("SCENEPACK  /  WORLD CLOCK"); title.setObjectName("heading")
        heading.addWidget(title); heading.addStretch()
        self.badge=QLabel(); self.badge.setObjectName("badge"); heading.addWidget(self.badge)
        outer.addLayout(heading)
        body=QHBoxLayout(); body.setSpacing(18); outer.addLayout(body,1)
        self.art=Artwork(self.folder); body.addWidget(self.art,1)
        info=QFrame(); info.setObjectName("panel"); info.setFixedWidth(258); body.addWidget(info)
        side=QVBoxLayout(info); side.setContentsMargins(17,17,17,17); side.setSpacing(12)
        brand=QLabel(self.doc["name"]); brand.setWordWrap(True); brand.setObjectName("worldName"); side.addWidget(brand)
        self.time_label=QLabel(); self.time_label.setObjectName("time"); side.addWidget(self.time_label)
        self.mode_label=QLabel(); side.addWidget(self.mode_label)
        self.auto=QPushButton("Follow local time"); self.auto.setAccessibleName("Follow local time"); self.auto.clicked.connect(self.follow); side.addWidget(self.auto)
        self.buttons={}
        for phase,start in scene.SCHEDULE:
            b=QPushButton(f"{phase.title()}  ·  {start//60:02d}:{start%60:02d}")
            b.setCheckable(True); b.setAccessibleName("Preview "+phase); self.buttons[phase]=b
            b.clicked.connect(lambda checked=False,m=start:self.set_minute(m))
            side.addWidget(b)
        side.addStretch()
        palette_title=QLabel("COMPONENT PALETTE"); palette_title.setObjectName("caption"); side.addWidget(palette_title)
        self.swatches={}
        for role in scene.ROLES:
            row=QHBoxLayout(); label=QLabel(role.upper()); price=QLabel(); price.setAlignment(Qt.AlignmentFlag.AlignCenter)
            row.addWidget(label); row.addStretch(); row.addWidget(price); side.addLayout(row); self.swatches[role]=price
        footer=QVBoxLayout(); outer.addLayout(footer)
        scale=QHBoxLayout(); scale.addWidget(QLabel("00:00")); scale.addStretch(); scale.addWidget(QLabel("06:00"))
        scale.addStretch(); scale.addWidget(QLabel("12:00")); scale.addStretch(); scale.addWidget(QLabel("18:00")); scale.addStretch(); scale.addWidget(QLabel("23:59")); footer.addLayout(scale)
        self.slider=QSlider(Qt.Orientation.Horizontal); self.slider.setRange(0,1439); self.slider.setAccessibleName("Preview local clock minute")
        self.slider.valueChanged.connect(self.set_minute); footer.addWidget(self.slider)
        note=QLabel("Native Qt scene preview • same clock and phase data as the isolated Sway desktop • no host settings changed")
        note.setObjectName("caption"); footer.addWidget(note)
        self.timer=QTimer(self); self.timer.setInterval(1000); self.timer.timeout.connect(self.tick); self.timer.start()
        self.tick()

    def follow(self):
        self.request={"mode":"auto"}; self.tick()

    def set_minute(self,minute):
        self.request={"mode":"preview","time":f"{minute//60:02d}:{minute%60:02d}"}; self.tick()

    def tick(self):
        now=self.now_provider() if self.now_provider else None
        snap=scene.snapshot(self.request,now)
        if snap==self.last: return
        self.last=snap
        colors=self.doc["phases"][snap["phase"]]
        base,surface,accent,ink=(colors[role] for role in ("base","surface","accent","ink"))
        self.setStyleSheet(f"""
        QWidget {{ background:{base}; color:{ink}; font:14px 'DejaVu Sans'; }}
        QLabel#heading {{ font-size:17px; font-weight:700; letter-spacing:1px; }}
        QLabel#badge {{ padding:6px 10px; color:{base}; background:{accent}; font-size:11px; font-weight:700; }}
        QFrame#panel {{ background:{surface}; border:1px solid {accent}; border-radius:8px; }}
        QFrame#panel QLabel {{ background:transparent; }}
        QLabel#worldName {{ font-size:23px; font-weight:700; }}
        QLabel#time {{ font-size:38px; font-weight:700; color:{accent}; }}
        QLabel#caption {{ font-size:11px; }}
        QPushButton {{ background:{base}; border:1px solid {accent}; border-radius:4px; padding:8px; text-align:left; }}
        QPushButton:checked {{ background:{accent}; color:{base}; font-weight:700; }}
        QPushButton:hover {{ background:{surface}; }}
        QSlider::groove:horizontal {{ height:5px; background:{surface}; }}
        QSlider::handle:horizontal {{ background:{accent}; width:14px; margin:-5px 0; border-radius:2px; }}
        """)
        self.badge.setText("LOCAL TIME" if snap["mode"]=="auto" else "PREVIEW TIME")
        self.time_label.setText(snap["time"])
        self.mode_label.setText(snap["phase"].upper()+"  •  "+("AUTO" if snap["mode"]=="auto" else "PREVIEW"))
        for phase,b in self.buttons.items(): b.setChecked(phase==snap["phase"])
        for role,label in self.swatches.items():
            col=colors[role]; background=base if role in ("accent","ink","signal") else ink
            label.setText(col); label.setStyleSheet(f"background:{col};color:{background};padding:3px 6px;")
        self.slider.blockSignals(True); self.slider.setValue(scene.parse_time(snap["time"])); self.slider.blockSignals(False)
        self.art.matte=QColor(base)
        self.art.phase(snap["phase"]); self.art.update()

def run(folder,clock="auto"):
    app=QApplication.instance() or QApplication(sys.argv[:1])
    view=Preview(folder,clock); view.show()
    return app.exec()
