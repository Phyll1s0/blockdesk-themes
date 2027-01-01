"use strict"
const tagIcons={browser:'globe',terminal:'square-terminal',editor:'code-xml',mail:'mail',notes:'notebook-pen',photos:'images',music:'headphones',settings:'settings',codex:'sparkles',chat:'message-circle',folder:'folder'}
const appSorts={smart:'快捷位优先',name:'名称',group:'分类',recent:'最近打开',run:'运行中优先'}
const inventoryName=()=>transit()?'应用仓库':'应用图鉴'
const isFav=id=>pref().fav.includes(id)
function defaultPins(){
  const list=S.apps,used=new Set()
  function get(key,match,role){
    const candidates=list.filter(x=>!used.has(x.id))
    const app=candidates.find(x=>x.id===key)||candidates.find(x=>match&&match.test(x.name))||candidates.find(x=>role&&x.tag===role)
    if(app)used.add(app.id)
    return app?.id||null
  }
  const pins=[get('',/^(Microsoft Edge|Google Chrome|Firefox)$/i,'browser'),get('',/^Codex$/i,'codex'),
    get('',/^(Visual Studio Code|Cursor)$/i,'editor'),get('powershell'),get('notepad'),
    get('paint',/^(照片|Microsoft 照片|画图|Photos|PixPin)$/i,'photos'),get('',/^(媒体播放器|网易云音乐|QQ音乐|Spotify|Windows Media Player)$/i,'music'),get('settings')]
  return pins.map(x=>x||get('',/^(邮件|Outlook)$/i,'mail')||get('calculator')||get('explorer')||null)
}
function currentPins(){
  const o=options()
  if(!Array.isArray(o.pins)&&S.apps.length)o.pins=defaultPins()
  return o.pins||Array(8).fill(null)
}
async function scanApps(){
  if(S.scanning)return
  S.scanning=true
  try{
    const list=await rpc('scan')
    S.apps=list
    S.appMap=new Map(list.map(a=>[a.id,a]))
    S.running=new Set(await rpc('running'))
    currentPins()
    await save(true)
  }finally{
    S.scanning=false;drawDock()
    if(S.page==='apps')render(true)
    if(S.page==='wheel')render(true)
  }
}
function iconFor(a,pack=true){
  if(!a)return ''
  const themed=pack&&a.tag&&barPrefs().appIcons!=='system'&&art(a.tag)
  return img(themed||a.icon,themed?'themeIcon':'systemIcon')||
    `<span class="glyph">${svg(tagIcons[a.tag]||'app-window',24)}</span>`
}
function liveClass(id){return S.running.has(id)?' running':''}
function slot(id,index,wheel=false){
  const app=currentApp(id),empty=!app,missing=!!id&&!app
  let label=app?.name||(S.scanning?'读取中…':missing?'应用已移走 · 重新选择':'添加应用')
  let ico=S.scanning&&!app?svg('loader-circle',18,'spin'):app?iconFor(app):svg(missing?'replace':'plus',21)
  return `<button class="slot ${empty?'vacant':(!art(app.tag)||barPrefs().appIcons==='system')&&art('plate')?'plate':''}${liveClass(id)}"
    ${action('slot',index)} data-item="${esc(id)}" data-slot="${index}" data-tip="${esc(label)}" draggable="${!!app&&!wheel}" aria-label="快捷位 ${index+1}，${esc(label)}">
    ${ico}${wheel?'<small>'+String(index+1)+'</small>':''}</button>`
}
function drawDock(){
  if(!scene())return
  const appArt=art('grid')||layer('launcher').assets?.icon
  const filesArt=art('folder')
  const custom=(act,icon,title,url,val)=>`<button class="slot" data-tip="${esc(title)}" aria-label="${esc(title)}" ${action(act,val)}>${img(url)||'<span class="glyph">'+svg(icon,24)+'</span>'}</button>`
  $('#dock').innerHTML=`<div class="dockBody">
    ${custom('page','layout-grid',inventoryName()+' · B',appArt,'apps')}
    <i class="divide"></i>
    ${currentPins().map((id,i)=>slot(id,i)).join('')}
    <i class="divide"></i>
    ${custom('page','disc-3','快捷轮盘 · Tab',art('home'),'wheel')}
    ${custom('page','folder','文件柜 · E',filesArt,'files')}</div>`
  fitZones()
}
async function changePins(next,message=''){
  if(S.preview){note('请先启用这套主题再修改快捷位。');return}
  options().pins=next
  drawDock()
  if(S.page!=='scene')render(true)
  await save(true);if(message)note(message)
}
function place(index,id){
  if(surfaceView)return deskSend('pin',id+':'+index)
  const old=currentPins(),next=old.slice()
  const same=next.indexOf(id)
  if(id&&same>=0)next[same]=old[index]
  next[index]=id||null
  return changePins(next,id?'已更新快捷位 '+(index+1):'已清空快捷位 '+(index+1))
}
function pickSlot(index){
  if(S.preview){note('预览期间保留原来的快捷位。');return}
  S.pick={index};S.q='';S.range='全部'
  if(S.page==='apps')render()
  else go('apps',true)
}
async function launch(id,fresh=false,surface=false){
  if(!currentApp(id))return note('没有找到此应用，请刷新图鉴。',true)
  if(S.preview)return note('仅预览 · '+currentApp(id).name)
  await rpc('launch',{item:id,fresh,surface})
  pref().recent=[id,...pref().recent.filter(x=>x!==id)].slice(0,60)
  if(!surface&&S.page!=='scene')go()
  await save()
}
async function chooseApp(id){
  if(!S.pick)return launch(id)
  const task=S.pick
  S.pick=null
  if(task.zone){
    if(!options().roles)options().roles={}
    options().roles[task.zone]=id
    drawTargets();await save();note('已指定为 '+currentApp(id).name)
  }else await place(task.index,id)
  back()
}
function orderedApps(){
  const pins=currentPins(),p=pref(),order=options().sort,rank=(ids,id)=>{const n=ids.indexOf(id);return n<0?999:n}
  const q=S.q.toLocaleLowerCase().trim().split(/\s+/)
  function value(a){
    if(order==='recent')return rank(p.recent,a.id)
    if(order==='run')return S.running.has(a.id)?0:1
    if(order==='smart')return pins.includes(a.id)?pins.indexOf(a.id):S.running.has(a.id)?8:isFav(a.id)?9:10
    return 0
  }
  return S.apps.filter(a=>S.range==='全部'||a.group===S.range||(S.range==='收藏'&&isFav(a.id))||(S.range==='运行中'&&S.running.has(a.id))||(S.range==='最近'&&p.recent.includes(a.id)))
    .filter(a=>q.every(word=>(a.name+' '+a.group+' '+a.tag+' '+(a.kind==='store'?'商店':'')).toLocaleLowerCase().includes(word)))
    .sort((a,b)=>(value(a)-value(b))||(order==='group'?a.group.localeCompare(b.group,'zh-CN'):0)||a.name.localeCompare(b.name,'zh-CN'))
}
function appCells(){
  const list=orderedApps(),pins=currentPins()
  if(!list.length)return empty(S.scanning?'loader-circle':'search',S.scanning?'正在读取本机应用…':'没有匹配的应用',S.scanning?'首次载入需提取应用图标':'试试其他关键词，或从本机添加程序')
  let position=0
  return list.map(a=>{
    const index=pins.indexOf(a.id)
    return `<button class="appCell${liveClass(a.id)}" ${action('choose',a.id)} data-item="${esc(a.id)}" data-idx="${position++}" draggable="true" ${tip(a.name)}>
      <span class="appGlyph">${iconFor(a,barPrefs().appIcons==='theme')}</span><span class="appName">${esc(a.name)}</span>
      ${index>=0?'<i class="pinNum">'+(index+1)+'</i>':isFav(a.id)?svg('star',13,'star'):''}</button>`
  }).join('')
}
function appGrid(){
  const grid=$('#appGrid');if(!grid)return
  grid.innerHTML=appCells()
  $('#appCount').textContent=orderedApps().length+' 个应用'
  grid.scrollTop=0
}
pages.apps=()=>{
  const pick=S.pick,interior=launchArt(),sort=options().sort
  const groups=['全部','收藏','运行中','最近','效率','开发','影音','通讯','系统','游戏','其他']
  const heading=pick?(pick.zone?'为「'+zoneActions[pick.zone]?.[1]+'」指定应用':'为快捷位 '+(pick.index+1)+' 选择应用'):inventoryName()
  const banner=transit()?`<div class="storage" style="background-image:linear-gradient(90deg,#0c1117e8,transparent 88%),${bg(interior)}"><span>CH.${esc(scene().ui.channel||'07')}　/　STORAGE</span><b>${esc(heading)}</b></div>`:''
  const layout=layer('launcher').style?.layout
  return pageHead('layout-grid',transit()?'星港总站':heading,pick?'选择后会保存到这套主题':scene().name+' · 右键可收藏、固定或替换',
    (scene().layout?btn('go','panels-top-left','作者布局','layout'):'')+iconBtn('scan','refresh-cw','刷新本机应用')+btn('addApp','plus','添加应用'))+
    banner+`<div class="toolbar">${search('appQ','搜索名称或分类',S.q)}${sel(appSorts,sort,'sort')}<small id="appCount">${orderedApps().length} 个应用</small></div>
    <div class="appSplit"><div class="side scroll">${groups.map((g,i)=>item('group',['layout-grid','star','activity','history','briefcase-business','code-xml','headphones','message-circle','settings','gamepad-2','boxes'][i],g,g,'',g===S.range?'chosen':'')).join('')}</div>
    <div class="appGrid scroll ${layout==='list'?'list':''}" id="appGrid">${appCells()}</div></div>
    <div class="miniPin"><span>快捷位</span>${currentPins().map((id,i)=>slot(id,i)).join('')}<span class="grow"></span>${pick?btn('cancelPick','','取消'):btn('page','disc-3','轮盘','wheel')}</div>`
}
pages.wheel=()=>{
  const pins=currentPins()
  return `<div class="wheelHint">${svg('disc-3',18)} 快捷轮盘 <span>·</span> 按数字启动，右键编辑</div>
  <div class="wheelShape">${pins.map((id,i)=>{
    const angle=i*Math.PI/4,app=currentApp(id)
    return `<div class="spoke" style="left:${50+39*Math.sin(angle)}%;top:${50-39*Math.cos(angle)}%">
      ${slot(id,i,true)}<span>${esc(app?.name||'选择应用')}</span></div>`
  }).join('')}
  <button class="hub" ${action('home')}>${img(layer('launcher').assets?.icon||art('mark')||'mark.png')}<span>${esc(scene().name)}</span><small>Tab　收起</small></button></div>
  <div class="row">${btn('go','layout-grid',inventoryName(),'apps')}${btn('resetPins','rotate-ccw','重排默认位')}${btn('home','x','返回')}</div>`
}
function appMenu(id,index,point){
  const app=currentApp(id)
  let out=`<h4>${esc(app?.name||(index>=0?'快捷位 '+(index+1):'应用'))}</h4>`
  if(app){
    out+=item('choose','arrow-up-right',S.running.has(id)?'切换到应用':'打开',id)+item('new','plus','新开窗口',id)+
      item('fav','star',isFav(id)?'取消收藏':'收藏',id)
    if(S.running.has(id))out+=item('stop','circle-power','关闭窗口',id,'','danger')
    out+='<hr>'
  }
  if(index>=0){
    out+=item('replace','replace',app?'替换应用':'添加应用',index)
    if(id)out+=item('clearSlot','pin-off','清空这格',index)
  }
  if(app)out+=`<h4>${index>=0?'与快捷位交换':'放入快捷位'}</h4><div class="slotNums">${currentPins().map((key,i)=>`<button class="${key===id?'chosen':''}" ${tip(currentApp(key)?.name||'空位')} ${action('pin',id+':'+i)}>${i+1}</button>`).join('')}</div>`
  popup(out,point)
}
Object.assign(acts,{
  scan:()=>busy('读取本机应用',scanApps),choose:chooseApp,new:id=>launch(id,true),stop:item=>rpc('stop',{item}),
  addApp:async()=>{
    const a=await rpc('addApp');if(!a)return
    if(!currentApp(a.id)){S.apps.push(a);S.appMap.set(a.id,a)}
    if(S.pick)return chooseApp(a.id)
    S.q=a.name;S.range='全部';render()
  },
  slot:(k,el,e)=>{
    if(S.scanning&&!currentApp(currentPins()[+k]))return
    const x=currentApp(currentPins()[+k])
    if(S.page==='apps')return pickSlot(+k)
    if(x&&!e.shiftKey)return launch(x.id)
    return pickSlot(+k)
  },
  group:k=>{S.range=k;render()},
  replace:k=>pickSlot(+k),clearSlot:k=>place(+k,null),
  pin:v=>{const [id,n]=v.split(':');return place(+n,id)},
  fav:async id=>{const p=pref();p.fav=isFav(id)?p.fav.filter(k=>k!==id):[id,...p.fav];await save();if(S.page==='apps')render(true);else note(isFav(id)?'已收藏':'已取消收藏')},
  resetPins:()=>ask('恢复默认快捷位？','当前主题的 8 个快捷位将按本机应用重新排列。','重排',()=>changePins(defaultPins(),'已恢复默认快捷位')),
  cancelPick:()=>{S.pick=null;back()}
})
fields.sort=async v=>{options().sort=v;appGrid();await save()}
const cursorPoint=e=>({left:e.clientX,bottom:e.clientY,top:e.clientY})
document.addEventListener('contextmenu',e=>{
  e.preventDefault()
  if(S.busy||!$('#movie').hidden||!S.ready)return
  const slot=e.target.closest('[data-slot]'),app=e.target.closest('.appCell'),z=e.target.closest('.target')
  if(slot||app){const id=slot?.dataset.item||app?.dataset.item;appMenu(id,slot?Number(slot.dataset.slot):currentPins().indexOf(id),cursorPoint(e))}
  else if(z)acts.bindZone(z.dataset.v,z)
  else if(S.page==='scene'){
    const mode=surfaceView?item('native','monitor-down','显示原桌面')+item('windowMode','app-window','切回窗口模式'):
      !S.preview&&!pref().paused?item('desktop','monitor-play',S.native.desktopVisible?'回到桌面':'开启互动桌面'):''
    popup(item('go','menu','主菜单','menu','Esc')+item('go','images','主题库','library','L')+item('go','map','场景地图','map','M')+
      item('editActive','pencil-line','编辑这套桌面')+'<hr>'+item('quiet','eye-off',S.hidden?'显示界面':'只看风景','','H')+
      mode+item('go','settings','设置与恢复','settings'),cursorPoint(e))
  }
})
let dragging=null
document.addEventListener('dragstart',e=>{
  const source=e.target.closest('[data-item]')
  if(!source||!source.dataset.item||S.preview){e.preventDefault();return}
  dragging=source.dataset.item;e.dataTransfer.setData('text/plain',dragging);e.dataTransfer.effectAllowed='move'
  source.classList.add('dragging')
})
document.addEventListener('dragover',e=>{
  const slot=e.target.closest('[data-slot]')
  if(slot&&dragging){e.preventDefault();slot.classList.add('over');e.dataTransfer.dropEffect='move'}
  if(!surfaceView&&!dragging&&e.dataTransfer.types.includes('Files')){e.preventDefault();e.dataTransfer.dropEffect='copy';$('#dragTarget').hidden=false}
})
document.addEventListener('dragleave',e=>{
  e.target.closest('[data-slot]')?.classList.remove('over')
  if(!e.relatedTarget)$('#dragTarget').hidden=true
})
function tidyDrag(){dragging=null;$('.dragging')?.classList.remove('dragging');$$('.over').forEach(x=>x.classList.remove('over'));$('#dragTarget').hidden=true}
document.addEventListener('dragend',tidyDrag)
document.addEventListener('drop',e=>{
  e.preventDefault()
  const slot=e.target.closest('[data-slot]'),files=[...e.dataTransfer.files]
  if(slot&&dragging)run(()=>place(+slot.dataset.slot,dragging))
  else if(!surfaceView&&files.length)run(()=>busy('正在检查主题包',async()=>{
    for(const f of files.slice(0,10)){
      if(!/\.(scenepack|blockskin)$/i.test(f.name)){note('请拖入 .scenepack 或 .blockskin 主题包。',true);continue}
      const t=await rpc('dropped',{},[f])
      if(t)imported(t)
    }
  }))
  tidyDrag()
})
events.running=ids=>{
  S.running=new Set(ids)
  $$('[data-item]').forEach(el=>el.classList.toggle('running',S.running.has(el.dataset.item)))
  if(S.page==='apps'&&S.range==='运行中')appGrid()
  if(!surfaceView&&pref().interactiveDesktop&&!S.preview)return rpc('surfaceRunning',{items:currentPins().filter(id=>S.running.has(id))})
}

