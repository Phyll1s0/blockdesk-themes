"use strict"
// All edits are drafts. Saving creates and validates a separate archive.
const editorTabs={scene:['image','场景'],zones:['scan-line','热点'],tuning:['sparkles','动效'],colors:['palette','配色'],bars:['dock','上下栏'],items:['tags','文件外观'],media:['film','背景与影片']}
const barSlots={top:'上沿',mark:'徽记',dock:'快捷栏',plate:'底板',slot:'物品格',hover:'悬停',selected:'选中',running:'运行指示',active:'活跃指示',folder:'文件夹',home:'主页',grid:'图鉴',fold:'收起',unfold:'展开',browser:'浏览器',editor:'编辑器',codex:'助手',terminal:'终端',mail:'邮件',music:'音乐',notes:'笔记',photos:'照片',settings:'设置'}
const paletteNames={base:'底色',surface:'面板',accent:'强调色',signal:'提示色',ink:'文字'}
const editorModes={light:'浅色',dark:'深色'}
const appearDefault={enabled:true,dockSize:0,tuning:{look:'auto',style:'mixed',density:1,speed:1,ripple:true,glow:true}}
const authorDefault={dawn:'05:30',day:'08:00',dusk:'17:00',night:'20:00'}
const primaryZone={action:'light',rect:[.75,.16,.115,.15]}
const inputName=(key,phase)=>key==='bar'||key==='icon'?key+'-'+phase:key
let grip=null
function beginEdit(t=null,tab='scene'){
  if(S.draft?.dirty){ask('重新打开创作台？','当前还未保存，重新打开将放弃这次编辑。','放弃改动',()=>{S.draft=null;run(()=>rpc('discardInputs'));beginEdit(t,tab)});return}
  if(S.preview)finishPreview(false)
  S.draft={
    base:t,tab,name:t?(t.name.slice(0,29)+' · 副本'):'我的新场景',dirty:false,
    appearance:copy(t?.settings?.tuning?t.settings:appearDefault),
    zones:copy(t?.zones?.length?t.zones:[primaryZone]),zone:0,draw:false,probe:false,
    palette:copy(t?.palette||scene().palette),contrast:copy(t?.contrast||scene().contrast),
    schedule:copy(t?.schedule||authorDefault),bars:copy(t?.bars||{}),items:copy(t?.items||{}),
    inputs:{},phase:t?phaseAt(t):'day',bar:'mark',dark:false,type:'folder',mode:'dark',role:'general',
    customClock:false,noLock:false,noEntry:false
  }
  go('studio',true)
}
function artSource(k){
  const d=S.draft
  if(d.inputs[k])return d.inputs[k].src
  if(['lock','entry'].includes(k)&&d[k==='lock'?'noLock':'noEntry'])return ''
  if(k in phases)return d.base?.cover?.[k]||''
  return d.base?.images?.[k]||''
}
function canvasURL(d){
  const p=d.phase
  return artSource(p)||((p==='dusk'||p==='night')&&artSource('night'))||artSource('day')
}
function editField(id,value,type='text',extra=''){
  return `<input type="${type}" data-field="${id}" value="${esc(value)}" ${extra}>`
}
function chooseInput(key,title,video=false){
  const d=S.draft,x=d.inputs[key],url=artSource(key)
  const info=x?x.name+(x.width?' · '+x.width+'×'+x.height:''):url?'使用原素材':'未设置'
  return `<div class="assetRow"><button class="asset" ${action('pickInput',key)} ${tip('选择'+title)}>${url&&!video?img(url):svg(video?'film':'image-plus',20)}</button>
    <button class="grow assetName" ${action('pickInput',key)}><b>${esc(title)}</b><small>${esc(info)}</small></button>
    ${x?iconBtn('revertInput','undo-2','撤销更换',key):iconBtn('pickInput',url?'replace':'plus',url?'替换':'选择',key)}</div>`
}
function editorPhase(){
  return `<div class="tabs phaseTabs">${Object.entries(phases).map(([k,[i,n]])=>`<button class="${k===S.draft.phase?'chosen':''}" ${action('editPhase',k)}>${svg(i,14)}${n}</button>`).join('')}</div>`
}
function pictureEditor(){
  const d=S.draft,url=canvasURL(d)
  const showZones=d.tab==='zones'
  return `<div class="artStage"><div class="row between">${editorPhase()}${showZones?btn('probe',d.probe?'pencil':'mouse-pointer-click',d.probe?'结束测试':'测试点击','',d.probe?'primary':''):''}</div>
  <div id="artBox">${url?`<div id="artArea">${img(url,'artPhoto')}<div id="zoneArea" class="${showZones?'enabled':''} ${d.probe?'probing':''} ${d.draw?'drawing':''}"></div></div>`:
    `<button class="dropArt" ${action('pickInput','day')}>${svg('image-plus',34)}<b>选择白天背景</b><small>横向 PNG、JPEG 或 BMP，至少 640 × 360</small></button>`}</div>
  <div class="stageFoot">${showZones?
    `<small class="grow">${d.probe?'点击蓝框测试动作，不会启动应用。':d.draw?'拖动鼠标画一个框，避开已有热点。':'拖动热点移动，拖动右下角调整大小。'}</small>${btn('drawZone','square-dashed-mouse-pointer',d.draw?'取消绘制':'绘制热点','',d.draw?'soft':'')}`:
    `<small class="grow">${esc(d.inputs[d.phase]?.name||({'day':'白天主图','dawn':'未设清晨图时沿用白天','dusk':'未设黄昏图时沿用夜晚','night':'没有夜景时沿用白天'})[d.phase])}</small>${btn('pickInput','image-plus','选择'+phases[d.phase][1]+'图',d.phase)}`}</div></div>`
}
function picturePane(){
  const d=S.draft
  return `<h3>场景图片</h3>${['day','night','dawn','dusk'].map(k=>chooseInput(k,phases[k][1])).join('')}
    <p>夜景和白天图要同尺寸。只做配色时可以不放图片。添加清晨、黄昏或自定义时间会使用四时段主题。</p>
    <h3>自动切换时间</h3><div class="hours">${Object.entries(phases).map(([k,[i,n]])=>`<label>${svg(i,14)}${n}${editField('hour-'+k,d.schedule[k],'time','required')}</label>`).join('')}</div>`
}
function zonePane(){
  const d=S.draft,z=d.zones[d.zone]
  return `<div class="row between"><h3>热点 · ${d.zones.length} / 16</h3>${iconBtn('addZone','plus','添加一个热点')}</div>
    <div class="zoneList">${d.zones.map((x,i)=>`<button ${action('zoneIndex',i)} class="${i===d.zone?'chosen':''}">${pad(i+1)}　${esc(zoneActions[x.action]?.[1])}</button>`).join('')}</div>
    ${z?`<div class="row between"><b>${pad(d.zone+1)}　点击动作</b>${iconBtn('deleteZone','trash-2','删除热点','','danger')}</div>
    ${sel(Object.fromEntries(Object.entries(zoneActions).map(([k,v])=>[k,v[1]])),z.action,'zoneAction','stretch')}
    <div class="coordinates">${['左侧 %','上方 %','宽度 %','高度 %'].map((l,i)=>`<label>${l}${editField('coord'+i,(z.rect[i]*100).toFixed(1),'number','min="0" max="100" step=".1"')}</label>`).join('')}</div>`:''}
    <p>最多 16 个热点，不能重叠。带夜景的主题至少保留一个「切换昼夜」。</p>
    <p id="zoneWarn" class="warn"></p>`
}
function range(name,value,min,max,step,desc){
  return `<label class="range"><span>${desc}</span><input data-field="${name}" type="range" min="${min}" max="${max}" step="${step}" value="${value}"><output>${value}</output></label>`
}
function tuningPane(){
  const a=S.draft.appearance,t=a.tuning
  return `<h3>视觉效果</h3>${row('启用动效','',toggle('motionDraft',a.enabled,'动效','enabled'))}
    ${row('默认明暗','',sel({auto:'跟随时间',day:'白天',night:'夜晚'},t.look,'tune-look'))}
    ${row('粒子','',sel({stars:'星光',bubbles:'气泡',mixed:'混合'},t.style,'tune-style'))}
    ${range('tune-density',t.density,.25,2,.05,'密度')}${range('tune-speed',t.speed,.5,2,.05,'速度')}
    ${row('点击涟漪','',toggle('motionDraft',t.ripple,'点击涟漪','ripple'))}
    ${row('星光闪烁','',toggle('motionDraft',t.glow,'星光闪烁','glow'))}
    ${row('快捷栏大小','',sel({0:'自动',42:'42',52:'52',62:'62',72:'72'},a.dockSize,'tune-size'))}
    <p>设置会随主题导出。电池省电和减少动态效果仍按本机设置执行。</p>`
}
function draftPalette(){
  const d=S.draft
  return {...d.palette[d.mode],...d.palette.overrides?.[d.role]?.[d.mode]}
}
function paletteEditor(){
  const d=S.draft,c=draftPalette()
  return `<div class="artStage colorStage"><div class="row between"><h2>日夜配色</h2>${btn('extract','pipette','从图片取色')}</div>
    <div class="example" style="background-color:${safeHex(c.base)};color:${safeHex(c.ink)};--surface:${safeHex(c.surface)};--hi:${safeHex(c.accent)};--warm:${safeHex(c.signal)}">
    <div class="exBar">${svg('panels-top-left',19)} ${esc(d.name||'景匣')}<i></i><i></i><i></i></div>
    <div class="exBody"><aside>${svg('folder',21)}${svg('search',21)}${svg('terminal',21)}${svg('settings',21)}</aside>
    <div class="exText"><small>SCENEPACK　·　${d.mode.toUpperCase()}</small><h2>海上风平，星河入港。</h2>
    <pre><strong>const</strong> time = <em>'${phases[d.phase][1]}'</em>\n<strong>const</strong> scene = open(time)</pre>
    <span>进入场景　${svg('arrow-right',14)}</span></div></div>
    <div class="exFooter">${svg('sun',15)} 日夜配色</div></div>
    <div class="samples">${colorSample(d,'light')}${colorSample(d,'dark')}</div></div>`
}
function palettePane(){
  const d=S.draft,c=draftPalette()
  return `<h3>编辑色板</h3><div class="tabs">${Object.entries(editorModes).map(([k,name])=>`<button ${action('draftMode',k)} class="${d.mode===k?'chosen':''}">${name}</button>`).join('')}</div>
    ${row('用途','',sel({general:'通用',editor:'编辑器',terminal:'终端',reading:'阅读'},d.role,'draftRole'))}
    ${Object.entries(paletteNames).map(([k,l])=>`<label class="tone"><b>${l}</b>${editField('tone-'+k,c[k],'text','maxlength="7" spellcheck="false"')}${editField('swatch-'+k,c[k],'color')}</label>`).join('')}
    ${btn('seedColor','wand-sparkles','按强调色重建日夜色板')}
    ${d.role!=='general'?btn('resetRole','rotate-ccw','重置此用途'):''}
    <p>建议文字对比度至少 4.5 ∶ 1。应用中的单独设置优先。</p>`
}
function barsPane(){
  const d=S.draft,b=d.bars,key='bar-'+d.bar+(d.dark?'-dark':'')
  return `<h3>上下栏图案</h3>${sel(barSlots,d.bar,'barRole','stretch')}
    ${row('夜间图案','空缺时沿用日图',toggle('barDark',d.dark,'夜间图案'))}
    ${chooseInput(key,barSlots[d.bar])}
    <h3>样式</h3>
    ${row('上沿','',sel({classic:'经典',aurora:'极光',constellation:'星空',minimal:'极简'},b.top||'classic','bar-top'))}
    ${row('快捷栏','',sel({classic:'经典',glass:'玻璃',jewels:'宝石',minimal:'极简'},b.dock||'classic','bar-dock'))}
    ${row('图标来源','',sel({system:'系统图标',theme:'主题图标'},b.appIcons||'theme','bar-appIcons'))}
    ${row('运行指示','',sel({auto:'自动',dot:'圆点',dash:'短线',diamond:'菱形'},b.indicator||'auto','bar-indicator'))}
    ${row('徽记','',sel({auto:'主题',none:'隐藏',star:'星星',moon:'月亮'},b.mark||'auto','bar-mark'))}
    ${range('bar-opacity',b.opacity||96,40,100,1,'不透明度')}${range('bar-iconScale',b.iconScale||85,55,100,1,'图标大小')}`
}
function barEditor(){
  const d=S.draft,imgFor=x=>(d.dark&&artSource('bar-'+x+'-dark'))||artSource('bar-'+x)
  return `<div class="artStage"><div class="row between"><h2>图案预览</h2><small>${d.dark?'夜间':'日间'}</small></div>
    <div class="barStage" style="background-image:${bg(artSource(d.dark?'night':'day')||pic(scene()))}">
       <div class="barStageTop" style="background-image:${bg(imgFor('top'))}">${img(imgFor('mark')||'mark.png')}</div>
       <div class="barStageDock" style="background-image:${bg(imgFor('dock'))};opacity:${(d.bars.opacity||96)/100}">${['grid','folder','browser','editor','terminal','notes','music','settings'].map(k=>`<button ${action('barPick',k)} ${tip(barSlots[k])}>${img(imgFor(k))||svg(tagIcons[k]||'layout-grid',23)}</button>`).join('')}</div>
    </div><div class="barMatrix">${Object.entries(barSlots).map(([k,n])=>`<button ${action('barPick',k)} class="${d.bar===k?'chosen':''}">${img(imgFor(k))||svg('plus',18)}<span>${n}</span></button>`).join('')}</div></div>`
}
function itemEditor(){
  const d=S.draft
  return `<div class="artStage"><div class="row"><h2>文件柜预览</h2></div>
    <div class="itemStage" style="background-image:linear-gradient(#08182d55,#0b21386b),${bg(artSource('finder')||canvasURL(d)||pic(scene()))}">${Object.entries(S.types).map(([k,n])=>{
    const r=d.items[k]||{}
    return `<button class="${d.type===k?'chosen':''}" ${action('itemType',k)}>${r.icon?img(artSource('icon-'+k),'typeIcon'):typeArt(k,{items:d.items})}<b>${esc(n)}</b>${r.tag?'<small style="color:'+tagPaint[r.tagColor||'none']+'">'+esc(r.tag)+'</small>':''}</button>`
  }).join('')}</div><small>主题仅记录类型和样式，真实文件名与目录不会写入主题。</small></div>`
}
function itemPane(){
  const d=S.draft,r=d.items[d.type]||{}
  return `<h3>文件类型</h3>${sel(S.types,d.type,'itemClass','stretch')}
    ${chooseInput('icon-'+d.type,'使用图标原图')}
    ${row('生成图标颜色','选择后替换此类型原图',editField('itemColor',r.color||'#377891','color'))}
    <h3>标签</h3>${editField('itemTag',r.tag||'','text','maxlength="24" placeholder="最多 24 个字" class="stretch"')}
    ${row('标签颜色','',sel({none:'无',gray:'灰色',red:'红色',orange:'橙色',yellow:'黄色',green:'绿色',blue:'蓝色',purple:'紫色'},r.tagColor||'none','tagPaint'))}
    ${btn('noRule','rotate-ccw','清除此类型的规则')}
    <p>图标应为 128–1024 像素的正方形。图标和标签只用于景匣文件柜。</p>`
}
function mediaPane(){
  const d=S.draft
  return `<h3>背景图片</h3>${[['finder','文件柜 · 浅色'],['finder-dark','文件柜 · 深色'],['terminal','终端'],['chrome','Chrome']].map(([k,n])=>chooseInput(k,n)).join('')}
    <h3>无声影片</h3>${[['lock','待机循环'],['entry','进入动画']].map(([k,n])=>
    chooseInput(k,n,true)+(d.base?.images[k]?row('不包含'+n,'',toggle('dropMedia',d[k==='lock'?'noLock':'noEntry'],'不包含',k)):'')).join('')}
    <p>选择本机 MP4 或 MOV。建议 H.264 无声影片。进入动画 0.5–6 秒，待机至少 1 秒。</p>`
}
function mediaEditor(){
  const d=S.draft
  return `<div class="artStage"><h2>背景与影片</h2><div class="assetGrid">${['finder','finder-dark','terminal','chrome','lock','entry'].map(k=>{
    const u=artSource(k),video=['lock','entry'].includes(k)
    return `<button ${action(u&&video?'draftMovie':'pickInput',k)}>${u&&video?svg('circle-play',32):img(u)||svg('image-plus',22)}<span>${k==='finder-dark'?'文件柜 · 深色':components[k]?.[1]}</span></button>`
  }).join('')}</div><small>点击图片替换，点击播放键可以直接预览。保存新主题不会开启登录或解锁播放。</small></div>`
}
pages.studio=()=>{
  const d=S.draft
  const views={scene:[pictureEditor,picturePane],zones:[pictureEditor,zonePane],tuning:[pictureEditor,tuningPane],colors:[paletteEditor,palettePane],bars:[barEditor,barsPane],items:[itemEditor,itemPane],media:[mediaEditor,mediaPane]}
  const [main,side]=views[d.tab]
  return pageHead('pencil-line','主题创作台',d.base?'从「'+d.base.name+'」编辑副本':'从一张图或一组颜色开始',
    editField('draftName',d.name,'text','class="draftName" placeholder="主题名称" maxlength="36"')+btn('saveDraft','save','保存为新主题','','primary'))+
    `<div class="editTabs">${Object.entries(editorTabs).map(([k,[icon,n]])=>`<button class="${d.tab===k?'chosen':''}" ${action('editTab',k)}>${svg(icon,16)}${n}</button>`).join('')}</div>
    <div class="studioBody"><div class="studioMain scroll">${main()}</div><aside class="studioSide scroll">${side()}</aside></div>`
}

