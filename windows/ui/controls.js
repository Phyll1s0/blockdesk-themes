"use strict"
function colorSample(t,mode){
  const c=t.palette[mode],contrast=t.contrast?.general?.[mode]
  return `<section class="colorSample" style="background:${safeHex(c.base)};color:${safeHex(c.ink)}"><div class="between row">
      <h4>${mode==='dark'?'深色':'浅色'}</h4>${paletteStrip(t,mode)}</div>
    <pre style="background:${safeHex(c.surface)}"><span style="color:${safeHex(c.signal)}">const</span> scene = <span style="color:${safeHex(c.accent)}">'${mode}'</span>\nopen(scene)</pre>
    <span style="font-size:.78rem">文字对比度　${esc(contrast||'—')} ∶ 1</span></section>`
}
async function loadLinks(){
  S.loadingLinks=true
  try{S.links=await rpc('integrations');if(S.page==='links')render(true)}
  catch(e){fail(e)}
  finally{S.loadingLinks=false}
}
function linkTheme(){return lookup(S.linksKey)||part('apps')||scene()}
function showWarnings(res){
  if(!res)return
  S.links=res
  if(res.warnings?.length){note(res.warnings.join('　'),true,7000);return true}
}
async function syncColors(){
  if(S.preview||pref().paused||!pref().follow)return
  const t=part('apps')||scene()
  const res=await rpc('follow',{key:t.key,terminalKey:part('terminal')?.key||t.key,artKey:part('chrome')?.key||scene().key,look:look(),phase:S.phase})
  return showWarnings(res)
}
function targetRow(t){
  const msg=t.conflict?'原配置已变动，未覆盖文件。请核对备份。':t.paused?'已暂停，正在使用原有设置。':t.active?'已关联「'+t.theme+'」 · '+(t.look==='light'?'浅色':'深色')+' · '+t.count+' 项':t.available?'已检测到当前用户配置':'未检测到配置，请先打开一次应用'
  const apply=t.available&&!t.conflict?btn('connect','link',t.active?'更新':'接入',t.id,t.active?'soft':''):''
  const undo=t.active&&!t.conflict?btn('disconnect','undo-2','恢复',t.id):''
  return row(t.label,msg,apply+undo+(t.conflict?btn('special','folder','备份','backups'):''),t.id==='terminal'?'square-terminal':'code-xml')
}
pages.links=()=>{
  const t=linkTheme(),l=S.look||look(),settings=S.links?.targets||[]
  return pageHead('palette','应用配色',t.name+' · 只向已确认的软件写入颜色',iconBtn('refreshLinks','refresh-cw','刷新')+btn('special','folder','备份','backups'))+
    `<div class="scroll sheet"><div class="row between linkMode">${sel(Object.fromEntries(S.themes.map(x=>[x.key,x.name])),t.key,'linksTheme')}
    <div class="tabs">${[['light','浅色'],['dark','深色']].map(([k,n])=>`<button class="${l===k?'chosen':''}" ${action('mode',k)}>${n}</button>`).join('')}</div></div>
    <div class="samples">${colorSample(t,'light')}${colorSample(t,'dark')}</div>
    <h3>与桌面联动</h3>${row('已接入的应用跟随主题','切换主题或时段时更新。你原有的单项颜色优先。',toggle('setting',pref().follow,'跟随主题','follow'),'refresh-cw')}
    ${settings.length?settings.map(targetRow).join(''):empty('loader-circle','正在核对本地配置')}
    <h3>Google 搜索与新标签页</h3>
    <p>首次使用请在 Chrome 或 Edge 的扩展程序页面打开开发者模式，加载景匣生成的 Google 文件夹。浏览器需要你亲自确认。切换新标签页模式后请重新加载扩展。</p>
    ${row('新标签页也跟随主题','关闭时只装饰 Google 首页和搜索框。',toggle('browserTab',S.browserTab??S.links?.browser?.newtab??false,'新标签页'),'panels-top-left')}
    ${row('本地同步扩展',S.links?.browser?.active?'已生成「'+S.links.browser.name+'」的本地素材。浏览器内的加载状态请手动核对。':'仅生成扩展目录，不更改浏览器设置。',btn('browserPrepare','folder-plus','生成或更新')+(S.links?.browser?.active?btn('browserDisable','pause','停止同步'):''),'globe')}
    <h3>手动导入</h3>
    ${row('Codex','复制当前模式的主题代码，在 Codex 的外观设置中导入。',btn('copyColor','copy','复制主题代码','codex'),'sparkles')}
    ${row('Slack','在 Slack 的个人偏好中导入颜色。',btn('copyColor','copy','复制配色','slack'),'message-circle')}
    ${row('Chrome','保存本地主题目录，再从浏览器的扩展程序页面加载。',btn('chrome','download','导出主题',t.key),'globe')}
    ${row('其他应用','导出 Typora、Obsidian、Zed 等应用可导入的本地主题文件。',btn('themeFiles','download','导出配色文件',t.key),'files')}
    <small>若软件之后更改了配置，景匣会保留新配置和原始备份。浏览器及手动导入的主题需在相应应用内还原。</small></div>`
}
fields.linksTheme=key=>{S.linksKey=key;render(true)}
Object.assign(acts,{
  mode:v=>{S.look=v;render(true)},
  refreshLinks:loadLinks,
  browserTab:()=>{S.browserTab=!(S.browserTab??S.links?.browser?.newtab??false);render(true)},
  browserPrepare:async()=>{
    const t=linkTheme()
    const result=await rpc('browserPrepare',{key:t.key,artKey:S.linksKey?t.key:part('chrome')?.key||scene().key,newtab:S.browserTab??S.links?.browser?.newtab??false})
    if(result){showWarnings(result);render(true);note('已准备本地目录。请在浏览器里加载或重新加载该扩展。')}
  },
  browserDisable:async()=>{showWarnings(await rpc('browserDisable'));render(true);note('同步已停止。请在浏览器中停用扩展以恢复原新标签页。')},
  copyColor:async what=>{const t=linkTheme(),m=S.look||look();await rpc('copy',{value:t.codes[m][what]});note('已复制 '+(m==='dark'?'深色':'浅色')+'配色。')},
  themeFiles:async key=>{if(await rpc('themeFiles',{key}))note('已导出本地配色文件。')},
  connect:async id=>{
    const target=S.links.targets.find(x=>x.id===id),t=linkTheme()
    const result=await rpc('integrate',{target:id,label:target.label,key:t.key,look:S.look||look(),phase:S.phase})
    if(result){showWarnings(result);render(true);note('已为 '+target.label+' 写入颜色，重开窗口后生效。')}
  },
  disconnect:async id=>{const result=await rpc('restore',{target:id});showWarnings(result);render(true);note('已恢复原有配置。')}
})
function mediaLine(role){
  const t=part(role)
  const name=role==='lock'?'待机影片':'进入动画'
  return `<div class="mediaTile">
    <div class="coverMedia">${t?wallpaper(t):svg('film',33)}${t?iconBtn('play','play','播放预览',role):''}</div>
    <div class="row"><b class="grow">${name}</b>${t?btn('detach','unlink','解除',role):''}</div>
    <small>${t?esc(t.name):'未关联影片'}</small>
    ${btn('editMedia','film','选择本机影片',role)}</div>`
}
pages.motion=()=>pageHead('film','动画与登录','验证由 Windows 管理，景匣不读取账号或密码。')+
  `<div class="sheet scroll"><div class="mediaGrid">${mediaLine('lock')}${mediaLine('entry')}</div>
  ${row('前台空闲后播放','景匣在前台时循环播放，按 Esc 或单击退出。这不是系统锁屏。',sel({0:'关闭',1:'1 分钟',3:'3 分钟',5:'5 分钟',10:'10 分钟',15:'15 分钟',30:'30 分钟'},pref().idle,'idle'),'timer')}
  ${setting('unlock','解锁后播放进入动画','Windows 验证通过后回到景匣，只播放一次。','unlock')}
  ${row('登录后启动景匣','仅为当前账户添加启动快捷方式。',toggle('startup',S.native.startup,'登录启动'),'power')}
  ${setting('loginMovie','登录后也播放进入动画','需要开启登录启动。','circle-play')}
  ${row('Windows 锁屏图片','可先保存当前场景图片，再在系统设置中选择。',btn('saveImage','download','保存图片',scene().key)+btn('special','arrow-up-right','锁屏设置','lock'),'lock')}
  </div>`
