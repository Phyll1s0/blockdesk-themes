"use strict"
// Both the desktop and the ordinary panel use the same keyboard actions.
// Do not consume IME input, text editing, or keys belonging to another app.
function navigateScene(e){
  if(S.popup||e.isComposing||e.metaKey||e.altKey)return false
  const key=e.key.toLowerCase(),el=document.activeElement
  const editing=e.target.closest('input,select,textarea,[contenteditable=true]')
  const runKey=fn=>{e.preventDefault();if(!e.repeat)run(fn);return true}
  const journey=['scene','map','menu','wheel'].includes(S.page)
  if(e.ctrlKey){
    if(key==='f'&&(journey||S.page==='apps'))return runKey(()=>{
      if(surfaceView)return deskSend('page','apps')
      if(S.page!=='apps')go('apps')
      const search=$('#appGrid')&&$('[data-field=appQ]')
      if(search){search.focus();search.select()}
    })
    return false
  }
  if(S.hidden&&S.page==='scene')return key==='h'||key==='escape'?runKey(acts.quiet):false
  const selection={scene:'.target',map:'.mapRow',menu:'.menulist .mi',wheel:'.spoke .slot',apps:'.appCell',files:'.filetile'}[S.page]
  if(!selection)return false
  const search=editing?.type==='search'
  const arrow=['arrowup','arrowleft','arrowdown','arrowright'].includes(key)
  if(editing&&!(search&&(key==='arrowdown'||key==='arrowup')))return false
  if(arrow){
    const list=$$(selection)
    if(!list.length)return false
    const index=list.indexOf(el),sign=key==='arrowup'||key==='arrowleft'?-1:1
    let step=1
    if(!journey&&(key==='arrowdown'||key==='arrowup')){
      const grid=list[0].parentElement
      step=Math.max(1,getComputedStyle(grid).gridTemplateColumns.split(' ').length)
    }
    const dest=index<0?(sign===1?0:list.length-1):journey?(index+sign+list.length)%list.length:clamp(index+sign*step,0,list.length-1)
    e.preventDefault()
    list[dest].focus({preventScroll:true})
    list[dest].scrollIntoView({block:'nearest',inline:'nearest'})
    return true
  }
  if(key==='backspace'&&S.page==='files')return runKey(()=>S.files?.canUp&&filePlace('up'))
  const chosen=el?.matches(selection)
  if((key==='enter'||key===' ')&&chosen)return runKey(()=>el.click())
  if(!journey)return false
  if(key==='h')return runKey(()=>{
    if(e.shiftKey)return acts.showMarks()
    if(!surfaceView&&S.fromDesktop&&S.page!=='scene'){
      go()
      return rpc('quietDesktop')
    }
    return acts.quiet()
  })
  if(!surfaceView&&key==='b'&&S.page!=='scene')return runKey(()=>go('apps'))
  if(!surfaceView&&key==='m'&&S.page!=='scene')return runKey(()=>go(S.page==='map'?'scene':'map'))
  if(!surfaceView&&key==='tab'&&!e.shiftKey&&(S.page==='map'||S.page==='menu'))return runKey(()=>go('wheel'))
  if(key==='f'||key==='enter'||key===' '){
    if(chosen)return runKey(()=>el.click())
    if(el?.matches('button')&&key!=='f')return false
    if(S.page==='menu'||S.page==='wheel'||S.page==='map')return runKey(()=>$(selection)?.click())
    if(key==='f'||(!surfaceView&&key==='enter'))return runKey(()=>surfaceView?deskSend('page','map'):go('map'))
  }
  return false
}
