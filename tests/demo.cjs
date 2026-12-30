// Optional local regression test. Pass the bundled HTML as argv[2].
const out=require('node:fs').mkdtempSync(require('node:os').tmpdir()+'/scene-demo-');
const {chromium}=require("playwright-core"),{pathToFileURL}=require("url"),assert=require('node:assert/strict');
(async()=>{
 console.log('Snapshots',out);
 const browser=await chromium.launch({channel:'chrome',headless:true});
 try{
 const p=await browser.newPage({viewport:{width:1280,height:800}}),errors=[];
 p.setDefaultTimeout(4500);
 p.on('console',m=>{if(m.type()==='error')errors.push(m.text())});
 p.on('pageerror',e=>errors.push(e.message));
 p.on('request',r=>{if(!/^(file|data):/.test(r.url()))errors.push('network '+r.url())});
 await p.goto(pathToFileURL(process.argv[2]).href);
 const snap=async name=>{await p.waitForTimeout(400);await p.screenshot({path:out+'/'+name+'.png'})};
 const click=async sel=>p.locator(sel).click();
 await snap('desktop');await click('#motion');assert.equal(await p.getByRole('button',{name:'桌面动画'}).getAttribute('aria-pressed'),'false'); await click('#motion');
 await click('.dock [data-show=finder]');await snap('dark');
 const opacity=sel=>p.locator(sel).evaluate(elem=>+getComputedStyle(elem).opacity);
 assert(await opacity('.evening')>0);assert.equal(await opacity('.morning'),0);
 await click('#dayBtn');await snap('light');
 assert(await opacity('.morning')>0);assert.equal(await opacity('.evening'),0);
 await click('#listBtn');await snap('list');await click('#compareBtn');await p.waitForTimeout(350);assert.equal(await opacity('.morning'),0);
 await click('#compareBtn');await click('#gridBtn'); await click('.dock [data-show=terminal]');await snap('terminal');
 await click('.dock [data-show=chrome]'); await snap('chrome');
 await click('.dock [data-show=palette]');await snap('colors-light');
 const color=()=>p.locator('#palette').evaluate(el=>getComputedStyle(el).backgroundColor);
 assert.equal(await color(),'rgb(244, 248, 246)');
 await click('[data-usage=read]');assert.equal(await color(),'rgb(251, 245, 233)');
 await click('#nightBtn');await click('[data-usage=code]');await snap('colors-dark');
 assert.equal(await color(),'rgb(11, 25, 40)');
 assert(await p.locator('#code').isVisible());
 const href=await p.locator('#miniPack').getAttribute('href');
 if(href.startsWith('data:')){
  const file=Buffer.from(href.split(',')[1],'base64');
  assert(file.length<2400 && file.toString('ascii',0,2)==='PK' && file.includes('apps/palette.json'));
 }
 await click('.dock [data-show=lock]'); await p.waitForFunction(()=>document.querySelector('#movie').currentTime>0);await snap('lock');
 await click('#enterBtn');await p.waitForFunction(()=>document.querySelector('#arrival').currentTime>0);
 await snap('entry');
 await p.waitForFunction(()=>document.querySelector('#arrival').hidden);
 assert(await p.locator('body[data-mode=desktop]').count());
 const source=async selector=>p.locator(selector).evaluate(el=>el.tagName==='HEADER'?getComputedStyle(el,'::before').borderImageSource:getComputedStyle(el,'::before').backgroundImage);
 const nightHeader=await source('header');
 assert(nightHeader.includes('data:image/png') || nightHeader.includes('bar-top-dark'));
 await click('#dayBtn');assert.notEqual(nightHeader,await source('header'));
 assert.notEqual(await source('.dock [data-show=terminal]'),'none');
 await click('.dock [data-show=finder]');
 assert(await p.locator('.fileTag').first().isVisible());
 assert.notEqual(await source('.files [data-kind=text]'),'none');
 await click('.dock [data-show=desktop]');await p.emulateMedia({reducedMotion:'reduce'});await p.waitForSelector('.still .drift i',{state:'attached'});
 for(let width of [320,393,767,910,1024,1440]){
  await p.setViewportSize({width,height:840}); await click('.dock [data-show=finder]'); await snap('finder'+width);
  await click('.dock [data-show=palette]');
  assert(await p.locator('#miniPack').isVisible());
  await click('[data-usage=chat]');assert(await p.locator('#chat').isVisible());
  await snap('colors'+width);
  let sizes=await p.locator('header').evaluate(elem=>({w:elem.clientWidth,sw:elem.scrollWidth,span:elem.querySelector('.brand').getBoundingClientRect().right,tools:elem.querySelector('.tools').getBoundingClientRect().left}));
  console.log(width,sizes);assert(sizes.w>=sizes.sw && sizes.span<=sizes.tools);
  assert(await p.locator('.dock').evaluate(el=>el.scrollWidth<=el.offsetWidth && el.getBoundingClientRect().right<=innerWidth));
 }
 assert.deepEqual(errors,[]);console.log('PASS · offline, layouts, motion, dual Finder, six previews, themed bars, file tags, unlock video and app colors');
 }finally{await browser.close();}
})().catch(e=>{console.log(e);process.exitCode=1});
