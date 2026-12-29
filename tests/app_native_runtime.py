"""Optional independent native parser/runtime checks (not a logged-in desktop).

Use only independently installed, reviewed native programs. All fixtures and
mutable app homes are temporary; the tests never start a real app session.
"""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT=Path(__file__).resolve().parents[1]
sys.path[:0]=[str(ROOT/"linux"),str(ROOT/"pack")]
import app_exports
import app_registry as registry
import palette

p=argparse.ArgumentParser(description=__doc__)
p.add_argument("source",type=Path,help="ScenePack or complete palette.json")
p.add_argument("--kitty",type=Path)
p.add_argument("--foot",type=Path)
p.add_argument("--foot-dual",action="store_true",help="Enable only with a version supporting [colors-dark/light]")
p.add_argument("--nvim",type=Path)
p.add_argument("--gtk3",action="store_true")
a=p.parse_args()
doc=palette.read(a.source,True) if a.source.suffix.lower()==".json" else palette.extract(palette.source(a.source))[0]
doc=palette.validate(doc,True)
with tempfile.TemporaryDirectory(prefix="scenepack-native-app-test-") as tmp:
    root=Path(tmp)
    output=root/"themes"
    app_exports.export(doc,output)
    env=dict(os.environ)
    # Keep external program library location if explicitly provided; all
    # application data and settings point at an empty disposable root.
    for key in ("HOME","XDG_CONFIG_HOME","XDG_DATA_HOME","XDG_CACHE_HOME","XDG_STATE_HOME","XDG_RUNTIME_DIR"):
        folder=root/key.lower();folder.mkdir(mode=0o700);env[key]=str(folder)
    for key in ("WAYLAND_DISPLAY","DISPLAY","DBUS_SESSION_BUS_ADDRESS","SSH_AUTH_SOCK","KITTY_CONFIG_DIRECTORY","NVIM_APPNAME","VIMINIT","EXINIT"):
        env.pop(key,None)
    def run(binary,*args,extra=None):
        completed=subprocess.run([str(binary.absolute()),*map(str,args)],
                                 env=dict(env,**(extra or {})),stdin=subprocess.DEVNULL,
                                 capture_output=True,text=True,timeout=20,check=True)
        return completed.stdout+completed.stderr
    for mode in palette.MODES:
        colors=registry.color_map(doc,mode)
        if a.kitty:
            # Check the *managed* format as well as export. Only fixed code
            # invokes Kitty's own config loader; theme data is not executed.
            original=b"font_size 16\nmap ctrl+shift+t new_tab\n"
            changed,_=registry.edit(registry.BUILTINS["kitty"],original,colors)
            managed=root/("kitty-managed-"+mode+".conf");managed.write_bytes(changed)
            for fixture in (managed,output/"kitty"/(mode+".conf")):
                code=("import json, os; from kitty.config import load_config; "
                      "errors=[]; cfg=load_config(os.environ['SCENE_TEST_CONFIG'],accumulate_bad_lines=errors); "
                      "assert not errors,errors; c=json.loads(os.environ['SCENE_TEST_COLORS']); "
                      "assert str(cfg.background).lower()==c['base'].lower(),cfg.background; "
                      "assert str(cfg.foreground).lower()==c['ink'].lower(),cfg.foreground; "
                      "assert not os.environ.get('SCENE_TEST_MANAGED') or cfg.font_size==16; print('PASS kitty',cfg.background,cfg.foreground)")
                print(run(a.kitty,"+runpy",code,extra={"SCENE_TEST_CONFIG":str(fixture),"SCENE_TEST_COLORS":json.dumps(colors),
                      "SCENE_TEST_MANAGED":"1" if fixture==managed else ""}).strip())
        if a.foot:
            print(run(a.foot,"--check-config","--config="+str(output/"foot"/(mode+".ini"))).strip() or "PASS Foot parser "+mode)
            before=b"font=monospace:size=14\n[colors]\nbackground=112233\n"
            changed,_=registry.edit(registry.BUILTINS["foot"],before,colors)
            fixture=root/("foot-managed-"+mode+".ini");fixture.write_bytes(changed)
            run(a.foot,"--check-config","--config="+str(fixture))
            print("PASS Foot managed config "+mode)
        if a.nvim:
            theme=next((output/"neovim/colors").glob("scenepack_"+mode+"_*.vim"))
            code=("local hl=vim.api.nvim_get_hl(0,{name='Normal'}); "
                  f"assert(hl.bg=={int(colors['base'][1:],16)} and hl.fg=={int(colors['ink'][1:],16)},vim.inspect(hl)); "
                  "print('PASS nvim Normal',vim.inspect(hl))")
            print(run(a.nvim,"--headless","-u","NONE","-i","NONE","--noplugin",
                      "-c","source "+str(theme),"-c","lua "+code,"-c","qa!").strip())
    if a.foot and a.foot_dual:
        run(a.foot,"--check-config","--config="+str(output/"foot/dual.ini"))
        print("PASS modern Foot dual config")
    if a.gtk3:
        import gi
        gi.require_version("Gtk","3.0")
        from gi.repository import Gtk
        for component in ("gtk3","waybar"):
            for mode in palette.MODES:
                css=output/component/("style-"+mode+".css")
                parser=Gtk.CssProvider()
                errors=[]
                parser.connect("parsing-error",lambda _provider,_section,error:errors.append(str(error)))
                parser.load_from_data(css.read_bytes())
                assert not errors,errors
                print("PASS GTK3 loaded",component,mode)
