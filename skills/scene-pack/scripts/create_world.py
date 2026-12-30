#!/usr/bin/env python3
"""Optional offline creator, in source checkouts and distributed ScenePack skills."""
from pathlib import Path
import os
import sys
here=Path(__file__).resolve().parent
installed=here/'stylegen.py'
if installed.is_file():
    entry=installed
elif here.parent.parent.name=='skills' and (here.parents[2]/'pack/stylegen.py').is_file():
    entry=here.parents[2]/'pack/stylegen.py'
else:
    sys.exit('Use the complete ScenePack Skill or a source checkout containing pack/.')
os.execv(sys.executable,[sys.executable,'-I','-B',str(entry),*sys.argv[1:]])
