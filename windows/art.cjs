// Render the original MIT station in demo/channel/Station.swift without AppKit.
// Uses only vector primitives. No desktop screenshots are part of these layers.
const {createCanvas,GlobalFonts}=require('@napi-rs/canvas');
const path=require('node:path'),fs=require('node:fs');
const out=process.argv[2];
fs.mkdirSync(out,{recursive:true});
const write=(name,bytes)=>fs.writeFileSync(path.join(out,name),bytes);
const phases=['dawn','day','dusk','night'];
const canvas=createCanvas(2400,1350),g=canvas.getContext('2d');
g.scale(1.5,1.5);g.lineCap='round';g.lineJoin='round';
const [ink,deep,blue,glass,brass,lit]=['#0D2034','#09172A','#153451','#285275','#D89644','#FFE8A5'];
function group(x,y,s,r,fn){g.save();g.translate(x,y);g.scale(s,s);g.rotate(r);fn();g.restore()}
function box(x,y,w,h,c,r=0,a=1){g.globalAlpha=a;g.fillStyle=c;g.beginPath();g.roundRect(x,y,w,h,r);g.fill();g.globalAlpha=1}
function spot(x,y,r,c,a=1,width=0){
  g.globalAlpha=a;g.beginPath();g.arc(x,y,r,0,Math.PI*2);
  if(width){g.lineWidth=width;g.strokeStyle=c;g.stroke()}else{g.fillStyle=c;g.fill()}g.globalAlpha=1
}
const ring=(x,y,r,c,w,a=1)=>spot(x,y,r,c,a,w);
function line(p,c,w=2,a=1){g.globalAlpha=a;g.beginPath();g.moveTo(p[0],p[1]);for(let i=2;i<p.length;i+=2)g.lineTo(p[i],p[i+1]);
  if(w){g.lineWidth=w;g.strokeStyle=c;g.stroke()}else{g.fillStyle=c;g.fill()}g.globalAlpha=1}
