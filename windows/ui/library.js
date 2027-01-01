"use strict"
function paletteStrip(t,mode='dark'){
  const sw=t.palette?.[mode]||{}
  return `<div class="colors">${['base','surface','ink','accent','signal'].map(k=>`<i style="background-color:${safeHex(sw[k])}"></i>`).join('')}</div>`
}
function chips(t){
  return t.components.map(k=>`<span class="chip" ${tip(components[k]?.[1])}>${svg(components[k]?.[0],15)}</span>`).join('')
}
function wallpaper(t,phase=S.phase){
  return pic(t,phase)?img(pic(t,phase)):`<div class="swatchPic" style="background:linear-gradient(137deg,${safeHex(t.palette.dark.base)},${safeHex(t.palette.dark.surface)})">${paletteStrip(t)}</div>`
}
function gallery(){
  const q=(S.themeQ||'').toLocaleLowerCase().trim()
  const themes=S.themes.filter(t=>(!S.personal||!t.builtin)&&(!q||[t.name,t.author,t.components.map(k=>components[k]?.[1]).join(' ')].join(' ').toLowerCase().includes(q)))
  return themes.map(t=>{
    const on=pref().active===t.key
    return `<article class="worldCard ${on?'activeWorld':''}">
        <button class="worldPreview" ${action('detail',t.key)} ${tip(t.name+' · 查看组件')}>${wallpaper(t,phaseAt(t))}
        ${on?'<span class="isActive">'+svg('check',14)+'使用中</span>':''}
        <span class="worldCaption"><b>${esc(t.name)}</b>${paletteStrip(t)}</span></button>
        <div class="worldInfo"><small>${t.builtin?'内置':'本机'}　·　${t.components.length} 项组件　·　v${esc(t.version)}</small>
        <div class="row">${t.components.includes('desktop')?btn('preview','eye','预览',t.key):btn('detail','layers','组件',t.key)}
        ${on?btn('detail','settings-2','管理',t.key,'soft'):btn('apply','',t.blocked.length?'查看':'切换',t.key,'primary')}
        <span class="grow"></span>${iconBtn('worldMore','ellipsis','更多操作',t.key)}</div></div>
      </article>`
  }).join('')||empty('package','没有匹配的主题','可以导入 .scenepack，或从一张照片开始创作。')
}
function libraryGrid(){const g=$('.gallery');if(g)g.innerHTML=gallery()}
pages.library=()=>pageHead('images','主题库',S.themes.length+' 套主题 · 支持拖入 .scenepack 和 .blockskin',
    btn('import','download','导入主题')+btn('newDraft','plus','做主题','','primary'))+
  `<div class="toolbar"><div class="tabs">${[false,true].map(v=>`<button class="${!!S.personal===v?'chosen':''}" ${action('personal',v?'1':'')}>${v?'我的收藏':'全部主题'}</button>`).join('')}</div>
  ${search('themesQ','按名称、作者或组件查找',S.themeQ)}${iconBtn('history','history','切换历史')}${iconBtn('special','folder-open','打开主题目录','themes')}</div>
  <div class="gallery scroll">${gallery()}</div>
  <div class="footer">${iconBtn('special','globe','打开在线主题馆','gallery')}<small class="grow">${S.warnings.length?esc(S.warnings[0]):'导入后只收藏，启用前可以预览。主题包不会运行程序。'}</small>
  ${pref().history.length?btn('undo','undo-2','撤销切换'):''}${btn('folderMake','folder-plus','从文件夹制作')}</div>`
