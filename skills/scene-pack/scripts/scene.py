#!/usr/bin/env python3
"""Stable entry point in both the source checkout and the packaged skill."""
from pathlib import Path
import os
import sys

here=Path(__file__).resolve().parent
installed=here/'pack.py'
if installed.is_file():
    entry=installed
elif here.parent.parent.name=='skills' and (here.parents[2]/'pack/pack.py').is_file():
    entry=here.parents[2]/'pack/pack.py'
else:
    sys.exit('请使用完整的 scene-pack Skill 或包含 pack 目录的源码。')
os.execv(sys.executable,[sys.executable,'-I','-B',str(entry),*sys.argv[1:]])