const typesExt={
  pdf:'pdf',image:'png jpg jpeg heic heif tiff tif webp gif avif bmp raw dng jxl ico',text:'txt md markdown rst rtf log',document:'doc docx odt pages',
  spreadsheet:'csv tsv xls xlsx ods numbers',presentation:'ppt pptx odp key',code:'c cc cpp cs css go h hpp html java js jsx json kt lua m py rs rb swift toml ts tsx vue xml yaml yml ps1 ipynb',
  audio:'wav flac aif aiff mp3 m4a aac ogg opus',video:'mov mp4 m4v avi mkv webm',archive:'tar zip 7z rar gz bz2 xz scenepack blockskin',font:'ttf otf ttc woff woff2',
  design:'psd ai sketch fig svg eps',book:'epub mobi azw3'
}
const typeIcons={folder:'folder',pdf:'file-text',image:'file-image',text:'notebook',document:'file-text',spreadsheet:'table-2',presentation:'presentation',code:'file-code',audio:'file-audio',video:'film',archive:'file-archive',font:'type',design:'pen-tool',book:'book-open'}
const tagPaint={gray:'#a9baca',green:'#81dca8',orange:'#f49a67',red:'#fc707b',purple:'#c89cfb',blue:'#6cb7f6',yellow:'#eacb6c',none:'#d5edf9'}
const dirList={desktop:['monitor','桌面'],documents:['file-text','文档'],downloads:['download','下载'],pictures:['image','图片'],music:['headphones','音乐'],choose:['folder-open','其他目录']}
function fileType(f){return f.folder?'folder':Object.keys(typesExt).find(k=>typesExt[k].split(' ').includes(f.ext))||'other'}
function typeArt(type,theme=part('items')){
  const c=theme?.items?.[type]||{},art=theme?.images?.['icon-'+type]
  return art&&c.icon?img(art,'typeIcon'):`<span class="typeIcon" style="--hue:${safeHex(c.color,type==='folder'?'#2b819d':'#346a8b')}">${svg(typeIcons[type]||'file',29)}</span>`
}
function shownFiles(theme){
  const filt=(S.fileQ||'').trim().toLowerCase()
  return S.files.items.filter(f=>{
    const typ=fileType(f)
    return (!S.fileType||S.fileType===typ)&&[f.name,S.types[typ],theme?.items?.[typ]?.tag].join(' ').toLowerCase().includes(filt)
  })
}
function fileTiles(){
  if(!S.files)return ''
  const theme=part('items'),all=shownFiles(theme)
  return all.map(f=>{
    const type=fileType(f),r=theme?.items?.[type]||{}
    const label=r.tag?`<small class="tag" style="--tag:${tagPaint[r.tagColor]||tagPaint.none}">${esc(r.tag)}</small>`:''
    return `<button class="filetile" ${action(f.folder?'fileChild':'openFile',f.id)} ${tip(f.name+(f.folder?'':' · '+human(f.size))+' · '+f.date)}>
    ${typeArt(type)}<span class="fileName">${esc(f.name)}</span>${label}<small class="fileInfo">${f.folder?'文件夹':human(f.size)}　 ${esc(f.date)}</small></button>`
  }).join('')||empty('folder','目录里没有匹配的项目','试试其他目录或清除筛选条件。')
}
function fileGrid(){const el=$('.fileGrid');if(el)el.innerHTML=fileTiles()}
async function filePlace(place='current',item=''){
  if(S.fileLoading)return
  S.fileLoading=true
  try{
    const data=await rpc('cabinet',{place,item})
    if(data){
      S.files=data;S.fileQ='';S.fileType=''
      if(dirList[place])S.place=place
      if(S.page==='files')render()
      else go('files',true)
    }
  }finally{S.fileLoading=false}
}
pages.files=()=>{
  const dir=S.files,f=part('finder')
  if(!dir)return pageHead('folder','文件柜')+empty('folder','请选择目录')+btn('dirPlace','monitor','桌面','desktop')
  const backdrop=(dark()&&f?.images?.['finder-dark'])||f?.images?.finder||launchArt()||pic(scene())
  const list=pref().fileList
  return pageHead('folder','文件柜',dir.dir,iconBtn('dirPlace','rotate-cw','刷新','current')+btn('explorer','arrow-up-right','在资源管理器中打开'))+
    `<div class="toolbar">${dir.canUp?iconBtn('dirPlace','arrow-up','上级目录','up'):''}${search('filesQ','搜索文件、类型或标签',S.fileQ)}
      ${sel({'':'全部类型',...S.types},S.fileType,'fileType')}${iconBtn('fileList',list?'layout-grid':'list',list?'网格视图':'列表视图')}</div>
    <div class="appSplit"><div class="side scroll">${Object.entries(dirList).map(([place,[i,n]])=>item('dirPlace',i,n,place,'',(S.place||'desktop')===place?'chosen':'')).join('')}</div>
    <div class="fileScene" style="background-image:linear-gradient(#091c2c60,#071829ab),${bg(backdrop)}">
      <div class="fileGrid scroll ${list?'list':''}">${fileTiles()}</div>
    </div></div>
    <div class="footer"><small class="grow">${dir.more?'仅显示前 1000 项':dir.items.length+' 个项目'}　·　双击或按回车打开文件</small>${part('items')&&!S.preview?btn('reviewLinks','link','生成主题快捷方式'):''}${btn('editRules','tags','编辑图标与标签')}</div>`
}
function linkChoices(){
  const t=part('items')
  if(!t||!S.files)return []
  return shownFiles(t).filter(f=>f.canLink&&t.items?.[fileType(f)])
}
pages.fileLinks=()=>{
  const t=part('items'),list=linkChoices()
  return pageHead('link','生成主题快捷方式','只在新目录创建 Windows 快捷方式，原件保持不变。')+`
    <div class="toolbar"><small class="grow">${esc(t?.name)}　·　当前目录下匹配 ${list.length} 项</small>${btn('selectLinks','check-check','选择前 100 项')}${btn('clearLinks','x','清空')}</div>
    <div class="scroll linkChoices">${list.map(f=>{
      const type=fileType(f),rule=t.items[type]
      return `<label><input type="checkbox" data-field="linkChoice" value="${f.id}" ${S.linkIds.has(f.id)?'checked':''}>${typeArt(type,t)}<span class="grow cut">${esc(f.name)}</span><small>${esc(rule.tag||S.types[type])}</small></label>`
    }).join('')||empty('folder','没有可用的项目','请选择其他目录或调整类型筛选。')}</div>
    <div class="footer"><small class="grow">仅供本机使用。请保留输出目录中的图标文件夹。</small>${btn('makeLinks','folder-plus','创建 '+S.linkIds.size+' 个快捷方式','','primary')}</div>`
}
fields.linkChoice=(id,el)=>{
  if(!el.checked)S.linkIds.delete(id)
  else if(S.linkIds.size<100)S.linkIds.add(id)
  else note('每次最多选择 100 项。')
  render(true)
}
Object.assign(acts,{
  reviewLinks:()=>{S.linkIds=new Set();go('fileLinks',true)},
  selectLinks:()=>{S.linkIds=new Set(linkChoices().slice(0,100).map(f=>f.id));render(true)},
  clearLinks:()=>{S.linkIds.clear();render(true)},
  makeLinks:async()=>{
    const rows=linkChoices().filter(f=>S.linkIds.has(f.id)).map(f=>({id:f.id,type:fileType(f)}))
    if(!rows.length)return note('请先勾选要创建快捷方式的项目。')
    const count=await busy('正在生成图标与快捷方式',()=>rpc('fileLinks',{rows,key:part('items').key}))
    if(count){back();note('已创建 '+count+' 个快捷方式，原件保持不变。')}
    return count
  }
})
fields.fileType=v=>{S.fileType=v;fileGrid()}
Object.assign(acts,{
  dirPlace:p=>filePlace(p),fileChild:item=>filePlace('child',item),
  openFile:(item,el,e)=>{
    if(e?.detail>0&&e.detail!==2){el.focus();return}
    return S.preview?note('仅预览，未打开文件。'):rpc('openFile',{item})
  },
  explorer:()=>rpc('folder'),editRules:()=>beginEdit(part('items')||scene(),'items'),
  fileList:()=>{pref().fileList=!pref().fileList;render();return save()}
})
// v5 structure is data only. The layout can request a host action, never an executable path.
function layoutNode(n,t){
  const type=n.type,role=n.role||'',style=`${n.expand?'flex:1;':''}align-self:${({start:'flex-start',end:'flex-end',fill:'stretch',center:'center'})[n.align]||'auto'};`
  const isLabel=n.type==='label'
  if(type==='row'||type==='column')return `<div class="layoutBox ${type}" style="${style}gap:${n.gap||0}px;padding:${n.padding||0}px">${n.children.map(x=>layoutNode(x,t)).join('')}</div>`
  if(type==='spacer')return `<i style="${style}"></i>`
  if(type==='image')return `<span class="layoutImage" style="${style}width:${n.width}px;height:${n.height}px">${img(t.images[n.asset])}</span>`
  if(isLabel){
    const value=n.text||({'world.name':t.name,'world.phase':phases[S.layoutPhase||S.phase][1],'clock.local':clockString(new Date()),'workspace.active':String(S.layoutSpace||1)})[n.bind]
    return `<span class="layoutText ${esc(role)}" style="${style}">${esc(value)}</span>`
  }
  if(type==='search')return search('layoutQ',n.label)
  if(type==='button')return `<button ${action('layoutAction',JSON.stringify(n.action))} class="btn" style="${style}">${n.icon?img(t.images[n.icon]):''}${esc(n.label)}</button>`
  if(type==='collection')return `<div class="layoutCollection scroll ${n.arrangement==='list'?'list':''}" style="${style}--columns:${n.columns||4}">${S.apps.map(a=>`<button ${action('layoutApp',a.id)}>${iconFor(a,false)}<span class="cut">${esc(a.name)}</span></button>`).join('')}</div>`
  return ''
}
function layoutFilter(q){$$('.layoutCollection button').forEach(el=>el.hidden=!el.innerText.toLowerCase().includes(q.toLowerCase()))}
function layoutSurface(s,t){
  const style=s.style||{},palette=t.palette[look()]
  const vars=Object.entries(style.colors||{}).map(([k,v])=>'--layout-'+k+':'+safeHex(palette[v]||v)).join(';')
  return `<div class="layoutSurface ${s.presentation}" style="--w:${s.width}px;--h:${s.height}px;border-radius:${style.radius??12}px;border-width:${style.border??1}px;${vars}">${layoutNode(s.root,t)}</div>`
}
pages.layout=()=>{
  const t=lookup(S.layoutKey)||scene(),ui=t.layout
  if(!ui)return pageHead('panels-top-left','布局')+empty('panels-top-left','这套主题没有专属布局。')
  const side=Object.values(ui.surfaces).find(s=>s.presentation==='edge')
  const s=ui.surfaces[S.layoutWindow]||ui.surfaces[ui.entry]
  return pageHead('panels-top-left',t.name+' · 布局预览','v5 的专属窗口和边栏仅在这里试用。工作区为预览，不切换系统桌面。')+
    `<div class="layoutPreview ${side.edge}" style="background-image:${bg(pic(t,S.layoutPhase||S.phase))}">${layoutSurface(s,t)}${layoutSurface(side,t)}</div>`
}
Object.assign(acts,{
  layoutPreview:k=>{S.layoutKey=k;S.layoutWindow='';S.layoutPhase='';S.layoutSpace=1;go('layout',true)},
  layoutApp:id=>note('布局预览 · '+(currentApp(id)?.name||'')),
  layoutAction:v=>{
    const a=JSON.parse(v)
    if(a.id==='open')S.layoutWindow=a.surface
    if(a.id==='close')return back()
    if(a.id==='preview_phase')S.layoutPhase=a.phase
    if(a.id==='follow_clock')S.layoutPhase=modeAt(lookup(S.layoutKey)||scene())
    if(a.id==='terminal')return note('布局预览 · 打开终端')
    if(a.id==='workspace'){S.layoutSpace=a.number;note('预览工作区 '+a.number)}
    render()
  }
})
