"""Offline visual control panel populated by real plan/discovery output."""
import json
import os
from pathlib import Path
import shlex
import tempfile
from unittest.mock import patch

import archive
import app_registry as registry
import app_transactions as tx
import palette

TEMPLATE=Path(__file__).resolve().with_name("adapter_dashboard.html")
ROLES=list(palette.ROLES)


def _render(output,payload):
    output=Path(output)
    archive.need(output.suffix.lower()==".html","Choose a new .html control panel file.")
    source=TEMPLATE.read_text(encoding="utf-8")
    archive.need(source.count("@@PAYLOAD@@")==1,"Dashboard template invalid.")
    content=json.dumps(payload,ensure_ascii=True,allow_nan=False,separators=(",",":"))
    # An app name or file path cannot close a script data tag.
    content=content.replace("<","\\u003c").replace(">","\\u003e").replace("&","\\u0026")
    palette.write_new(output,source.replace("@@PAYLOAD@@",content).encode())
    return {"path":str(output),"bytes":output.stat().st_size,"demo":payload["demo"],
            "message":"Offline control panel generated; browser never writes real configuration."}


def _commands(source,mode,ids,targets,paths,plan):
    opts=["--look",mode,"--only",*ids]
    for identifier,target in targets.items():
        opts+=["--target",identifier+"="+target]
    for path in paths:
        opts+=["--adapter",str(path)]
    base=["./linux/scenepack","apps"]
    return {"plan":shlex.join(base+["plan",str(source)]+opts),
            "apply":shlex.join(base+["apply",str(source)]+opts+["--expect",plan["digest"]]) if plan["ready"] else None,
            "verify":"./linux/scenepack apps verify <transaction-id>",
            "undo":"./linux/scenepack apps undo <transaction-id> --preserve-unrelated --dry-run"}


def _art(source):
    if Path(source).suffix.lower()==".json":
        return {}
    material=palette.source(Path(source))
    return {"name":material["name"],"images":{mode:palette.image_uri(material[mode],True) for mode in palette.MODES}}


def actual(source,doc,output,adapters,look,ids,targets,paths):
    plans={}
    commands={}
    for mode in palette.MODES:
        report,_=tx.plan(adapters,doc,mode,ids,targets)
        plans[mode]=report
        commands[mode]=_commands(source,mode,ids,targets,paths,report)
    payload={"demo":False,"name":"Current scene","mode":look,"palette":doc,"plans":plans,
             "discovery":registry.discover(adapters),"commands":commands,"art":_art(source),
             "trace":[],"local":None,"roles":ROLES}
    return _render(output,payload)


def write_fixture(root,rel,data):
    path=root/rel
    path.parent.mkdir(parents=True,exist_ok=True)
    path.write_bytes(data)
    return path


