// Optional real-browser check. Run with playwright-core and its test Chromium.
// Everything under HOME and the browser profile lives in the temporary directory.
// The browser renders a synthetic page. No requests go to Google or the user's profiles.
const {chromium}=require('playwright-core');
const {execFileSync}=require('node:child_process');
const fs=require('node:fs'),path=require('node:path'),os=require('node:os'),assert=require('node:assert/strict');
const dir=fs.realpathSync(fs.mkdtempSync(path.join(os.tmpdir(),'sp-chromium-')));
const env={...process.env,HOME:dir,CFFIXED_USER_HOME:dir};
const root=path.resolve(__dirname,'..');
const cli=(...args)=>JSON.parse(execFileSync('/usr/bin/python3',['-IB','pack/pack.py',...args],{env,cwd:root,encoding:'utf8'}));
const pk=(name,src)=>{
  const dest=path.join(dir,name+'.scenepack');
  cli('create',dest,'--id',name,'--name',name,'--apps',src+'/palette.json');
  return dest;
};
const palette=source=>JSON.parse(fs.readFileSync(path.join(root,source,'palette.json')));
const apply=src=>cli('apply',src,'--only','apps','--targets','google').transaction;
const fake='<!doctype html><html><body><form action="/search"><div class="A8SBwf"><div class="RNNXgb"><input class="gLFyf"></div></div><input type="submit"></form></body></html>';
async function main(){
  let context;
  try{
    const setup=cli('google','--prepare','--newtab'),extension=setup.folder;
    assert(setup.newtab && setup.prepared && !setup.active && extension.startsWith(dir+'/'));
    const a=pk('a','demo/harbor'),b=pk('b','examples/fontaine');
    const one=apply(a);
    context=await chromium.launchPersistentContext(path.join(dir,'profile'),{
      headless:true,channel:'chromium',env,
      args:['--disable-background-networking','--disable-extensions-except='+extension,'--load-extension='+extension]
    });
    await context.route('https://**/*',r=>r.request().isNavigationRequest() ?
      r.fulfill({status:200,contentType:'text/html',body:fake}):r.abort());
    const page=await context.newPage();
    page.setDefaultTimeout(8000);
    const load=async dest=>{await page.goto(dest);await page.bringToFront();};
    const check=async (type,color)=>page.waitForFunction(([name,hex])=>{
      const root=document.documentElement;
      return (root.dataset.scenepack || '')===name && root.style.getPropertyValue('--sp-base')===hex;
    },[type,color]);
    // Headless Chromium treats all tabs as focused, even after bringToFront().
    // Drive the real extension's listener with the event the browser would send.
    const focus=async()=>page.evaluate(()=>window.dispatchEvent(new Event('focus')));
    // The user explicitly chose the override. Verify the actual Chrome URL,
    // live updates while typing, and absence of a residual palette after undo.
    await page.emulateMedia({colorScheme:'light'});
    await load('chrome://newtab/');
    const tabColor=async color=>page.waitForFunction(v=>
      document.documentElement.style.getPropertyValue('--base')===v,color);
    await tabColor(palette('demo/harbor').light.base);
    // Native Chrome generates a gray first-letter tile in the absence of a
    // page icon. Keep a silent tab, separate from the real management icon.
    assert(await page.evaluate(async()=>{
      const url=new URL(document.querySelector('link[rel="icon"]').href);
      const image=new Image();
      image.src=url.href;
      await image.decode();
      const c=document.createElement('canvas').getContext('2d');
      c.drawImage(image,0,0);
      return url.origin===location.origin && url.pathname==='/quiet.png' &&
        image.width===32 && image.height===32 && !c.getImageData(0,0,32,32).data.some(x=>x);
    }));
    const input=page.getByRole('searchbox');
    await input.fill('unfinished draft');
    // A browser illustration travels inside a remembered ScenePack. It takes
    // priority over desktop artwork. Switching must never clear a search draft.
    const album=path.join(dir,'album.scenepack');
    cli('create',album,'--id','album','--name','Album','--apps','examples/fontaine/palette.json',
        '--chrome','demo/art/chrome.png','demo/art/day.png');
    const gallery=cli('apply',album,'--remember','--only','apps','--targets','google').transaction;
    await page.waitForFunction(()=>document.body.dataset.art==='dedicated' && document.querySelector('#wall').naturalWidth>0);
    assert.equal(await page.getByRole('heading',{name:'Google'}).count(),1);
    assert.deepEqual(await page.locator('.quick a').evaluateAll(a=>a.map(e=>new URL(e.href).hostname)),
                     ['www.youtube.com','drive.google.com','calendar.google.com','translate.google.com','www.google.com']);
    const photo=async()=>page.locator('#wall').getAttribute('src');
    const first=await photo();
    await page.locator('#next').click();
    await page.waitForFunction(old=>document.querySelector('#wall').src!==old &&
      document.documentElement.dataset.frame==='eclipse',first);
    await page.locator('#scene').click();
    assert(!await input.isVisible());
    await page.keyboard.press('Escape');
    assert.equal(await input.inputValue(),'unfinished draft');
    const index=path.join(extension,'tab-scene.json'),data=fs.readFileSync(index);
    fs.writeFileSync(index,JSON.stringify({...JSON.parse(data),gallery:['../other.png']}));
    await focus();
    await page.waitForFunction(()=>!document.querySelector('#wall').hasAttribute('src'));
    fs.writeFileSync(index,data);
    await focus();
    await page.waitForFunction(()=>document.body.dataset.art==='dedicated');
    cli('undo',gallery);
    await tabColor(palette('demo/harbor').light.base);
    assert.equal(await photo(),null);
    assert.equal(await input.inputValue(),'unfinished draft');
    const temporary=apply(b);
    await tabColor(palette('examples/fontaine').light.base);
    assert.equal(await input.inputValue(),'unfinished draft');
    cli('undo',temporary);
    await tabColor(palette('demo/harbor').light.base);
    assert.equal(await input.inputValue(),'unfinished draft');
    const submit=page.getByRole('button',{name:'搜索',exact:true});
    await Promise.all([page.waitForURL('https://www.google.com/search?q=unfinished+draft'),submit.click()]);
    await check('results',palette('demo/harbor').light.base);
    await load('https://www.google.com/');
    await check('home',palette('demo/harbor').light.base);
    assert((await page.locator('body').evaluate(e=>getComputedStyle(e).backgroundImage)).includes('gradient'));
    await page.emulateMedia({colorScheme:'dark'});
    await check('home',palette('demo/harbor').dark.base);
    assert.equal(await page.locator('.A8SBwf').evaluate(e=>getComputedStyle(e).boxShadow),'none');
    const two=apply(b); // stay on the same tab throughout this change
    await check('home',palette('examples/fontaine').dark.base);
    assert(cli('google').prepared);
    await load('https://www.google.com/search?q=fixture');
    await check('results',palette('examples/fontaine').dark.base);
    assert.equal(await page.locator('body').evaluate(e=>getComputedStyle(e).backgroundImage),'none');
    assert.equal(await page.locator('.RNNXgb').evaluate(e=>getComputedStyle(e).borderRadius),'28px');
    await load('https://www.google.com/preferences');
    await page.waitForTimeout(250);
    await check('','');
    await load('https://www.google.com/?hl=zh');
    await check('home',palette('examples/fontaine').dark.base);
    cli('undo',two);await focus();await check('home',palette('demo/harbor').dark.base);
    cli('undo',one);await check('','');
    assert.equal(await page.locator('body').evaluate(e=>getComputedStyle(e).backgroundImage),'none');
    await load('chrome://newtab/');
    await page.getByRole('searchbox').waitFor();
    await tabColor('');
    assert.equal(await page.locator('#wall').getAttribute('src'),null);
    console.log('PASS · real extension, opt-in new tab, verified album/undo, Google shortcuts, preserved draft, native form, temporary profile, synthetic pages, light/dark, A/B/A, live change without refocus, simulated refocus, live removal');
  }finally{
    if(context)await context.close();
    fs.rmSync(dir,{recursive:true,force:true});
  }
}
main().catch(e=>{console.error(e);process.exitCode=1;});