function openDetails(key){
  const t=lookup(key)
  if(!t)return
  S.selected=t.key;S.partTab=t.components.includes('desktop')?'desktop':t.components[0]
  S.checks=copy(options(t).checked||t.components)
  S.detailOpen=true;go('detail',true);S.detailOpen=false
}
function imported(t){
  const i=S.themes.findIndex(v=>v.key===t.key)
  if(i>=0)S.themes[i]=t
  else S.themes.push(t)
  S.personal=false;S.themeQ=''
  go('library')
  openDetails(t.key)
  note(i<0?'检查通过，已收藏「'+t.name+'」':'这套主题已在库中。')
}
function preview(key){
  const t=lookup(key)
  if(!t||!t.components.includes('desktop'))return openDetails(key)
  if(S.page==='studio'&&S.draft?.dirty)return note('请先保存或退出创作台。',true)
  if(S.preview)leavePreview()
  S.livePrefs=S.prefs;S.prefs=copy(S.prefs)
  S.previewOptions=copy(options(t));S.preview=key
  go();sceneUI();tuner()
}
function leavePreview(){
  if(S.livePrefs)S.prefs=S.livePrefs
  S.livePrefs=null
  S.preview='';S.previewOptions=null
}
function finishPreview(toLibrary=true){
  leavePreview()
  sceneUI();go(toLibrary?'library':'scene')
}
function recordHistory(){
  const p=pref()
  const old={active:p.active,sources:copy(p.sources),time:Date.now()}
  if(!p.history[0]||JSON.stringify(p.history[0].sources)!==JSON.stringify(old.sources))p.history.unshift(old)
  p.history=p.history.slice(0,24)
}
async function apply(key,how='saved'){
  const t=lookup(key)
  if(!t)return
  if(S.page==='studio'&&S.draft?.dirty)return note('请先保存或退出创作台。',true)
  if(t.blocked.length){openDetails(t.key);note('这套主题有当前系统不支持的必需项，可收藏或预览。',true);return}
  if(typeof how!=='string')how='saved'
  const previewMode=S.preview===t.key?S.previewOptions?.phase:null
  leavePreview()
  const p=pref(),old=p.active,wasPaused=p.paused
  const o=options(t)
  const chosen=how==='checked'?S.checks:how==='desktop'?['desktop','bars']:how==='linked'?['desktop','bars','finder','apps','terminal']:how==='all'?t.components:o.checked||t.components
  const use=t.components.filter(k=>chosen.includes(k))
  if(!use.length)return note('请选择至少一个组件。',true)
  recordHistory()
  if(use.includes('desktop')){
    p.active=t.key
    if((how==='saved'||how==='all'||how==='linked'||how==='desktop')&&!t.components.includes('bars'))delete p.sources.bars
    if(how==='all'||how==='linked'||(how==='saved'&&!o.checked)){
      for(const k of ['finder','items','terminal','apps','chrome'])if(!t.components.includes(k))delete p.sources[k]
    }
  }
  for(const k of use)p.sources[k]=t.key
  if(how==='checked')o.checked=copy(use)
  if(how==='all')delete o.checked
  if(previewMode)o.phase=previewMode
  p.paused=false;S.selected=t.key
  currentPins();sceneUI();go(use.includes('desktop')&&options().entry==='apps'?'apps':'scene')
  await save(true)
  if(old!==p.active)tuner()
  const warning=wasPaused&&!p.follow?showWarnings(await rpc('resume')):await syncColors()
  if(!warning)note('已启用「'+t.name+'」的 '+use.length+' 项组件')
}
async function undo(index=0){
  if(S.preview)finishPreview(false)
  const p=pref(),row=p.history[Number(index)||0]
  if(!row||!lookup(row.active))return note('这套主题已被移除。',true)
  p.history.splice(0,Number(index)+1||1)
  p.active=row.active;p.sources=copy(row.sources);S.selected=p.active
  sceneUI();go();await save(true);await syncColors()
  note('已回到「'+scene().name+'」')
}
function partPanel(t,k){
  const [icon,name]=components[k]||['box',k]
  const c=part(k)
  const desc={
    desktop:'可设为互动桌面，跟随本机时间切换昼夜。更换 Windows 静态壁纸需单独确认。',
    bars:'使用包内图案装饰景匣顶部、快捷栏和应用图标。Windows 任务栏保持原样。',
    finder:'日夜背景用于景匣文件柜，可浏览本机目录、搜索并打开文件。',
    items:'在文件柜按类型显示图标和标签，不改动原文件。',
    terminal:'Windows Terminal 接入后可在新窗口查看背景和配色。',
    apps:'仅已接入的应用会跟随。Codex 与 Slack 通过复制主题代码使用。',
    chrome:'导出独立的 Chrome 主题，需在浏览器中手动加载。',
    lock:'在景匣前台空闲时循环播放。Windows 安全锁屏和登录仍由系统管理。',
    entry:'解锁或登录后播放一次。请在「动画」里开启相应选项。'
  }
  let preview=''
  if(k==='desktop')preview=`<div class="mainShot">${wallpaper(t,phaseAt(t))}</div>`
  if(k==='bars')preview=`<div class="barsPreview"><div>${Object.entries(t.images).filter(([n])=>/^bar-(grid|home|music|folder|browser|mail|notes|codex|photos|terminal|editor|settings)$/.test(n)).slice(0,7).map(([,v])=>img(v)).join('')||svg('dock',54)}</div>${img(art('dock',t)||layer('dock',t).assets?.frame)}</div>`
  if(k==='apps')preview=`<div class="samples">${['light','dark'].map(l=>colorSample(t,l)).join('')}</div>`
  if(k==='finder')preview=`<div class="mainShot">${img((dark()&&t.images['finder-dark'])||t.images.finder)}</div>`
  if(k==='items')preview=`<div class="typeSample">${Object.entries(t.items).map(([typ,r])=>`<span>${typeArt(typ,t)}<small>${esc(S.types[typ])}</small></span>`).join('')}</div>`
  if(['terminal','chrome'].includes(k))preview=`<div class="mainShot">${img(t.images[k])}</div>`
  if(['lock','entry'].includes(k))preview=`<button class="mainShot playShot" ${action('mediaPreview',k)}>${wallpaper(t)}<span>${svg('circle-play',36)}播放预览</span></button>`
  const control=k==='desktop'?btn('preview','eye','仅预览',t.key)+btn('wall','monitor','设为静态壁纸',t.key):
    k==='apps'||k==='terminal'?btn('go','palette','应用配色','links'):k==='chrome'?btn('chrome','download','导出 Chrome 主题',t.key):
    k==='lock'||k==='entry'?btn('go','film','动画设置','motion'):''
  return `<div class="partTop"><b>${svg(icon,18)}　${esc(name)}</b><small>${c?'当前来自 '+esc(c.name):'未启用'}</small></div>${preview}<p>${esc(desc[k])}</p><div class="row wrap">${control}
    ${t.layout&&k==='desktop'?btn('layoutPreview','panels-top-left','布局预览',t.key):''}</div>`
}
pages.detail=()=>{
  const t=selected()
  if(!S.checks||S.detailKey!==t.key){S.checks=copy(options(t).checked||t.components);S.detailKey=t.key}
  if(!t.components.includes(S.partTab))S.partTab=t.components[0]
  return pageHead('layers',t.name,`${t.builtin?'内置':t.author||'本机'}　·　v${t.version}　·　${t.format}　·　${human(t.size)}`,
    btn('edit','pencil','调整主题',t.key)+btn('exportView','share-2','导出',t.key))+
    `<div class="partBody scroll"><div class="parts"><div class="partTop"><h3>自己选组件</h3><button class="textBtn" ${action('checkAll')}>${S.checks.length===t.components.length?'取消全选':'全选'}</button></div>
      ${Object.entries(components).filter(([k])=>t.components.includes(k)).map(([k,[i,name]])=>
      `<div class="partLine ${S.partTab===k?'chosen':''}"><input type="checkbox" data-field="component" value="${k}" aria-label="选择${name}" ${S.checks.includes(k)?'checked':''}>
      <button class="mi" ${action('partTab',k)}>${svg(i,17)}<span>${esc(name)}</span>${svg('chevron-right',14)}</button></div>`).join('')}
      <small>勾选后点「只改所选」，会记住这套主题的选择。</small></div>
      <div class="partView">${partPanel(t,S.partTab)}${t.blocked.length?'<p class="warn">必需项 '+esc(t.blocked.join('、'))+' 仅可预览，已保留原包。</p>':''}</div></div>
      <div class="footer wrap">${btn('page','bookmark','只收藏','library')}<div class="grow"></div>
      ${t.blocked.length?'':(t.components.includes('desktop')?btn('onlyDesktop','','仅换桌面',t.key)+btn('linked','','联动换装',t.key):'')+btn('checked','check','只改所选',t.key)+btn('allParts','layers','一键启用',t.key,'primary')}</div>`
}
pages.history=()=>pageHead('history','切换历史','本机保留最近 24 次场景与组件组合')+`<div class="scroll sheet">${pref().history.map((entry,i)=>{
  const t=lookup(entry.active)
  return !t?'':`<div class="option">${img(pic(t),'thumb')}<div class="grow"><b>${esc(t.name)}</b><small>${esc(new Date(entry.time).toLocaleString('zh-CN'))} · ${Object.keys(entry.sources).length} 项组件</small></div>${btn('undo','undo-2','回到这里',i)}</div>`
}).join('')||empty('history','尚未切换主题')}</div>`
pages.export=()=>{
  const t=selected(),m=S.exportMode||'full'
  const formats={full:['完整原包','保留原始版本、视频与布局，逐字节复制。'],lite:['轻量版','去掉待机和进入视频，保留其他组件。'],colors:['仅配色','生成可单独导入的日夜配色包。'],subset:['选择组件','仅分享勾选的内容。包含桌面时保留扩展布局。']}
  if(t.images.lock&&S.canClip)formats.clip=['原画短片','保留原始视频编码和分辨率，按所选时长截取待机影片开头。']
  return pageHead('share-2','导出主题',t.name+' · 原件 '+human(t.size))+
    `<div class="scroll sheet">${Object.entries(formats).map(([k,[name,tip]])=>`<button class="radioRow" ${action('exportMode',k)}>${svg(k===m?'circle-dot':'circle',19)}<div class="grow"><b>${name}</b><small>${tip}</small></div></button>`).join('')}
    ${m==='subset'?`<div class="subparts">${t.components.map(k=>`<label><input type="checkbox" data-field="exportPart" value="${k}" ${S.exportSet.includes(k)?'checked':''}>${components[k][1]}</label>`).join('')}</div>`:''}
    ${m==='clip'?row('保留时长','较短的片段会保留全长。',sel({5:'5 秒',10:'10 秒',15:'15 秒',30:'30 秒'},S.seconds||15,'seconds')):''}
    <small>只导出主题素材。个人快捷位、应用列表、文件路径和备份留在本机。分享前请核对素材授权。</small></div>
    <div class="footer end">${btn('back','','返回')}${btn('doExport','download','保存 .scenepack','','primary')}</div>`
}

