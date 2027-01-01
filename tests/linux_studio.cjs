// Execute the shipped demo's actual JS with a tiny synthetic DOM, not a browser.
// Verifies event handlers, state preservation, export and no-credential preview.
const fs = require("fs"), vm = require("vm"), assert = require("assert"), path = require("path");
const html = fs.readFileSync(path.join(__dirname, "../tests/fixtures/Tidal-Radio-Studio.html"), "utf8");
const payload = html.match(/<script type="application\/json" id="scene-data">([\s\S]*?)<\/script>/)[1];
const script = html.match(/<script>\n([\s\S]*?)<\/script>/)[1];
const docData = JSON.parse(payload);
const ids = new Map();
class Element {
    constructor(tag) {
        this.tag = tag; this.children = []; this.events = {}; this.attrs = {}; this.textContent = "";
        this.value = ""; this.style = {setProperty:(k,v)=>{this.style[k]=v;}};
        this._classes = new Set(); this.classList = {toggle:(c,on)=>{on ? this._classes.add(c) : this._classes.delete(c);},
                                                   contains:c=>this._classes.has(c)};
    }
    set id(value) {ids.set(value,this);}
    setAttribute(k,v){this.attrs[k]=v;}
    addEventListener(k,cb){this.events[k]=cb;}
    appendChild(v){this.children.push(v);}
    append(...v){this.children.push(...v);}
    replaceChildren(){this.children=[];}
    click(){if(!this.disabled && this.events.click)this.events.click();}
    remove(){}
}
for(const match of html.matchAll(/\bid="([^"]+)"/g))ids.set(match[1],new Element("fixture"));
const get=id=>ids.get(id);
get("scene-data").textContent=payload;
get("target").value="accent";
const media={matches:false, events:{},addEventListener(k,cb){this.events[k]=cb;}};
const document={getElementById:get, createElement:tag=>new Element(tag), documentElement:new Element("html"),
                body:new Element("body"), hidden:false, events:{},addEventListener(k,cb){this.events[k]=cb;}};
let downloaded;
class FakeBlob {constructor(parts){downloaded=parts.join("");}}
const ctx={document,window:{matchMedia:()=>media},Blob:FakeBlob,URL:{createObjectURL:()=> "blob:local",revokeObjectURL:()=>{}},setTimeout:()=>{}};
vm.runInNewContext(script,ctx,{timeout:3000});
assert.equal(get("sceneName").textContent,docData.name);
assert(get("art").src.startsWith("data:image/"));
const dark=get("art").src;
const initialDark=docData.draft.dark.accent;
get("light").click();
assert.notEqual(get("art").src,dark);
const input=get("color-accent");
input.value="#F1F1F1";input.events.input();
assert(get("check").textContent.includes("需调整"));
get("dark").click();assert.equal(input.value,initialDark);
get("light").click();assert.equal(input.value,"#F1F1F1");
get("reset").click();assert.equal(input.value,docData.generated.light.accent);
get("swatches").children[0].click();assert.equal(input.value,docData.swatches.light[0].color);
get("greeter").click();assert.equal(get("greeterPreview").hidden,false);assert(get("hotspots").disabled);
assert(get("zones").classList.contains("off"));
get("greeter").click();assert.equal(get("greeterPreview").hidden,true);assert(!get("hotspots").disabled);
get("motion").click();assert(get("atmosphere").classList.contains("active"));
document.hidden=true;document.events.visibilitychange();assert(!get("atmosphere").classList.contains("active"));
document.hidden=false;media.matches=true;media.events.change();assert(!get("atmosphere").classList.contains("active"));
const lightZone=get("zones").children.find(e=>e.textContent==="昼夜");
lightZone.click();assert.equal(get("art").src,dark);
get("download").click();const saved=JSON.parse(downloaded);
assert.equal(saved.format,"scene.palette/1");assert.equal(saved.light.accent,docData.swatches.light[0].color);
assert(!html.includes('type="password"'));
console.log("PASS: actual standalone demo script, mode/edit/reset/swatches/greeter/motion/download events (synthetic DOM)");
