'use strict';
// Run both halves of the bundled extension away from the user's real browser.
const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const load = file => fs.readFileSync(__dirname + '/../pack/google/' + file, 'utf8');
const manifest = JSON.parse(load('manifest.json'));
assert.equal(manifest.manifest_version, 3);
for (const key of ['host_permissions', 'permissions', 'optional_permissions', 'web_accessible_resources'])
  assert.equal(manifest[key], undefined);
const scope = manifest.content_scripts[0];
assert.equal(scope.all_frames, false);
assert.deepEqual(scope.matches, ['https://www.google.com/', 'https://www.google.com/?*',
                              'https://www.google.com/search', 'https://www.google.com/search?*']);
const rgb = (base, extra) => ({base, surface:'#42757C', ink:'#EDF5F2', accent:'#d6865e', signal:'#D96435', ...extra});
const light = rgb('#ffffff'), dark = rgb('#112233');
let next = {light:rgb(light.base, {unrelated:'ignore me'}),dark}, listener, fetches = 0;
const origin = 'https://www.google.com';
const sender = {id:'fixture', frameId:0, origin};
vm.runInNewContext(load(manifest.background.service_worker), {
  chrome:{runtime:{id:'fixture',getURL:file=>'fixture://'+file,onMessage:{addListener:f=>{listener=f;}}}},
  async fetch(path, req) {
    assert.equal(path,'fixture://active.json');
    assert.equal(req.cache,'no-store');
    ++fetches;
    if (next instanceof Error) throw next;
    return {ok:!!next,json:async()=>next};
  }
});
const ask = () => new Promise(resolve=>assert.equal(listener('colors',sender,resolve),true));
const tick = () => new Promise(resolve=>setImmediate(resolve));
async function run() {
  for (const override of [{id:'other'}, {origin:'https://www.google.com.local'}, {frameId:2}])
    assert.equal(listener('colors',{...sender,...override},assert.fail),false);
  assert.equal(listener('get',sender,assert.fail),false);
  assert.equal(fetches,0);
  assert.deepEqual(JSON.parse(JSON.stringify(await ask())),{light,dark});
  for (next of [null,{},new Error('offline'), {light,dark:rgb('url(remote)')}, {light}])
    assert.equal(await ask(),null);
  const callbacks = {}, attrs = {}, css = {};
  const addEventListener = (key,f)=>{callbacks[key]=f;};
  const phase = {matches:false,addEventListener};
  const root = {style:{getPropertyValue:k=>css[k],setProperty:(k,v)=>{css[k]=v;},removeProperty:k=>{delete css[k];}},
                hasAttribute:k=>k in attrs,getAttribute:k=>attrs[k],setAttribute:(k,v)=>{attrs[k]=v;},removeAttribute:k=>{delete attrs[k];}};
  const document = {hidden:false,documentElement:null,addEventListener};
  const location = {pathname:'/'};
  let send = ask;
  next = {light,dark};
  let pending;
  vm.runInNewContext(load(scope.js[0]),{
    clearTimeout:()=>{pending=null;},setTimeout:(f,t)=>{pending={f,t};return 1;},window:{matchMedia:()=>phase,addEventListener},
    chrome:{runtime:{id:'fixture',sendMessage:msg=>{assert.equal(msg,'colors');return send();}}},document,location});
  document.documentElement = root;
  await callbacks.DOMContentLoaded();
  assert.equal(css['--sp-base'],light.base);
  assert.equal(attrs['data-scenepack'],'home');
  location.pathname='/search';
  phase.matches=true;
  await callbacks.change();
  assert.equal(attrs['data-scenepack'],'results');
  assert.equal(css['--sp-base'],dark.base);
  assert.equal(pending.t,2000);
  next={light,dark:rgb('#2367ab')};
  await pending.f();
  assert.equal(css['--sp-base'],'#2367ab');
  next = {light,dark:rgb('#2593af')};
  document.hidden=true;
  await callbacks.visibilitychange();
  assert.equal(pending,null);
  assert.equal(css['--sp-base'],'#2367ab');
  document.hidden=false;
  await callbacks.visibilitychange();
  assert.equal(css['--sp-base'],'#2593af');
  let finish;
  send=()=>new Promise(resolve=>{finish=resolve;});
  const old=callbacks.focus();
  send=ask;
  next=null;
  await callbacks.pageshow();
  finish({light,dark});
  await old;
  assert.deepEqual(css,{});
  assert.deepEqual(attrs,{});
  send=async()=>({light,dark:rgb('#ffffff;display:none')});
  await callbacks.focus();
  assert.deepEqual(css,{});
  await tick();
  console.log('PASS · Google page scope, fixed local source, validation, day/night, switch, stale reply, removal');
}
run().catch(e=>{console.error(e);process.exitCode=1;});