function removeWorld(key){
  const p=pref(),t=lookup(key)
  if(!t||t.builtin)return
  if(p.active===key||Object.values(p.sources).includes(key))return note('仍有组件正在使用。请先切换或在设置中解除关联。',true)
  ask('移除「'+t.name+'」？','将把主题包移到本机的已移除目录，可再次导入。','移除',()=>busy('移除收藏',async()=>{
    await rpc('remove',{key})
    S.themes=S.themes.filter(x=>x.key!==key)
    p.history=p.history.filter(r=>!Object.values(r.sources).includes(key)&&r.active!==key)
    await save();go('library');note('已移到「已移除」')
  }))
}
function toggleIn(list,key,on){
  const pos=list.indexOf(key)
  if(on&&pos<0)list.push(key)
  if(!on&&pos>=0)list.splice(pos,1)
}
fields.component=(k,el)=>toggleIn(S.checks,k,el.checked)
fields.seconds=v=>{S.seconds=Number(v)}
fields.exportPart=(k,el)=>toggleIn(S.exportSet,k,el.checked)
Object.assign(acts,{
  detail:openDetails,preview,apply,undo,cancelPreview:()=>finishPreview(),personal:v=>{S.personal=!!v;render()},
  worldMore:(key,el)=>{
    const t=lookup(key)
    popup(item('detail','layers','主题组件',key)+item('edit','pencil','调整主题',key)+item('exportView','share-2','导出副本',key)+
      (t.cover?.day?item('saveImage','image-down','保存当前时段图片',key)+item('link','link','创建快捷方式',key):'')+
      (!t.builtin?'<hr>'+item('removeTheme','trash-2','从库中移除',key,'','danger'):''),el)
  },
  link:async key=>{if(await rpc('link',{key,name:lookup(key).name}))note('已保存主题入口。')},
  saveImage:async key=>{const t=lookup(key);if(await rpc('saveImage',{key,phase:phaseAt(t),name:t.name+'-'+phaseAt(t)}))note('已另存 PNG 图片。')},
  partTab:k=>{S.partTab=k;render(true)},history:()=>go('history',true),
  checkAll:()=>{S.checks=S.checks.length===selected().components.length?[]:copy(selected().components);render(true)},
  onlyDesktop:key=>apply(key,'desktop'),linked:key=>apply(key,'linked'),checked:key=>apply(key,'checked'),allParts:key=>apply(key,'all'),
  exportView:key=>{S.selected=key;S.exportSet=copy(selected().components);S.exportMode='full';go('export',true)},
  exportMode:k=>{S.exportMode=k;render(true)},
  removeTheme:removeWorld,
  doExport:()=>busy('正在生成并核对副本',async()=>{
    const t=selected(),mode=S.exportMode
    if(mode==='subset'&&!S.exportSet.length)throw Error('请勾选至少一项组件。')
    const result=await rpc('export',{name:t.name+(mode==='full'?'':'-'+mode),key:t.key,mode,seconds:S.seconds||15,parts:S.exportSet})
    if(result)note('已导出并校验 · '+human(result.size))
  }),
  import:()=>busy('检查主题包',async()=>{const t=await rpc('pickTheme');if(t)imported(t)}),
  folderMake:()=>busy('核对文件夹内的素材',async()=>{const t=await rpc('folderMake');if(t)imported(t)}),
  chrome:async key=>{const t=lookup(key)||part('chrome')||scene();if(await rpc('chrome',{key:t.key,phase:S.phase}))note('已导出主题。请在 Chrome 的扩展程序页面加载解压缩的扩展。',false,5300)},
  wall:async key=>{const t=lookup(key)||scene();const n=await rpc('wall',{key:t.key,phase:phaseAt(t)});if(n){nativeUpdate(n);note('已更改此屏的静态壁纸，可在设置中恢复。');if(S.page==='settings')render(true)}},
  edit:key=>beginEdit(lookup(key)),newDraft:()=>beginEdit()
})