const poly=(p,c,a=1)=>line(p,c,0,a);
function fade(y,h,c,d){let grad=g.createLinearGradient(0,y,0,y+h);grad.addColorStop(0,c);grad.addColorStop(1,d);box(0,y,1600,h,grad)}
function glow(x,y,r,c,a){let gr=g.createRadialGradient(x,y,0,x,y,r);gr.addColorStop(0,c);gr.addColorStop(1,c+'00');spot(x,y,r,gr,a)}
function label(t,x,y,size,c){g.font='bold '+size+'px "Microsoft YaHei", "Segoe UI"';g.textAlign='center';g.textBaseline='middle';g.fillStyle=c;g.fillText(t,x,y)}
const tones=[
'536CAB FFD8AB FFEECE A597AE 415277 709AB3 FFDBAC DA7B64 FBD9BA FFF5C0 EC6444',
'1764A1 B4ECE9 FFF5D7 66B4BD 226383 258BA7 FFE5A7 F69E57 FFF1CF FFF0AF F45432',
'443A82 FFB058 FFC078 B65961 493963 424D87 FFB04D F77245 FFCC94 FFE590 F63F34',
'081336 246C91 6096AF 214C7E 162D5E 10365B 61D6EC BB5A4A 86BBC8 FFF7C7 C03239'];
for(const [i,name] of phases.entries()){
 const [sky,edge,cloud,ridge,shade,water,light,copper,ivory,sun,red]=tones[i].split(' ').map(s=>'#'+s),dark=i>1;
 function coast(){
  fade(0,600,sky,edge);
  const sx=[1090,1140,1118,1120][i],sy=[366,205,328,188][i],r=[141,103,157,75][i];
  glow(sx,sy,r*2.4,sun,i===2?.56:.27);spot(sx,sy,r,sun);ring(sx,sy,r+14,cloud,1.5,.76);ring(sx,sy,r+19,cloud,1,.35);
  if(i===3)for(let k=0;k<116;k++){let x=k*709%1600,y=(k*k*39+k*13)%367;if(Math.hypot(x-sx,y-sy)<r)continue;
   spot(x,y,k%5===0?1.9:1,lit,.8);if(k%9===0){line([x-7,y,x+7,y],lit,1);line([x,y-7,x,y+7],lit,1)}}
  for(let [x,y,z] of [[75,150,.9],[500,260,1.34],[855,290,.39],[1350,187,.9],[1190,366,.65],[90,359,1.22]])group(x,y,z,0,()=>{
   poly([-248,0,-153,-9,-114,-9,-41,-39,-4,-40,34,-68,91,-68,132,-27,166,-27,215,-9,268,-9,316,0],cloud,.68);
   poly([-106,-10,-43,-39,10,-39,51,-66,88,-66,7,-14],cloud,.53);
   line([-191,7,135,7],cloud,4,.64);line([80,15,220,15],cloud,2,.72)
  });
  for(let j=0;j<2;j++){let p=[-30,615];for(let k=0;k<29;k++)p.push(k*63-30,435+j*34-(k*53+j*17)%68-70*Math.abs(Math.sin(k*.57+j)));poly([...p,1770,615],j?shade:ridge,j?.43:.69)}
  line([-20,254,647,100],cloud,2,.74);line([243,197,648,102],cloud,1.3,.93);
  group(655,99,1,-.23,()=>{poly([-38,-3,-16,-4,-31,-24,-23,-24,4,-4,26,-3,35,0,23,3,4,4,-23,21,-31,21,-16,4,-38,4,-45,8,-48,-8],ivory);line([-25,1,28,1],copper,2)});
  for(let j=0;j<7;j++){let x=240+j*61%153,y=160+j*29%60;line([x-6,y-3,x,y,x+6,y-4],shade,1.5)}
  for(let b=0;b<2;b++)for(let j=0;j<40;j++){
   let x=j*44+(b?21:0)-35,h=(j*137+31*b)%122+57+(j%9===3?90:0),w=(j*23)%37+24,y=610+11*b-h,c=b?shade:ridge;
   box(x,y,w,h,c);box(x,y,w*.23,h,b?water:edge,0,.5);
   if(j%3===0){box(x+w*.21,y-10,w*.55,10,c);line([x+w/2,y-9,x+w/2,y-42],c);spot(x+w/2,y-42,2,dark?red:ivory)}
   for(let n=1;n<=h/12;n++)if(j%4===1)box(x+4,y+n*11,w-9,3,light,0,.31);
   else for(let k=0;k<Math.floor((w-6)/9);k++)if((n*5+k*3+j)%5!==2)box(x+4+k*9,y+n*11,4,5,(j+n+k)%4===1?lit:edge,0,dark?.67:.44)
  }
  fade(597,303,water,shade);
  for(let j=0;j<440;j++){let x=j*683%1610,y=601+(j*j%153+j*17)%276,w=j*223%54+5,ref=Math.abs(x-1120)<(y-500)*.51;box(x,y,w,j%3===1?3:1,ref?sun:(j%4===1?edge:sky),0,ref?.61:.58)}
  for(let [x,y,z] of [[1379,690,.54],[1164,654,.29],[771,641,.3]])group(x,y,z,0,()=>{
   line([-4,-172,-4,0],deep,3);poly([0,-166,0,-17,60,-19],ivory);poly([-12,-128,-76,-17,-12,-18],lit);poly([-88,0,90,0,63,25,-70,25],ink);box(-80,4,162,5,red)
  });
  group(878,253,1,0,()=>{
   for(let w of [135,105,76,49,20]){
    let y=(w-76)*1.9-27;box(-w,y,w*2,375-y,shade);box(-w+4,y,w*.45,375-y,copper);box(-w+4,y,7,375-y,ivory);box(w-10,y,6,375-y,water);box(-w-6,y,2*w+12,7,ink);box(-w-5,y,2*w+10,3,ivory);
    for(let x of [0,8,16]){box(w-29+x,y+16,4,350-y,deep,0,.68);box(-w+16+x,y+16,4,350-y,lit,0,.62)}
   }
   for(let x of [-10,0,10]){let h=x?36:84;line([x,-136,x,-136-h],ink,4);spot(x,-137-h,3.5,red)}
   box(-82,-72,164,159,ink,10);box(-72,-65,144,141,copper,10);ring(0,5,62,deep,16);spot(0,5,58,sun);ring(0,5,53,ivory,2);
   for(let j=0;j<60;j++)group(0,5,1,j*Math.PI/30,()=>line([0,-52,0,j%5===0?-43:-49],ink,j%5===0?4:1.3));
   const mark=[390,618,1064,1285][i];
   for(let [a,l,w] of [[mark*Math.PI/360,30,6],[mark*Math.PI/30,42,3.5]])group(0,5,1,a,()=>line([0,7,0,-l],ink,w));spot(0,5,5,red);
   for(let j=0;j<7;j++){let x=j*16-51;box(x,106,9,134,ink,3);for(let k=0;k<8;k++)box(x+2,112+k*15,5,11,ivory,0,k%3===1?.8:.3)}
   box(-155,250,310,127,ink,6);box(-156,251,311,5,copper);box(-146,269,292,102,light,2);
   for(let n=0;n<=16;n++)box(-144+n*17,275,9,98,glass);box(-174,242,348,35,deep,3);label('S T A R P O R T',0,260,18,lit);box(-161,248,53,5,red);box(113,248,43,5,light)
  });
  for(let j=0;j<6;j++){let x=1024+j*128,y=485-j*17;poly([x,y,x+28,y-5,x+37,609,x-13,609],shade);box(x-16,584,60,26,shade);box(x-12,593,53,5,light);poly([x-36,y+2,x+64,y-14,x+36,y+24,x-13,y+32],ink);line([x+11,y+16,x+10,581],ivory,3,.52)}
  group(982,476,1,-.135,()=>{
   box(0,0,690,27,deep);box(0,3,690,4,light);line([0,-13,689,-13],shade,2);
   for(let j=0;j<32;j++)box(j*22,-13,2.5,17,ink);
   for(let k=0;k<3;k++)group(k*149+127,-46,1,0,()=>{
    box(0,0,146,42,ink,7);box(0,0,146,36,ivory,5);box(0,4,146,8,red,2);box(1,29,144,4,red);
    for(let n=0;n<10;n++)box(9+n*13,11,10,12,dark?lit:blue,2);for(let x of [12,122])spot(x,42,5,deep)
   })
  });
 }
 function train(){
  let h=(y,x)=>550+(y-550)*(x+590)/1030;
  function panel(x,r,t,b,c){poly([x,h(t,x),r,h(t,r),r,h(b,r),x,h(b,x)],c)}
  for(let [y,y2,c] of [[289,713,ink],[308,677,red],[307,333,ivory],[347,496,shade],[499,536,ivory],[541,548,brass],[625,635,ink],[637,641,light],[666,708,blue]])panel(-30,470,y,y2,c);
  let rt=451;
  for(let j=0;j<8;j++){let l=rt-(rt+590)*(j%3===0?.075:.105);
   panel(l+6,rt-6,358,479,deep);panel(l+10,rt-10,363,471,dark?light:glass);panel(l+15,rt-16,363,383,shade);line([l+9,h(401,l),rt-6,h(401,rt)],ink,4);
   if(j%3===0){panel(l,l+3,340,663,ink);panel(rt-3,rt,340,663,ink);panel(l+9,rt-21,597,604,shade);for(let x of [l+8,rt-13])panel(x,x+3,552,581,lit)}rt=l
  }
  group(462,277,1,0,()=>{
   line([34,3,1,-23,52,-64,126,-64],ink,5);line([56,3,29,-25,76,-64],ink,3);line([-20,-65,135,-65],ink,5);
   for(let x of [49,142])box(x,-18,40,27,ink,8);
   box(-19,0,266,416,deep,85);box(-15,6,262,382,ivory,73);box(-12,14,251,367,red,64);
   box(-11,244,250,101,red,15);box(-17,353,267,44,ink,17);box(-19,354,269,8,brass,4);box(-24,350,277,6,ivory,3);
   box(16,372,196,56,deep,12);for(let y=376;y<=412;y+=9)box(23,y,182,3,glass);
   box(65,379,108,43,ink,8);box(76,388,84,34,deep,6);box(85,392,65,17,glass,3);
   for(let x of [10,185]){box(x,386,37,38,deep,9);box(x+3,390,31,7,shade,2)}
   box(-14,83,259,140,ivory,12);box(-11,65,254,134,ivory,22);box(-4,73,240,119,ink,18);
   for(let x of [5,122]){g.save();box(x,83,105,99,glass,12);g.clip();fade(83,101,shade,water);poly([x-6,162,x+66,66,x+110,66,x+38,162],ivory,.27);
    for(let dx of [0,12,82])line([x-20+dx,173,x+47+dx,80],cloud,5,.15);poly([x-4,168,x+62,152,x+112,160,x+112,190,x-4,190],ink);g.restore();
    line([x+41,189,x+79,142],deep,4);line([x+88,162,x+72,103],deep,3)}
   box(59,24,115,40,deep,8);label('O R B I T',116,44,13,lit);
   for(let y of [35,44,53]){box(12,y,36,3,ivory,1.5);box(183,y,35,3,ivory,1.5)}
   for(let x of [24,208]){spot(x,261,27,ink);spot(x,261,22,brass);spot(x,261,17,lit);spot(x,261,11,sun);glow(x,261,dark?125:40,sun,dark?.54:.22);box(x-17,301,34,13,ink,5);box(x-10,305,20,6,red,3)}
   for(let y of [238,243,248])box(52,y,128,2,lit);spot(116,253,47,ivory);spot(116,253,42,deep);ring(116,253,36,light,2);label('07',116,252,37,lit);
   for(let j=0;j<8;j++)box(71+j*12,316,7,19,ink,3);for(let x of [-30,241])box(x,133,17,41,ink,7);
   line([1,34,5,26,19,15,47,10,187,10,201,13],lit,2)
  })
 }
 function platform(){
  poly([0,624,877,624,1600,809,1600,900,0,900],ink);
  for(let j=0;j<24;j++)line([j*42-83,652,j*42+130,902],glass,15);
  for(let x of [48,177,270,405])for(let [c,w] of [[deep,17],[shade,8],[ivory,2]])line([x+469,624,x-171,900],c,w);
  poly([896,610,1069,610,1600,778,1600,900,40,900],blue);poly([896,610,1060,610,1600,780,1600,900,151,900],dark?glass:ridge);
  for(let j=0;j<=13;j++)line([974,610,201+j*136,908],ink,1.8,.5);
  for(let y of [627,636,647,662,685,720,770,839]){let x=900-(y-610)*2.57,r=1062+(y-610)*3.18;line([x,y,r,y],ink,1.7,.61);line([x,y+2,r,y+2],ivory,1,.27)}
  poly([916,610,920,610,388,900,244,900],brass);
  for(let j=0;j<=58;j++){let q=j*j/3364,x=920-q*639,y=610+q*290;line([x,y,x+q*104,y],lit,1+q*5)}
  line([151,900,896,610],ivory,5);line([994,609,1252,900],ivory,1.5,.52);
  for(let j=0;j<10;j++){let z=.13+j*j*.014,x=1053+z*457,y=605+z*149;box(x,y-z*117,8*z,124*z,ink,2);spot(x+4*z,y-z*117,z*6,ivory)}
  line([1047,606,1610,647],deep,7);line([1047,612,1610,718],deep,3);line([1047,609,1610,672],ink,2)
 }
 function detail(){
  for(let z of [.14,.23,.37,.62,1.09])group(1065+z*389,608+z*161,z,0,()=>{
   poly([-20,0,-11,-78,-5,-410,5,-410,11,-78,20,0],ink);box(-24,-15,48,16,deep,3);box(-11,-300,22,16,ink,2);
   poly([-78,-429,0,-460,78,-429,78,-387,-78,-387],deep);box(-65,-421,130,23,lit,6);spot(0,-460,8,ink);spot(0,-461,4,light);box(-3,-383,2,295,light,0,.64);glow(0,-416,dark?144:54,sun,dark?.4:.2)
  });
  group(332,150,1,0,()=>{
   for(let x of [21,240])box(x,-175,5,186,deep);box(-7,-6,285,126,deep,12);box(-2,-2,273,114,ivory,9);box(2,2,265,106,ink,6);spot(40,42,29,light);
   label('07',40,42,25,deep);label('星 港 总 站',163,41,30,lit);box(12,76,239,2,ivory);label('S T A R P O R T',133,93,11,light);
   for(let j=0;j<4;j++)spot(j%2*253+8,Math.floor(j/2)*94+7,2,brass)
  });
  group(160,607,1,0,()=>{
   box(-13,-488,26,718,deep);box(-13,-488,6,641,shade);box(-103,-162,212,320,deep,15);box(-96,-155,198,301,red,12);box(-88,-145,175,220,copper,8);
   box(-79,-117,149,83,ink,6);box(-73,-111,137,71,shade,3);label('TICKETS',-1,-69,19,lit);
   for(let j=0;j<8;j++){let x=-65+j*14;poly([x,-102,x+9,-102,x+4,-94,x-5,-94],light)}
   box(-87,-12,175,91,ivory,6);box(-68,0,79,12,deep,3);box(-60,6,61,11,lit);
   for(let j=0;j<6;j++)box(-67+j%3*28,29+Math.floor(j/3)*19,18,12,j===5?red:ink,3);
   spot(51,26,22,deep);ring(51,26,16,light,2);line([43,19,51,32,58,19],ivory,3);label('07   PASSES   •   EXPRESS',0,91,8,deep);
   box(-100,103,202,42,deep,4);for(let j=0;j<14;j++)box(-79+j*12,115,6,12,shade);
   spot(0,-219,60,deep);spot(0,-219,54,ivory);spot(0,-219,46,red);box(-63,-234,126,30,ink,3);label('S T A R P O R T',0,-219,10,lit)
  });
  group(1266,675,1,0,()=>{
   box(-28,21,56,31,ink,4);box(-14,-78,28,103,deep,3);box(-60,-137,120,138,ink,19);box(-55,-131,110,121,red,14);
   box(-56,-100,112,25,deep,4);box(-39,-91,78,5,ivory);box(-23,-61,46,30,ivory,2);line([-22,-60,0,-43,22,-60],red,3);box(-36,-122,72,5,copper,2)
  });
  group(1046,777,1.33,0,()=>{
   poly([-101,11,-39,10,106,42,-10,53,-122,59],deep,.4);box(-15,-79,56,27,deep,6);box(-9,-73,44,18,shade,3);box(-67,-58,163,101,deep,12);
   box(-63,-52,155,86,brass,9);box(-59,-48,147,77,copper,7);for(let x of [-36,50]){box(x,-51,9,86,ink);box(x-2,-10,13,12,lit,2)}box(-64,-25,160,4,ink);
   for(let x of [-52,71])spot(x,41,7,ink);group(7,4,1,-.16,()=>{box(-18,-14,42,28,lit,3);label('07',2,0,18,ink)})
  })
 }
 coast();platform();line([-9,178,669,216,1218,94,1660,-8],ink,2);line([-10,83,682,214,1306,129,1635,34],ink,2);train();
 poly([0,0,211,0,673,87,681,106,0,179],deep);poly([0,11,603,93,0,152],blue);
 for(let x=0;x<550;x+=54)line([x,21+x*.127,x+20,154-x*.093],ink,10);
 line([-10,154,680,96],shade,8);line([-10,171,677,108],copper,4);line([55,138,231,123],lit,8);line([338,115,480,104],lit,6);
 detail();write(name+'.png',canvas.toBuffer('image/png'));
 // Interior illustration for the main menu.
 box(0,0,1600,900,blue);g.save();box(81,112,1104,518,deep,81);g.clip();group(-125,86,.91,0,coast);
 for(let x of [20,339,864,1012]){poly([x,104,x+81,104,x-190,634,x-269,634],ivory,.13);line([x+108,104,x-161,634],ivory,9,.12)}g.restore();
 for(let [d,w,c] of [[6,19,deep],[19,8,ivory],[29,9,copper]]){g.beginPath();g.roundRect(81-d,112-d,1104+d*2,518+d*2,81+d);g.lineWidth=w;g.strokeStyle=c;g.stroke()}
 for(let y of [19,47,61])box(0,y,1600,3,copper);box(0,659,1600,241,deep);box(0,653,1600,18,copper,5);box(0,657,1600,5,ivory,2);
 for(let x of [286,1075]){box(x,99,31,543,deep,12);box(x+7,99,4,538,light,2);box(x+18,99,5,543,shade)}
 for(let x=1231;x<1600;x+=78){box(x,89,64,519,ink,24);box(x+6,91,51,516,shade,20);box(x+12,96,4,499,light,2,.45)}
 for(let x=1033;x<1600;x+=134){box(x,527,196,395,deep,48);box(x+5,534,180,368,red,34);box(x+21,551,104,97,ivory,12)}
 box(450,755,760,177,ink,46);box(455,751,747,27,copper,16);
 group(858,662,1.44,-.032,()=>{box(-101,-83,200,149,deep,17);box(-78,-108,151,62,deep,11);box(-71,-101,137,32,shade,5);box(-97,-78,192,127,copper,11);box(-91,-73,179,113,ink,9);box(-84,-66,165,32,lit,4);
  for(let n=0;n<30;n++)box(-78+n*5,-60,1.4,n%5===0?14:7,ink);box(10,-65,3,30,red,1);for(let j=0;j<8;j++)box(-78,j*7-22,91,3,shade,1.5);
  spot(49,3,30,deep);spot(49,3,25,ivory);ring(49,3,21,ink,2);line([49,2,57,-10],red,4);label('FM   07',-44,-41,7,deep)});
 write('menu-'+name+'.png',canvas.toBuffer('image/png'));
}
// App mark, also used in Windows notification area.
function mark(size){
 const c=createCanvas(size,size),p=c.getContext('2d');p.scale(size/256,size/256);
 const ramp=p.createLinearGradient(25,0,170,256);ramp.addColorStop(0,'#23697a');ramp.addColorStop(1,'#0a2039');
 p.fillStyle=ramp;p.beginPath();p.roundRect(4,4,248,248,62);p.fill();
 p.lineWidth=9;p.strokeStyle='#a0e9d5';p.beginPath();p.roundRect(36,43,184,168,37);p.stroke();
 p.fillStyle='#ffca81';p.beginPath();p.arc(153,99,25,0,Math.PI*2);p.fill();
 p.beginPath();p.moveTo(34,159);p.lineTo(89,105);p.lineTo(159,178);p.lineTo(188,148);p.lineTo(220,179);p.lineTo(213,196);p.lineTo(190,211);p.lineTo(65,211);p.lineTo(36,188);p.closePath();p.fillStyle='#74d6c7';p.fill();
 p.strokeStyle='#185165';p.beginPath();p.moveTo(54,198);p.quadraticCurveTo(111,144,198,202);p.stroke();
 return c.toBuffer('image/png')
}
const sizes=[16,24,32,48,64,128,256],parts=sizes.map(mark),head=Buffer.alloc(6+16*sizes.length);
head.writeUInt16LE(1,2);head.writeUInt16LE(sizes.length,4);let offset=head.length;
parts.forEach((img,i)=>{let j=6+i*16;head[j]=head[j+1]=sizes[i]%256;head.writeUInt16LE(1,j+4);head.writeUInt16LE(32,j+6);head.writeUInt32LE(img.length,j+8);head.writeUInt32LE(offset,j+12);offset+=img.length});
write('ScenePack.ico',Buffer.concat([head,...parts]));write('mark.png',parts.at(-1));
