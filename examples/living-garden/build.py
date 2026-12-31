"""Build an original playable garden from existing original Paper Garden art."""
from pathlib import Path
import tempfile
import sys
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/"pack"))
import skinpack_v4 as envelope

SPEC=dict(format="scene.play/1",module="garden",required=False,plots=6,growth_seconds=12,fishing_seconds=5,palette=dict(grass="#43695A",soil="#926645",water="#487C82",crop="#D4DCA0",highlight="#F2C976"))
def build(dest):
    with tempfile.TemporaryDirectory() as tmp:
        directory=Path(tmp)
        manifest=envelope.read(ROOT/"examples/original-worlds/garden/garden-v4.scenepack",directory)
        paths={name:directory/name for name in manifest.pop("files")}
        manifest.update(format=envelope.FMT6,id="living-garden",name="Living Garden",play=SPEC)
        return envelope.build(manifest,paths,Path(dest).resolve())
if __name__=="__main__":build(sys.argv[1])