def demo(scene,output):
    """Actual config transaction in a disposable folder, then public synthetic
    visualization. No host app settings, discovery or personal files are embedded.
    """
    material=palette.source(Path(scene))
    doc,_=palette.extract(material)
    doc=palette.validate(doc,True)
    with tempfile.TemporaryDirectory(prefix="scene-adapter-demo-") as tmp:
        root=Path(tmp)
        config=root/"config"
        config.mkdir(mode=0o700)
        environment={"XDG_CONFIG_HOME":str(config),"XDG_STATE_HOME":str(root/"state"),
                     "XDG_DATA_HOME":str(root/"data"),"XDG_DATA_DIRS":str(root/"no-system-data")}
        # Deliberately tiny illustrative app configs. Not copied from external
        # sources or a user's machine. Atlas is a fictional example.
        fixtures={
            "kitty/kitty.conf":b"# My terminal preferences\nfont_size 16\nscrollback_lines 5000\nbackground #101820\nmap ctrl+shift+t new_tab\n",
            "ghostty/config.ghostty":b"font-size = 15\nwindow-padding-x = 10\nbackground = #172334\n",
            "alacritty/alacritty.toml":b"# My keyboard and font\n[font]\nsize = 14\n[colors.primary]\nbackground = \"#111827\"\nforeground = \"#DDEEFF\"\n",
            "Code/User/settings.json":b'{\n  // Local editor settings\n  "editor.fontSize": 14,\n  "editor.wordWrap": "on",\n  "workbench.colorCustomizations": { "editor.background": "#182435" },\n}\n',
            "VSCodium/User/settings.json":b'{ "editor.fontSize": 14, "workbench.colorCustomizations": {} }\n',
            "Cursor/User/settings.json":b'{ "editor.fontSize": 14, "editor.minimap.enabled": false }\n',
            "foot/foot.ini":b"font=monospace:size=14\n[colors-dark]\nbackground=111827\n[colors-light]\nbackground=ffffff\n[mouse]\nhide-when-typing=yes\n",
            "Atlas/preferences.json":b'{\n  "theme": { "background": "#172334", "foreground": "#DDEEFF", "accentColor": "#94cbea" },\n  "fontSize": 14,\n  "layout": "three-column"\n}\n',
        }
        for rel,data in fixtures.items():
            write_fixture(config,rel,data)
        with patch.dict(os.environ,environment):
            local=registry.create_local("local-atlas","Atlas Notes (fictional sample)","Atlas/preferences.json","jsonc",
                [(["theme","background"],"base"),(["theme","foreground"],"ink"),(["theme","accentColor"],"accent")],
                ["https://github.com/Phyll1s0/blockdesk-themes/blob/linux-port/linux/APP_ADAPTERS.md"],desktop_id="atlas-notes.desktop")
            check=registry.check_local(local)
            inspection=registry.inspect_local(local["targets"][0],local["parser"])
            adapters=dict(registry.BUILTINS,**{"local-atlas":local})
            ids=["kitty","ghostty","alacritty","vscode","vscodium","cursor","foot-dual","local-atlas"]
            plans={}
            for mode in palette.MODES:
                result,_=tx.plan(adapters,doc,mode,ids)
                archive.need(result["ready"],"Synthetic demo plan blocked.")
                # Private temp paths and leases are not presented as real commands.
                result["config_root"]="(isolated synthetic fixture)"
                result.pop("digest",None)
                plans[mode]=result
            # Exercise *both* example palettes using the exact CLI engine.
            for mode in palette.MODES:
                plan,_=tx.plan(adapters,doc,mode,ids)
                applied=tx.apply(adapters,doc,mode,ids,plan["digest"])
                verified=tx.verify(applied["id"])
                archive.need(all(row["status"]=="applied" for row in verified["rows"]),"Fixture verification failed.")
                atlas=config/"Atlas/preferences.json"
                data=atlas.read_bytes()
                archive.need(b'"fontSize": 14' in data,"Demo fixture changed unexpectedly.")
                atlas.write_bytes(data.replace(b'"fontSize": 14',b'"fontSize": 18'))
                strict=tx.undo(applied["id"],dry_run=True)
                preserve=tx.undo(applied["id"],dry_run=True,preserve=True)
                archive.need(not strict["ready"] and preserve["ready"],"Conflict defense failed in demo.")
                final=tx.undo(applied["id"],preserve=True)
                archive.need(atlas.read_bytes()==fixtures["Atlas/preferences.json"].replace(b'"fontSize": 14',b'"fontSize": 18') and
                             all(row["status"] in ("original","restored-with-edits") for row in final["rows"]),
                             "Fixture restoration failed.")
                for rel,data in fixtures.items():
                    if rel!="Atlas/preferences.json":
                        archive.need((config/rel).read_bytes()==data,"Fixture byte restoration failed.")
                # Reset the one synthetic unrelated edit for the next test.
                atlas.write_bytes(fixtures["Atlas/preferences.json"])
            trace=[{"stage":"Discover + map","detail":"8 isolated app configurations, 1 new declarative local adapter",
                    "count":len(ids),"result":"Pass"},
                   {"stage":"Plan","detail":f"{len(plan['rows'])} targets · exact input/descriptor digest · no writes",
                    "count":sum(len(row.get("changes",[])) for row in plan["rows"]),"result":"Pass"},
                   {"stage":"Apply + verify","detail":"Actual light and dark local transactions + file hash/mode read-back in disposable profiles",
                    "count":len(verified["rows"]),"result":"Pass"},
                   {"stage":"Conflict guard","detail":"Independent manual change of Atlas font size to 18; strict undo blocks",
                    "count":len(strict["conflicts"]),"result":"Pass"},
                   {"stage":"Selective undo","detail":"All 8 original palettes restored; unrelated font change preserved",
                    "count":len(final["rows"]),"result":"Pass"}]
            entries={"kitty.desktop":"Kitty","com.mitchellh.ghostty.desktop":"Ghostty",
                     "Alacritty.desktop":"Alacritty","code.desktop":"Visual Studio Code",
                     "vscodium.desktop":"VSCodium","cursor.desktop":"Cursor","foot.desktop":"Foot",
                     "atlas-notes.desktop":"Atlas Notes (sample)","unmapped-editor.desktop":"Unmapped editor (sample)"}
            with patch.object(registry,"desktop_entries",return_value=(entries,False)):
                inventory=registry.discover(adapters,root=config,which=lambda _: None)
            inventory["config_root"]="(isolated synthetic fixture)"
            local_data={"spec":local,"candidates":inspection["candidates"],"status":check["status"]}
    payload={"demo":True,"name":material["name"],"mode":"dark","palette":doc,"plans":plans,
             "discovery":inventory,"trace":trace,"local":local_data,"roles":ROLES,
             "art":{"name":material["name"],"images":{mode:palette.image_uri(material[mode],True) for mode in palette.MODES}},
             "commands":{}}
    return _render(output,payload)
