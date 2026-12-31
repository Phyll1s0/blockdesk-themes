(async()=>{
  const wait=ms=>new Promise(r=>setTimeout(r,ms)),rows=[],shots=[]
  const state=async s=>{window.__qaState=s;while(Object.keys(window.__qaState).length)await wait(60);await wait(165)}
  const until=async(fn,label)=>{for(let i=0;i<165;i++){if(fn())return;await wait(92)}throw Error('timeout: '+label)}
  const shot=async shot=>{await wait(650);$('#toast').hidden=true;await state({shot});shots.push(shot)}
  const assert=(ok,name)=>{if(!ok)throw Error(name);rows.push(name)}
  const key=key=>document.body.dispatchEvent(new KeyboardEvent('keydown',{key,bubbles:true,cancelable:true}))
  const click=s=>{if(!$(s))throw Error('missing '+s);$(s).click()}
  const bounds=page=>{const box=$('#surface');return [page,box.clientWidth,box.clientHeight,box.scrollWidth,box.scrollHeight]}
  try{
    await until(()=>S.ready&&S.apps.length&&!S.scanning,'startup')
    rows.push([innerWidth,innerHeight,devicePixelRatio,S.apps.length,S.apps.filter(x=>x.icon).length])
    const dpi=devicePixelRatio
    rows.push(window.__qaAssets.wall)
    rows.push(window.__qaAssets.native)
    await state({size:'1440x900',zoom:1/dpi})
    assert(S.themes.length>=6,'load built-ins')
    const t=S.themes[0],train=S.themes[1]
    rows.push(S.themes.map(x=>[x.name,x.blocked,Object.keys(x.cover).length,new Set(Object.values(x.cover)).size]))
    await changePhase('night')
    assert(window.__qaAssets.testArt.width>=640,'native image read')
    await shot('night')
    const taskbar=await rpc('taskbar')
    assert(taskbar.length<=8&&taskbar.every(id=>currentApp(id)),'read compatible taskbar links · '+taskbar.length)
    key('b');assert(S.page==='apps'&&$$('.appCell').length>10,'B · catalog')
    S.q='PowerShell';appGrid();assert($$('.appCell').length>=1,'search')
    S.q='';appGrid()
    key('Escape');key('Tab');assert(S.page==='wheel'&&$$('.spoke').length===8,'Tab · eight slots')
    await shot('wheel')
    const first=copy(currentPins())
    await place(1,first[0]);assert(currentPins()[0]===first[1],'swap')
    await place(2,null);assert(currentPins()[2]===null,'empty slot')
    key('Tab');key('m');assert(S.page==='map','M · map')
    await shot('map')
    key('Escape');key('Escape');assert(S.page==='menu','Esc · menu');await shot('menu')
    click('[data-v="library"]');await shot('library')
    openDetails(t.key);await shot('detail')
    S.partTab='apps';render(true)
    assert($$('.colorSample').length===2,'light and dark samples')
    await apply(train.key)
    assert(scene()===train&&transit(),'switch to station')
    await wait(1250);await changePhase('dusk');$('#toast').hidden=true;await shot('station')
    go('apps');await shot('storage')
    await apply(t.key);assert(currentPins()[2]===null,'per-theme pins')
    await changePins(first)
    const livePrefs=JSON.stringify(pref())
    preview(train.key);await changePhase('night');await acts.showMarks()
    let blocked=false
    try{await rpc('launch',{item:'notepad'})}catch(e){blocked=true}
    finishPreview()
    assert(scene()===t&&options(train).phase==='dusk'&&JSON.stringify(pref())===livePrefs&&blocked,'preview isolation')
    await undo();assert(scene()===train,'undo')
    await apply(t.key,'all')
    await filePlace('current');await shot('files')
    acts.reviewLinks()
    assert(!S.linkIds.size,'Explorer shortcuts opt-in')
    acts.selectLinks()
    const count=S.linkIds.size
    assert(count>3&&count<=100,'file selection')
    await shot('file-links')
    assert(await acts.makeLinks()===count&&S.page==='files','Explorer shortcut creation')
    go('settings');await shot('settings')
    go('links');await until(()=>S.links,'connection preview');await shot('links')
    go('motion');await shot('movies')
    for(const kind of ['lock','entry']){
      playMovie(kind)
      await wait(850)
      const v=$('#movie video')
      rows.push([kind,v?.currentTime,v?.duration,v?.videoWidth,v?.readyState,$('#toast').innerText.slice(0,100)])
      assert(v?.muted&&v.currentTime>0,kind+' video')
      endMovie()
    }
    await changePhase('day');go();$('#toast').hidden=true;await shot('day')
    beginEdit(t,'zones')
    await until(()=>$('#zoneArea')?.clientWidth>200&&!!$('[data-zone="1"]'),'zone preview')
    await shot('edit-zones')
    const oldPosition=copy(S.draft.zones[2].rect),blockedPosition=copy(S.draft.zones[0].rect)
    let rect=$('[data-zone="0"]').getBoundingClientRect()
    const drag=(el,type,n)=>el.dispatchEvent(new PointerEvent('pointer'+type,{bubbles:true,clientX:rect.x+10+n,clientY:rect.y+10,pointerId:5}))
    drag($('[data-zone="0"]'),'down',0);drag($('#zoneArea'),'move',-15);drag($('#zoneArea'),'up',-15)
    assert(S.draft.zones[0].rect[0]===blockedPosition[0],'deny overlap')
    await until(()=>!!$('[data-zone="2"]'),'new zone handles')
    rect=$('[data-zone="2"]').getBoundingClientRect()
    drag($('[data-zone="2"]'),'down',0);drag($('#zoneArea'),'move',-15);drag($('#zoneArea'),'up',-15)
    assert(S.draft.zones[2].rect[0]<oldPosition[0],'drag hotspot')
    acts.addZone();assert(S.draft.zones.length===5,'add hotspot');acts.deleteZone()
    acts.editTab('colors');await updateTone('signal','#ee7733')
    assert(S.draft.palette.dark.signal==='#EE7733','edit palette')
    await shot('edit-colors')
    for(const tab of ['scene','tuning','items','bars','media']){
      acts.editTab(tab);rows.push(bounds(tab))
      if(tab==='bars'||tab==='items')await shot('edit-'+tab)
    }
    S.draft.name='本机界面测试'
    await saveDraft()
    assert(selected().name==='本机界面测试'&&S.page==='detail','save edited theme')
    assert(selected().zones[2].rect[0]<oldPosition[0],'hotspots persisted')
    beginEdit()
    await chooseArt('day')
    assert(S.draft.inputs.day?.width>=640,'native picker and palette')
    S.draft.name='从图新建'
    S.draft.customClock=true
    await saveDraft()
    assert(selected().name==='从图新建'&&selected().format==='scene.pack/4','create from image')
    await state({size:'1520x1040',zoom:1})
    for(const page of ['apps','map','wheel','menu','library','detail','export','settings','files','motion','links']){
      if(page==='export')acts.exportView(t.key)
      else go(page)
      rows.push(bounds(page))
    }
    await shot('compact')
    beginEdit(t,'zones');await shot('compact-edit')
    go();await shot('compact-home')
    await changePhase('auto')
    await acts.pause()
    assert(pref().paused===true,'pause appearance')
    await acts.pause()
    assert(pref().paused===false,'resume appearance')
    await state({size:'1440x900',zoom:1/dpi})
    for(const t of S.themes.filter(x=>x.builtin)){
      await apply(t.key,'all')
      if(t.ui?.scene==='transit')await wait(1200)
      await changePhase('day')
      await until(()=>activeImage?.naturalWidth&&activeImage.getAttribute('src')===pic(t),'image for '+t.name)
      const list=$$('.target')
      assert(t.zones.length===list.length&&list.length>0,'hotspots · '+t.name)
      for(const el of list){
        const r=el.getBoundingClientRect(),x=r.left+r.width/2,y=r.top+r.height/2
        assert(document.elementFromPoint(x,y)?.closest('.target')===el,'hit '+el.dataset.v)
      }
    }
    await apply(t.key,'all');await changePhase('auto')
    await storePrefs()
    window.__qaState={done:true,ok:true,rows,shots}
  }catch(e){window.__qaState={done:true,ok:false,rows,shots,error:String(e.stack||e),toast:document.querySelector('#toast').innerText}}
})()
