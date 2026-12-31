// Optional. Tests the offline showcase in a fresh browser, without a Mac profile.
const {chromium,webkit}=require('playwright-core');
const assert=require('node:assert/strict');
const path=require('node:path'),fs=require('node:fs'),{pathToFileURL}=require('node:url');

(async()=>{
  const base=path.resolve(__dirname,'../demo/channel');
  const source=pathToFileURL(process.env.CHANNEL_FILE||path.join(base,'index.html')).href;
  const browser=process.env.CHANNEL_WEBKIT ?
    await webkit.launch({headless:true,executablePath:process.env.CHANNEL_WEBKIT}):
    await chromium.launch({headless:true,channel:process.env.CHANNEL_BROWSER||'chromium',
                            args:['--disable-background-networking']});
  try{
    const page=await browser.newPage({viewport:{width:1440,height:900}});
    const errors=[],traffic=[];
    page.on('pageerror',err=>errors.push(err.message));
    page.on('console',msg=>{if(msg.type()==='error')errors.push(msg.text())});
    await page.route(/^https?:\/\//,r=>{traffic.push(r.request().url());r.abort()});
    page.setDefaultTimeout(5100);
    const click=q=>page.locator(q).first().click();
    const state=async (world,time,view)=>{
      await page.waitForFunction(([w,t,v])=>{
        const im=document.querySelector('#frame');
        const file=window.SceneFrames[w][t+'-'+v][0];
        return im.complete && im.naturalWidth>0 && (window.SceneImages?im.src===window.SceneImages[file]:im.src.endsWith(file))
            && [['world',w],['time',t],['view',v]].every(([key,id])=>
                document.querySelector('[data-'+key+'="'+id+'"][aria-pressed="true"]'));
      },[world,time,view]);
    };
    const layout=async (width,height,name)=>{
      await page.setViewportSize({width,height});
      await page.evaluate(()=>document.fonts.ready);
      const [overflow,ui]=await page.evaluate(()=>[
        document.documentElement.scrollWidth-innerWidth,
        [...document.querySelectorAll('header button,.toolbar button,#tips')].map(n=>n.getBoundingClientRect().toJSON())
      ]);
      assert(overflow<=1,[width,overflow]);
      assert(!ui.some(b=>b.x<0||b.right>width+1));
      if(name&&process.env.CHANNEL_SHOTS){
        fs.mkdirSync(process.env.CHANNEL_SHOTS,{recursive:true});
        await page.screenshot({path:path.join(process.env.CHANNEL_SHOTS,name+'.png'),fullPage:true});
      }
    };
    await page.goto(source);
    await state('station','dusk','scene');
    for(const [w,h,key] of [[1440,900,'desktop'],[1244,756,'laptop'],[820,652],[750,800],[390,844,'mobile'],[320,560]]){
      await layout(w,h,key);
    }
    await layout(1320,860);
    await click('#tips');
    assert(await page.locator('#targets.guide button').count()>4);
    await click('#targets button[title="主菜单"]');
    await state('station','dusk','menu');
    await click('#targets button[title="场景设置"]');
    await state('station','dusk','settings');
    await page.keyboard.press('Escape');
    await state('station','dusk','menu');
    await click('#tips');
    await page.keyboard.press('Escape');
    await state('station','dusk','scene');
    await page.locator('#stage').click({position:{x:480,y:375}});
    await page.keyboard.press('Tab');
    await state('station','dusk','wheel');
    await click('#targets button[title="编辑轮盘"]');
    await state('station','dusk','picker');
    await page.keyboard.press('Escape');
    await state('station','dusk','wheel');
    await page.keyboard.press('b');
    await state('station','dusk','inventory');
    await page.keyboard.press('ArrowRight');
    await state('forest','dusk','inventory');
    await page.keyboard.press('m');
    await state('forest','dusk','atlas');
    for(const w of ['forest','station']){
      await click('[data-world="'+w+'"]');
      for(const t of ['day','night','dawn','dusk']){
        await click('[data-time="'+t+'"]');
        for(const v of ['menu','inventory','wheel','picker','atlas','settings','scene']){
          await click('[data-view="'+v+'"]');
          await state(w,t,v);
        }
      }
    }
    await click('#watch');
    const supports=await page.evaluate(()=>document.querySelector('#film').canPlayType('video/mp4; codecs="avc1.64001f"'));
    if(supports){
      await page.waitForFunction(()=>document.querySelector('#film').currentTime>.08);
      assert.equal(await page.evaluate(()=>document.querySelector('#film').duration),25);
      await click('#exit');
    }else{
      await page.waitForFunction(()=>document.querySelector('#film').hidden && document.querySelector('#toast').textContent.includes('mp4'));
    }
    await state('station','dusk','scene');
    assert.deepEqual(traffic,[]);
    assert.deepEqual(errors,[]);
    console.log('PASS · 56 native views, 6 sizes, native hit targets, keyboard, zero remote requests,',
                supports?'25s film':'film fallback');
  }finally{await browser.close()}
})().catch(error=>{console.error(error);process.exitCode=1});
