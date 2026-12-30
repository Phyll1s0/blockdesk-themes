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
const fake='<!doctype html><html><body><form action="/search"><div class="RNNXgb">Local fixture</div><input type="submit"></form></body></html>';
async function main(){
  let context;
  try{
    const setup=cli('google','--prepare'),extension=setup.folder;
    assert(setup.prepared && !setup.active && extension.startsWith(dir+'/'));
    const a=pk('a','demo/harbor'),b=pk('b','examples/fontaine');
    const one=apply(a);
    context=await chromium.launchPersistentContext(path.join(dir,'profile'),{
      headless:true,channel:'chromium',env,
      args:['--disable-background-networking','--disable-extensions-except='+extension,'--load-extension='+extension]
    });
    await context.route('**/*',r=>r.request().isNavigationRequest() ?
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
    await page.emulateMedia({colorScheme:'light'});
    await load('https://www.google.com/');
    await check('home',palette('demo/harbor').light.base);
    assert((await page.locator('body').evaluate(e=>getComputedStyle(e).backgroundImage)).includes('gradient'));
    await page.emulateMedia({colorScheme:'dark'});
    await check('home',palette('demo/harbor').dark.base);
    const two=apply(b);
    await focus();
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
    cli('undo',one);await focus();await check('','');
    assert.equal(await page.locator('body').evaluate(e=>getComputedStyle(e).backgroundImage),'none');
    console.log('PASS · real extension, temporary profile, synthetic pages, light/dark, A/B/A, simulated refocus, live removal');
  }finally{
    if(context)await context.close();
    fs.rmSync(dir,{recursive:true,force:true});
  }
}
main().catch(e=>{console.error(e);process.exitCode=1;});
