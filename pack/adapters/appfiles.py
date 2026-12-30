"""Pure formatting for supported apps. No settings from the pack except RGB triplets."""
from pathlib import Path
from archive import dump, need
import palette
import plistlib

EDITORS = {'vscode':('VS Code','Visual Studio Code','Code'), 'cursor':('Cursor','Cursor','Cursor'),
           'windsurf':('Windsurf','Windsurf','Windsurf'), 'codium':('VSCodium','VSCodium','VSCodium'),
           'antigravity':('Antigravity','Antigravity','Antigravity')}

# label, .app stem, role, how the app receives colors, what remains to do
CATALOG = {key:(name,app,'editor','直接配色','为默认用户设置添加颜色，保留已有的自定义色。切换明暗需重新应用。')
           for key,(name,app,_) in EDITORS.items()}
CATALOG.update({
    'codex':('Codex','ChatGPT','editor','导入日夜配色','景匣可协助导入两套外观。首次使用需允许控制 Codex，也可自行复制。'),
    'google':('Google 搜索','Google Chrome','general','随主题切换','首次在 Chrome 加载一次。以后切回 Google 标签页，首页和搜索栏就会跟着换色。'),
    'iterm':('iTerm2','iTerm','terminal','添加配置','在 Profiles 里选择 ScenePack Light 或 Dark，保留原默认配置。'),
    'typora':('Typora','Typora','reading','添加主题','重新打开 Typora，在主题菜单选 ScenePack Light 或 Dark。'),
    'obsidian':('Obsidian','Obsidian','reading','导出片段','将导出的 CSS 放进笔记库的 .obsidian/snippets，在外观设置中启用。'),
    'zed':('Zed','Zed','editor','添加主题','在主题选择器中选择 ScenePack Light 或 Dark。'),
    'ghostty':('Ghostty','Ghostty','terminal','添加主题','在配置中选 theme = light:ScenePack Light,dark:ScenePack Dark。'),
    'common':('通用色板',None,'general','导出文件','为支持 CSS 或 JSON 的工具提供日夜变量。由工具自行加载。'),
    'focus':('窗口描边',None,'general','跟随桌面','给前台普通窗口加一圈主题色。只在景匣桌面运行时显示，不读取窗口内容。')
})
OUTPUT='Library/Application Support/Blockdesk Workshop/AppColors'

def validate_targets(keys,look):
    need(isinstance(keys,list) and keys and all(isinstance(k,str) and k in CATALOG for k in keys)
         and len(keys)==len(set(keys)), '请选择一项或多项应用，不能重复。')
    need(look in palette.LOOKS,'请为编辑器指定 light 或 dark。')
    return [key for key in CATALOG if key in keys]

def _installed(key,app,paths):
    if app is None:return True
    if key!='codex':return any((d/(app+'.app')).is_dir() for d in paths)
    # Some Codex releases are named ChatGPT.app. The separate ChatGPT client
    # can have the same filename, but its bundle ID must not be targeted.
    for base in paths:
        for stem in (app,'Codex'):
            try:
                with (base/(stem+'.app')/'Contents/Info.plist').open('rb') as f:
                    data=plistlib.load(f)
                if isinstance(data,dict) and data.get('CFBundleIdentifier')=='com.openai.codex':return True
            except (OSError,ValueError,plistlib.InvalidFileException,OverflowError):pass
    return False


def inventory():
    paths=[Path('/Applications'),Path.home()/'Applications']
    return [dict(key=key,name=name,role=role,mode=mode,hint=hint,
                 installed=_installed(key,app,paths),
                 paths=['~/'+str(f) for f in files(key)])
            for key,(name,app,role,mode,hint) in CATALOG.items()]

def files(key):
    if key in EDITORS:
        return ['Library/Application Support/'+EDITORS[key][2]+'/User/settings.json']
    return {
        'iterm':['Library/Application Support/iTerm2/DynamicProfiles/ScenePack.json'],
        'typora':['Library/Application Support/abnerworks.Typora/themes/scene-pack-'+x+'.css' for x in palette.LOOKS],
        'obsidian':[OUTPUT+'/Obsidian/scene-pack.css'],
        'zed':['.config/zed/themes/scene-pack.json'],
        'ghostty':['.config/ghostty/themes/ScenePack '+x.title() for x in palette.LOOKS],
        'codex':[OUTPUT+'/codex.json'],
        'google':[OUTPUT+'/Google/active.json'],
        'common':[OUTPUT+'/colors.css',OUTPUT+'/colors.json'],
        'focus':[OUTPUT+'/focus.json']
    }[key]

def editor(c):
    bg,surface,fg=(c[x] for x in ('base','surface','ink'))
    accent=palette.readable(c['accent'],surface)
    signal=palette.readable(c['signal'],bg)
    return {
        'editor.background':bg, 'editor.foreground':fg, 'editorCursor.foreground':signal,
        'editor.lineHighlightBackground':surface, 'editor.selectionBackground':accent+'38',
        'editorLineNumber.foreground':palette.readable(palette.mix(fg,bg,.42),bg,3),
        'editorLineNumber.activeForeground':signal,'activityBar.background':surface,
        'activityBar.foreground':accent,'activityBarBadge.background':accent,
        'activityBarBadge.foreground':palette.readable(bg,accent),
        'sideBar.background':surface,'sideBar.foreground':fg,'sideBarTitle.foreground':accent,
        'titleBar.activeBackground':surface,'titleBar.activeForeground':fg,
        'editorGroupHeader.tabsBackground':surface,'tab.activeBackground':bg,
        'tab.activeForeground':fg,'tab.activeBorderTop':accent,'tab.inactiveBackground':surface,
        'tab.inactiveForeground':fg,'panel.background':bg,'panelTitle.activeForeground':signal,
        'statusBar.background':surface,'statusBar.foreground':fg,
        'terminal.background':bg,'terminal.foreground':fg,'focusBorder':accent,
        'list.activeSelectionBackground':palette.mix(surface,accent,.16),
        'list.activeSelectionForeground':palette.readable(fg,palette.mix(surface,accent,.16))
    }