function onDirty(){S.draft.dirty=true}
function refreshDraft(){onDirty();render(true)}
function zoneFault(zones){
  if(!zones.length)return '必须有一个热点。'
  if(zones.length>16)return '最多 16 个热点。'
  for(let i=0;i<zones.length;i++){
    const [x,y,w,h]=zones[i].rect
    if(w<.01||h<.01||x<0||y<0||x+w>1.000001||y+h>1.000001)return '第 '+(i+1)+' 个热点越出边界或尺寸太小。'
    for(let j=0;j<i;j++){
      const [a,b,c,d]=zones[j].rect
      if(!(x>=a+c||x+w<=a||y>=b+d||y+h<=b))return '热点 '+(j+1)+' 和 '+(i+1)+' 重叠。'
    }
  }
  return ''
}
function rounded(x){return Math.round(x*10000)/10000}
function previewZones(){
  const d=S.draft,holder=$('#zoneArea')
  if(!holder||d.tab!=='zones')return
  holder.innerHTML=d.zones.map(({rect:[x,y,w,h],action:k},i)=>`<div class="zoneRect ${d.zone===i?'chosen':''}" data-zone="${i}" style="left:${x*100}%;top:${y*100}%;width:${w*100}%;height:${h*100}%"><span>${i+1} · ${esc(zoneActions[k]?.[1])}</span><i class="resize"></i></div>`).join('')
  const message=zoneFault(d.zones)
  if($('#zoneWarn'))$('#zoneWarn').textContent=message
  if(grip||document.activeElement?.dataset?.field?.startsWith('coord'))return
  d.zones[d.zone]?.rect.forEach((v,i)=>{const el=$('[data-field=coord'+i+']');if(el)el.value=(100*v).toFixed(1)})
}
function fitEditor(){
  const box=$('#artBox'),area=$('#artArea'),image=$('.artPhoto')
  if(!box||!area||!image?.naturalWidth)return
  const f=Math.min(box.clientWidth/image.naturalWidth,box.clientHeight/image.naturalHeight)
  if(f<=0)return
  area.style.width=image.naturalWidth*f+'px';area.style.height=image.naturalHeight*f+'px'
  previewZones()
}
function setupEditor(){
  const d=S.draft,image=$('.artPhoto')
  if(image){image.onload=fitEditor;if(image.complete)fitEditor()}
  const holder=$('#zoneArea')
  if(!holder||d.tab!=='zones')return
  const cursor=e=>{
    const r=holder.getBoundingClientRect()
    return [clamp((e.clientX-r.left)/r.width,0,1),clamp((e.clientY-r.top)/r.height,0,1)]
  }
  holder.onpointerdown=e=>{
    if(e.button!==0)return
    const target=e.target.closest('.zoneRect'),[x,y]=cursor(e)
    if(d.probe){note(target?'测试 · '+zoneActions[d.zones[+target.dataset.zone].action][1]:'这里没有热点');return}
    if(!target&&!d.draw)return
    e.preventDefault()
    if(d.draw){
      if(d.zones.length>=16)return note('最多添加 16 个热点。',true)
      d.zone=d.zones.length;d.zones.push({rect:[x,y,.01,.01],action:'applications'})
    }else d.zone=+target.dataset.zone
    grip={x,y,before:copy(d.zones[d.zone].rect),draw:d.draw,resize:!!e.target.closest('.resize'),moved:false}
    if(e.isTrusted)holder.setPointerCapture(e.pointerId)
    previewZones()
  }
  holder.onpointermove=e=>{
    if(!grip)return
    const [x,y]=cursor(e),[a,b,w,h]=grip.before
    const dx=x-grip.x,dy=y-grip.y
    let rect
    if(grip.draw)rect=[Math.min(a,x),Math.min(b,y),Math.abs(a-x),Math.abs(b-y)]
    else if(grip.resize)rect=[a,b,clamp(w+dx,.01,1-a),clamp(h+dy,.01,1-b)]
    else rect=[clamp(a+dx,0,1-w),clamp(b+dy,0,1-h),w,h]
    d.zones[d.zone].rect=rect.map(rounded);grip.moved=true
    previewZones()
  }
  const release=e=>{
    if(!grip)return
    const err=e.type==='pointercancel'?'已取消。':zoneFault(d.zones)
    if(err||grip.draw&&!grip.moved){
      if(grip.draw){d.zones.pop();d.zone=Math.max(0,d.zones.length-1)}
      else d.zones[d.zone].rect=grip.before
      note(err||'请拖动鼠标绘制热点。',true)
    }else if(grip.moved)onDirty()
    grip=null;d.draw=false;render(true)
  }
  holder.onpointerup=release;holder.onpointercancel=release
}
async function seedDraft(accent){
  const d=S.draft,t=await rpc('palette',{accent})
  if(d!==S.draft)return
  d.palette=t.palette;d.contrast=t.contrast;d.role='general'
  refreshDraft()
}
async function updateTone(k,value){
  const d=S.draft
  if(!/^#[a-f0-9]{6}$/i.test(value)){render(true);throw Error('请输入 #RRGGBB 格式的色号。')}
  const p=copy(d.palette)
  let here=p[d.mode]
  if(d.role!=='general'){
    p.overrides??={};p.overrides[d.role]??={};p.overrides[d.role][d.mode]??={}
    here=p.overrides[d.role][d.mode]
  }
  here[k]=value.toUpperCase()
  const info=await rpc('codes',{palette:p})
  if(d!==S.draft)return
  d.palette=p;d.contrast=info.contrast;refreshDraft()
}
function cleanRules(d){
  const all=copy(d.items)
  for(const [typ,rule] of Object.entries(all)){
    if(!rule.tag){delete rule.tag;delete rule.tagColor}
    if(!Object.keys(rule).length)delete all[typ]
  }
  return all
}
function editorInput(f,el){
  const d=S.draft;if(!d||!f)return
  if(f==='draftName'){d.name=el.value;onDirty()}
  if(f==='itemTag'){
    const rule=d.items[d.type]??={}
    if(el.value.trim())rule.tag=el.value.trim()
    else{delete rule.tag;delete rule.tagColor}
    onDirty()
  }
  if(el.type==='range'){
    const [group,name]=f.split('-')
    if(group==='tune')d.appearance.tuning[name]=+el.value
    else if(group==='bar')d.bars[name]=+el.value
    el.nextElementSibling.textContent=el.value;onDirty()
  }
}
for(const k of ['enabled','density','speed','size','style','look'])fields['tune-'+k]=v=>{
  const a=S.draft.appearance
  if(k==='size')a.dockSize=+v
  else a.tuning[k]=['density','speed'].includes(k)?+v:v
  refreshDraft()
}
for(const k of ['top','dock','appIcons','mark','indicator','opacity','iconScale'])fields['bar-'+k]=v=>{
  S.draft.bars[k]=['opacity','iconScale'].includes(k)?+v:v;refreshDraft()
}
for(const k of Object.keys(phases))fields['hour-'+k]=v=>{
  const d=S.draft;d.schedule[k]=v;d.customClock=true;onDirty()
}
for(const k of Object.keys(paletteNames))for(const prefix of ['tone-','swatch-'])fields[prefix+k]=v=>updateTone(k,v)
for(let i=0;i<4;i++)fields['coord'+i]=v=>{
  const d=S.draft,r=d.zones[d.zone].rect
  const coord=i<2?clamp(+v/100,0,1-r[i+2]):clamp(+v/100,.01,1-r[i-2])
  r[i]=rounded(coord);refreshDraft()
}
Object.assign(fields,{
  zoneAction:v=>{const d=S.draft;d.zones[d.zone].action=v;refreshDraft()},
  draftRole:v=>{S.draft.role=v;render(true)},
  barRole:v=>{S.draft.bar=v;render(true)},
  itemClass:v=>{S.draft.type=v;render(true)},
  itemTag:()=>refreshDraft(),
  itemColor:v=>{
    const d=S.draft,r=d.items[d.type]??={}
    delete d.inputs['icon-'+d.type];delete r.icon;r.color=v.toUpperCase();refreshDraft()
  },
  tagPaint:v=>{
    const d=S.draft,r=d.items[d.type]??={}
    r.tagColor=v
    if(!r.tag)r.tag=S.types[d.type]
    refreshDraft()
  }
})
function addZone(){
  const d=S.draft
  for(let y=.08;y<.9;y+=.1)for(let x=.06;x<.9;x+=.1){
    const z={action:'applications',rect:[rounded(x),rounded(y),.085,.085]}
    if(!zoneFault([...d.zones,z])){
      d.zones.push(z);d.zone=d.zones.length-1;refreshDraft();return
    }
  }
  note(d.zones.length>=16?'最多 16 个热点。':'没有足够的空位，请手动画一个框。',true)
}
async function chooseArt(k){
  const d=S.draft,video=['lock','entry'].includes(k)
  const picked=await rpc('pickInput',{video})
  if(!picked)return
  if(S.draft!==d)return rpc('discardInputs',{token:picked.token})
  if(video)d[k==='lock'?'noLock':'noEntry']=false
  if(k in phases||['finder','finder-dark','terminal','chrome'].includes(k)){
    if(picked.width<640||picked.height<360||picked.height>picked.width||picked.width>3*picked.height)throw Error('请用至少 640 × 360 的横向图片，宽度不超过高度的三倍。')
    if(k in phases)d.phase=k
  }
  if(k.startsWith('icon-')){
    if(picked.width!==picked.height||picked.width<128||picked.width>1024)throw Error('请用 128–1024 像素的正方形图标。')
    const typ=k.slice(5),rule=d.items[typ]??={}
    delete rule.color;rule.icon=true
  }
  if(d.inputs[k])run(()=>rpc('discardInputs',{token:d.inputs[k].token}))
  d.inputs[k]=picked
  if(k==='day'&&!d.base&&!d.customColors){await seedDraft(picked.accent);return}
  refreshDraft()
}
async function saveDraft(){
  const d=S.draft;if(!d)return
  if(!d.name.trim())throw Error('请先填写主题名。')
  if(d.base?.components.includes('desktop')||d.inputs.day){
    const fault=zoneFault(d.zones)
    if(fault)throw Error(fault)
    if(artSource('night')&&artSource('night')!==artSource('day')&&!d.zones.some(z=>z.action==='light'))throw Error('请在热点页保留一个昼夜切换动作。')
  }
  const stamps=Object.keys(phases).map(k=>d.schedule[k])
  if(stamps.some((s,i)=>!s||i>0&&s<=stamps[i-1]))throw Error('清晨、白昼、黄昏、夜晚的时间应依次递增。')
  const data={key:d.base?.key||null,name:d.name.trim(),palette:d.palette,zones:d.zones,appearance:d.appearance,bars:d.bars,
    inputs:Object.fromEntries(Object.entries(d.inputs).map(([k,f])=>[k,f.token])),schedule:d.schedule,customClock:d.customClock,
    items:cleanRules(d),noLock:d.noLock,noEntry:d.noEntry}
  await busy('保存并检查主题副本',async()=>{
    const t=await rpc('edit',data)
    d.dirty=false;imported(t);note('「'+t.name+'」已保存到主题库。')
  })
}
Object.assign(acts,{
  editTab:k=>{S.draft.tab=k;grip=null;render()},editPhase:k=>{S.draft.phase=k;render(true)},
  zoneIndex:i=>{S.draft.zone=+i;render(true)},
  drawZone:()=>{const d=S.draft;d.draw=!d.draw;d.probe=false;render(true)},
  probe:()=>{const d=S.draft;d.probe=!d.probe;d.draw=false;render(true)},
  addZone,deleteZone:()=>{
    const d=S.draft;if(d.zones.length===1)return note('至少保留一个热点。',true)
    d.zones.splice(d.zone,1);d.zone=Math.min(d.zone,d.zones.length-1);refreshDraft()
  },
  draftMode:m=>{S.draft.mode=m;render(true)},
  resetRole:async()=>{
    const d=S.draft
    if(d.palette.overrides?.[d.role])delete d.palette.overrides[d.role]
    if(Object.keys(d.palette.overrides||{}).length===0)delete d.palette.overrides
    d.contrast=(await rpc('codes',{palette:d.palette})).contrast;refreshDraft()
  },
  extract:async()=>{const f=await rpc('pickInput',{video:false});if(f){await rpc('discardInputs',{token:f.token});S.draft.customColors=true;await seedDraft(f.accent)}},
  seedColor:()=>{S.draft.customColors=true;return seedDraft(draftPalette().accent)},
  pickInput:chooseArt,revertInput:k=>{
    const d=S.draft
    if(d.inputs[k])run(()=>rpc('discardInputs',{token:d.inputs[k].token}))
    delete d.inputs[k]
    if(k.startsWith('icon-')){
      const typ=k.slice(5)
      if(d.base?.items?.[typ])d.items[typ]=copy(d.base.items[typ]);else delete d.items[typ]
    }
    refreshDraft()
  },
  barPick:k=>{S.draft.bar=k;render(true)},barDark:()=>{S.draft.dark=!S.draft.dark;render(true)},
  itemType:k=>{S.draft.type=k;render(true)},
  noRule:()=>{const d=S.draft;delete d.items[d.type];delete d.inputs['icon-'+d.type];refreshDraft()},
  dropMedia:k=>{const d=S.draft,key=k==='lock'?'noLock':'noEntry';d[key]=!d[key];if(d[key])delete d.inputs[k];refreshDraft()},
  draftMovie:k=>playMovie(k,{images:{[k]:artSource(k)}}),
  motionDraft:k=>{const a=S.draft.appearance,t=k==='enabled'?a:a.tuning;t[k]=!t[k];refreshDraft()},
  saveDraft
})