let movieTimer,movieSeq=0
function endMovie(){
  movieSeq++;clearTimeout(movieTimer)
  const el=$('#movie'),video=$('video',el)
  const park=!!(video&&S.returnAfterMovie)
  if(video)S.returnAfterMovie=false
  if(video){video.pause();video.removeAttribute('src');video.load()}
  el.replaceChildren();el.hidden=true;syncAnimation()
  if(park&&pref().interactiveDesktop&&!S.draft?.dirty)run(()=>rpc('park'))
}
function playMovie(k,t=part(k)){
  endMovie()
  const url=localURL(t?.images[k])
  if(!url)return note('没有可播放的影片。',true)
  const seq=movieSeq
  const el=$('#movie')
  el.innerHTML=`<video muted playsinline preload="auto" ${k==='lock'?'loop':''} src="${url}"></video>
    ${k==='lock'?'<div class="timeface"><span class="readout local-time"></span><span class="dayline local-date"></span></div>':''}
    <span class="skip">${k==='lock'?'退出待机':'跳过'} <kbd>Esc</kbd></span>`
  el.hidden=false;el.onclick=endMovie;drawClock();syncAnimation()
  const v=$('video',el)
  v.muted=true
  const failMedia=()=>{if(seq===movieSeq){endMovie();note('系统无法解码这段影片。建议选择 H.264 MP4 无声视频。',true)}}
  v.onerror=failMedia;v.onended=endMovie
  v.onplaying=()=>{
    if(seq!==movieSeq)return
    clearTimeout(movieTimer)
    if(k==='entry')movieTimer=setTimeout(endMovie,6700)
  }
  movieTimer=setTimeout(failMedia,8500)
  v.play().catch(failMedia)
}
function setting(key,label,desc,icon='',scope='global'){
  const value=scope==='theme'?options()[key]:pref()[key]
  return row(label,desc,toggle(scope==='theme'?'option':'setting',value,label,key),icon)
}
const prefTabs={scene:['sliders-horizontal','这套场景'],desktop:['monitor','桌面与显示器'],motion:['film','动画与登录'],links:['palette','应用配色'],keys:['keyboard','键盘操作'],restore:['history','恢复与退出'],about:['info','关于景匣']}
function settingsBody(){
  const t=scene(),p=pref(),o=options(),n=S.native
  const hot=p.hotkey?(S.test?'测试时不占用全局组合键。':n.hotkey?(n.hotkey+(p.interactiveDesktop?' 打开应用图鉴':' 回到景匣')):'组合键已被占用，可通过托盘返回。'):'关闭时可通过托盘图标返回。'
  const conflict=n.conflicts?.length?' 已被占用的组合键有 '+n.conflicts.join('、')+'。':''
  switch(S.settingsTab||'scene'){
    case 'scene':return `<div class="prefHero">${wallpaper(t)}<div><h2>${esc(t.name)}</h2><small>这些选项按主题保存</small></div>${btn('editActive','pencil','编辑桌面')}</div>
      ${row('进入主题时',null,sel({scene:'先看场景',apps:'先看应用图鉴'},o.entry,'entry'),'house')}
      ${row('默认时段',null,sel({auto:'自动',dawn:'清晨',day:'白昼',dusk:'黄昏',night:'夜晚'},o.phase,'defaultPhase'),'sun')}
      ${setting('returnOnClose','关闭或最小化应用后回来','只跟随从景匣启动的窗口，主动切换到其他程序时留在后台。','undo-2','theme')}
      ${setting('rail','其他应用右侧保留常用栏','显示前四个快捷位。可折叠，遇到全屏应用时隐藏。','panel-right','theme')}
      ${setting('motion','场景动效','显示主题自带的星光、气泡和点击涟漪。','sparkles','theme')}
      ${row('快捷栏大小',null,sel({0:'使用主题',42:'紧凑',52:'适中',62:'较大',72:'大号'},o.dockSize||0,'dockSize'),'dock')}
      ${row('从任务栏带入快捷位','只读取能匹配到的传统程序快捷方式，可在轮盘中重新排序。',btn('taskbar','arrow-down-to-line','查看匹配项'),'panel-bottom')}
      ${row('快捷位与热点','在轮盘中设置应用，在地图中重新指定物件的动作。',btn('go','disc-3','轮盘','wheel')+btn('go','map','地图','map'),'pin')}`
    case 'desktop':return `<h2>桌面与显示器</h2>
      ${row('互动桌面','让场景常驻在应用窗口下方，覆盖原有桌面图标。右上角或托盘可随时显示原桌面。',toggle('desktopToggle',p.interactiveDesktop,'互动桌面'),'monitor-play')}
      ${p.interactiveDesktop&&!p.paused?row(n.desktopVisible?'正在显示互动桌面':'互动桌面已隐藏',n.desktopVisible?'点击空白处后可使用 B、Tab、M 和 Esc。':'原有文件、图标位置和系统壁纸保持不变。',btn('desktop','monitor-play',n.desktopVisible?'回到桌面':'恢复互动桌面')+(n.desktopVisible?btn('native','monitor-down','显示原桌面'):''),'layers'):''}
      ${row('显示器','景匣显示在所选屏幕。',sel(Object.fromEntries(n.displays.map(d=>[d.id,`${d.id+1} · ${d.w} × ${d.h}${d.main?' 主屏':''}`])),n.display,'display'),'monitor')}
      ${row('界面大小','调整文字、图标与工具栏。',sel({80:'80%',90:'90%',100:'100%',110:'110%',120:'120%',130:'130%'},p.scale,'scale'),'type')}
      ${row('热点提示','按 Shift + H 循环切换。',sel({points:'光点',labels:'显示动作',off:'悬停时显示'},p.shows,'shows'),'scan-line')}
      ${setting('showClock','在场景显示时钟','点击时钟可查看当月日历。','calendar')}
      ${setting('hotkey','全局返回快捷键',hot,'keyboard')}
      ${p.interactiveDesktop&&p.hotkey?setting('extraKeys','更多全局快捷键','按 Ctrl + Alt 加 L 切换原桌面，加 1–4 启动前四格，加 D 折叠常用栏。'+conflict,'command'):''}
      ${setting('stayTray','关闭窗口时保留托盘图标','右击托盘中的景匣图标可以完全退出。','panel-bottom')}
      ${!p.interactiveDesktop?setting('background','切去其他应用时置底','关闭时，从景匣启动应用会最小化场景。','layers'):''}
      ${setting('edge','其他应用下方呼出快捷栏','将鼠标停在屏幕工作区底边的中央，不修改任务栏固定项。','dock')}
      ${setting('outline','为前台窗口描边','使用主题强调色描出当前窗口的边缘，全屏应用除外。','square')}
      ${setting('hover','鼠标经过时放大图标','','mouse-pointer-2')}
      ${setting('eco','电池供电时降低动效帧率','','battery-medium')}
      ${setting('reduce','减少动态效果','关闭场景粒子和切换过渡。','wind')}
      ${row('Windows 静态壁纸','只替换所选屏幕的图片。',btn('wall','image','使用当前图片',t.key)+(n.wallpaper?btn('undoWall','undo','恢复'):''),'image')}`
    case 'keys':return `<h2>键盘操作</h2>${[['应用图鉴','B'],['主菜单与返回','Esc'],['快捷轮盘','Tab'],['启动快捷位','1 – 8'],['地图','M'],['文件柜','E'],['主题库','L'],['切换昼夜','T'],['选择物件或应用','方向键'],['打开选中项','Enter'],['查找应用','Ctrl + F'],['切换热点显示','Shift + H'],['只看风景','H'],['打开物件或地图','F'],['全屏或退出全屏','F11'],['设置',','],['导入主题包','Ctrl + O'],['保存编辑副本','Ctrl + S'],['从其他应用回来',n.hotkey||'托盘图标']].map(([l,k])=>row(l,null,'<kbd>'+esc(k)+'</kbd>')).join('')}`
    case 'restore':return `<h2>恢复与退出</h2>
      ${row('暂停外观','暂时恢复受管配色，暂停自动联动、侧栏、待机动画和动效。',btn('pause',p.paused?'play':'pause',p.paused?'恢复联动':'暂停外观'),'pause')}
      ${row('切换历史','返回之前的一组场景组件。',btn('history','history','查看历史'),'rotate-ccw')}
      ${row('Windows 壁纸',n.wallpaper?'已保存更改前的壁纸位置。':'尚未更改 Windows 壁纸。',n.wallpaper?btn('undoWall','undo-2','恢复原图'):btn('special','image','系统设置','wall'),'image')}
      ${row('恢复原貌','停止登录启动并恢复景匣更改过的壁纸与应用配色。保留主题库和快捷位。',btn('restoreAll','rotate-ccw','恢复原貌','','danger'),'shield-check')}
      ${row('稍后再用','只隐藏景匣，可以从托盘回来。',btn('win','minus','隐藏到托盘','hide'),'eye-off')}
      ${row('退出程序','关闭场景、托盘和常用栏。',btn('win','power','退出景匣','quit'),'power')}
      <h3>当前组件</h3>${Object.entries(p.sources).filter(([k,key])=>k!=='desktop'&&lookup(key)).map(([k,key])=>row(components[k]?.[1]||k,lookup(key).name,btn('detach','unlink','解除',k),components[k]?.[0])).join('')}`
    case 'about':return `<div class="aboutMark">${img('mark.png')}<h1>景匣 ScenePack</h1><small>Windows x64 · ${esc(S.version)}　/　独立移植版</small></div>
      <p>本地读取并校验 ScenePack v1–v4 主题。部分 v5 布局可预览。基于 Phyll1s0 / scene-pack 的 MIT 代码与原创素材，使用 Microsoft Edge WebView2、CPython 与 Lucide。</p>
      ${row('主题馆','在线浏览更多作品。',btn('special','arrow-up-right','打开','gallery'),'globe')}
      ${row('本机数据','备份、日志、个人主题和缓存。',btn('special','folder','打开目录','data'),'hard-drive')}
      ${row('已移除主题','可重新导入其中的 .scenepack 文件。',btn('special','folder','打开','removed'),'archive')}
      ${row('应用目录','查看程序、许可及移除说明。',btn('special','folder','打开','install'),'files')}`
    default:return ''
  }
}
pages.settings=()=>pageHead('settings','设置与恢复','景匣 · Windows')+
  `<div class="appSplit"><aside class="side scroll">${Object.entries(prefTabs).map(([k,[i,n]])=>item('settingsTab',i,n,k,'',(S.settingsTab||'scene')===k?'chosen':'')).join('')}</aside>
    <div class="settingsBody sheet scroll">${settingsBody()}</div></div>`