def _iterm(c,look):
    # Stable ids let iTerm2 update just these dynamic profiles on subsequent switches.
    d={'Name':'ScenePack '+look.title(), 'Guid':'6830DA96-1619-43DD-AE46-F8C874D98E0'+('1' if look=='light' else '2')}
    values={'Background':c['base'],'Foreground':c['ink'],'Bold':c['ink'],'Cursor':c['accent'],
            'Cursor Text':palette.readable(c['base'],c['accent']),
            'Selection':palette.mix(c['base'],c['accent'],.2),'Selected Text':c['ink']}
    for k,v in values.items():
        d[k+' Color']={'Color Space':'sRGB',**{k+' Component':x for k,x in zip(('Red','Green','Blue'),palette.rgb(v))}}
    return d

def _typora(c,look):
    return ('''/* ScenePack · local palette */
:root { color-scheme: %s; --bg-color: %s; --text-color: %s; --side-bar-bg-color: %s;
  --primary-color: %s; --active-file-bg-color: %s; --active-file-text-color: %s; }
body, #write { background-color: var(--bg-color); color: var(--text-color); }
#write { max-width: 48rem; padding: 2rem 3rem; line-height: 1.7; }
#write a, #write h2 { color: var(--primary-color); }
#write blockquote { border-left: 3px solid %s; padding-left: 1em; }
#write code, #write .md-fences { background: var(--side-bar-bg-color); border-radius: 5px; }
#write hr { border-color: %s; }
'''%(look,c['base'],c['ink'],c['surface'],palette.readable(c['accent'],c['base']),
     c['base'],c['ink'],c['signal'],c['signal'])).encode()

def _zed(c,k):
    return {'name':'ScenePack '+k.title(),'appearance':k,
            'style':{'background':c['base'],'surface.background':c['surface'],'text':c['ink'],
                     'text.accent':c['accent'],'editor.background':c['base'],'editor.foreground':c['ink'],
                     'editor.active_line.background':c['surface'],'status_bar.background':c['surface'],
                     'terminal.background':c['base'],'terminal.foreground':c['ink'],
                     'tab.active_background':c['base'],'tab.inactive_background':c['surface'],
                     'border.focused':c['accent'],'editor.active_line_number':c['signal']}}

def _css(c,obsidian=False):
    if obsidian:
        d={'background-primary':c['base'],'background-secondary':c['surface'],'text-normal':c['ink'],
           'text-accent':palette.readable(c['accent'],c['base']),'interactive-accent':c['accent'],
           'text-on-accent':palette.readable(c['base'],c['accent']),
           'link-color':palette.readable(c['accent'],c['base']),'h2-color':palette.readable(c['signal'],c['base'])}
    else:d={'scene-'+k:c[k] for k in palette.COLORS}
    return ' {\n'+''.join('  --'+k+': '+v+';\n' for k,v in d.items())+'}\n'

def render(key,colors):
    palette.validate(colors)
    light,dark=(colors[k] for k in palette.LOOKS)
    if key=='iterm':
        return [dump({'Profiles':[_iterm(colors[k],k) for k in palette.LOOKS]})]
    if key=='typora':
        return [_typora(colors[k],k) for k in palette.LOOKS]
    if key=='obsidian':
        return [('body.theme-light'+_css(light,True)+'body.theme-dark'+_css(dark,True)).encode()]
    if key=='zed':
        return [dump(dict(name='ScenePack',author='ScenePack',themes=[_zed(colors[k],k) for k in palette.LOOKS]))]
    if key=='ghostty':
        return [('background = {base}\nforeground = {ink}\ncursor-color = {accent}\nselection-background = {surface}\nselection-foreground = {ink}\n'.format(**colors[k])).encode()
                for k in palette.LOOKS]
    if key=='codex':
        return [dump({phase:item['codex'] for phase,item in share_codes(colors).items()})]
    if key=='google':return [dump(colors)]
    if key=='common':
        return [(':root'+_css(light)+'@media (prefers-color-scheme: dark) {\n:root'+_css(dark)+'}\n').encode(), dump(colors)]
    if key=='focus':
        return [dump({k:{x:colors[k][x] for x in ('accent','signal')} for k in palette.LOOKS})]
    raise ValueError('不支持这款应用。')

def share_codes(colors):
    """Generate import strings locally. Only the opt-in macOS assistant can operate the UI."""
    import json
    palette.validate(colors)
    out={}
    for k in palette.LOOKS:
        c=palette.resolve(colors,k)
        code=palette.resolve(colors,k,'editor')
        theme=dict(accent=palette.readable(code['accent'],code['base'],3),contrast=60,
                   fonts={'code':None,'ui':None},ink=code['ink'],opaqueWindows=True,
                   semanticColors=dict(diffAdded=palette.readable('#48B677',code['base'],3),
                                       diffRemoved=palette.readable('#E06971',code['base'],3),
                                       skill=palette.readable(code['signal'],code['base'],3)),
                   surface=code['base'])
        codex='codex-theme-v1:'+json.dumps(dict(codeThemeId='codex',theme=theme,variant=k),
                                              separators=(',',':'),sort_keys=True)
        slack=','.join([c['surface'],palette.readable(c['accent'],c['surface'],3),
                        palette.readable('#36A273',c['surface'],3),palette.readable(c['signal'],c['surface'],3)])
        out[k]=dict(codex=codex,slack=slack)
    return out