async function adjust(target,key,value,withRuntime=false){
  target[key]=value
  sceneUI()
  await save(withRuntime)
  if(S.page!=='scene')render(true)
}
Object.assign(acts,{
  play:k=>playMovie(k),mediaPreview:k=>playMovie(k,selected()),
  taskbar:async()=>{
    const ids=(await rpc('taskbar')).filter(id=>currentApp(id))
    if(!ids.length)return note('没有匹配到任务栏快捷方式，请在图鉴中手动固定。')
    const next=[...ids,...currentPins().filter(x=>!ids.includes(x))].slice(0,8)
    ask('将这些应用放到前面的快捷位？',ids.map(id=>currentApp(id).name).join('、')+'。只改本主题，保留 Windows 任务栏。','带入',()=>changePins(next,'已更新快捷位。'))
  },
  editMedia:k=>beginEdit(part(k)||scene(),'media'),
  settingsTab:k=>{if(k==='motion'||k==='links')go(k,true);else{S.settingsTab=k;render()}},
  startup:async()=>{
    const n=await rpc('startup',{enabled:!S.native.startup})
    nativeUpdate(n);render(true)
  },
  setting:async k=>{
    await adjust(pref(),k,!pref()[k],true)
    if(k==='follow'&&pref().follow)await syncColors()
  },
  option:k=>adjust(options(),k,!options()[k],true),
  detach:async k=>{
    if(k==='desktop'||!pref().sources[k])return
    recordHistory();delete pref().sources[k]
    if(k==='entry'){pref().unlock=false;pref().loginMovie=false}
    if(k==='lock')pref().idle=0
    await save(true);sceneUI();render(true)
    note('已解除「'+components[k][1]+'」的主题关联。')
  },
  pause:async()=>{
    await adjust(pref(),'paused',!pref().paused,true)
    const warning=pref().paused?showWarnings(await rpc('suspend')):pref().follow?await syncColors():showWarnings(await rpc('resume'))
    if(!warning)note(pref().paused?'已暂停动效和自动联动。':'联动已恢复。')
  },
  undoWall:async()=>{
    try{nativeUpdate(await rpc('undoWall'));note('已恢复原壁纸。')}
    finally{await runtime();render(true)}
  },
  restoreAll:()=>ask('恢复原貌？','将恢复景匣管理的应用配置和壁纸，关闭登录启动与自动联动。保留主题和快捷位。','恢复原貌',()=>busy('核对并恢复设置',async()=>{
    const p=pref()
    Object.assign(p,{edge:false,outline:false,unlock:false,loginMovie:false,idle:0,paused:true,interactiveDesktop:false,background:false,follow:false,hotkey:false})
    Object.values(p.byTheme).forEach(o=>{o.rail=false})
    await save(true)
    let issues=[]
    if(S.native.startup)try{nativeUpdate(await rpc('startup',{enabled:false}))}catch(e){issues.push(e.message)}
    if(S.native.wallpaper)try{nativeUpdate(await rpc('undoWall'))}catch(e){issues.push(e.message)}
    try{const r=await rpc('restoreAll');S.links=r;issues.push(...r.warnings)}catch(e){issues.push(e.message)}
    sceneUI();render(true)
    if(issues.length)note('已完成可恢复的项目。'+issues.join('　'),true,9000)
    else note('已恢复设置。主题和编辑都已保留。')
  }))
})
Object.assign(fields,{
  defaultPhase:v=>changePhase(v),
  idle:v=>adjust(pref(),'idle',Number(v),true),
  entry:v=>adjust(options(),'entry',v),
  dockSize:v=>adjust(options(),'dockSize',Number(v)),
  scale:v=>adjust(pref(),'scale',Number(v)),
  shows:v=>adjust(pref(),'shows',v),
  display:async n=>{nativeUpdate(await rpc('monitor',{n:+n}));pref().display=S.native.display;await save();render(true)}
})
