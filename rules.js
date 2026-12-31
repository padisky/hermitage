/* rules.js: every number that decides an outcome. No drawing, no physics engine. */
let HAND=450;
const GRAV=14,TROLL=1100,SHOVE=4200,HANDLE=.45,CRANKSPEED=9,DRUM=.12,BLEED=.38;
const rad=a=>a*Math.PI/180;
// rho kg/m3, hard 0..1 (keeps its point), bend and shear strength in Pa
const MATS={Pine:{rho:500,hard:.3,bend:28e6,shear:5e6,c:0xb58a55},Oak:{rho:750,hard:.6,bend:46e6,shear:8e6,c:0x8a5f38},Ironwood:{rho:1150,hard:1,bend:75e6,shear:13e6,c:0x57382c},Iron:{rho:7800,hard:1,bend:220e6,shear:90e6,c:0x5d6064},Stone:{rho:2600,hard:.9,bend:20e6,shear:12e6,c:0x77736a}};
const ROPEK={Rope:{max:16000,c:0xc9b68c,r:.035},Chain:{max:70000,c:0x55585c,r:.05}};
const COL={none:0x3a322b,red:0xd02a30,blue:0x3f78b8,yellow:0xd9a92e};
// res: pressure needed to push through (Pa). brk: energy that cracks the bone through the skin (J). bleed: litres per second
const l=(n,t,res,o={})=>({n,t,res,...o}),HIDE=t=>l('Hide',t,1.8e6);
/* a human: the same kind of layers, only much thinner */
function thinLayers(part,z,at){const c=Math.abs(z)<.03,S=l('Skin',.004,1.4e6),{x=.09,y=0}=at||{},neck=()=>[S,...(Math.abs(z)>.018?[l('Muscle',.012,6e5,{bleed:.1}),l('Neck artery',.012,3e5,{bleed:2.6})]:[l('Throat',.028,3e5,{bleed:.7})]),l('Neck bone',.03,8e6,{bone:1,brk:230}),l('Back of the neck',.02,6e5,{bleed:.1})];switch(part.replace(/_[LR]$/,'')){
 case'head':if(at&&y<-.118)return neck();if(at&&x>.045&&Math.abs(y-.018)<.02&&Math.abs(z)>.01&&Math.abs(z)<.055)return[S,l('Eye',.02,1.5e5,{bleed:.12}),l('Brain',.12,2e5,{bleed:.6}),l('Back of the skull',.008,1.1e7,{bone:1,brk:9e9})];if(at&&x>.03&&y<-.05)return[S,l('Jaw',.014,9e6,{bone:1,brk:80}),l('Throat',.05,3e5,{bleed:.6}),l('Neck bone',.03,8e6,{bone:1,brk:300})];return[S,l('Skull',.008,1.1e7,{bone:1,brk:95}),l('Brain',.14,2e5,{bleed:.6}),l('Back of the skull',.008,1.1e7,{bone:1,brk:9e9})];
 case'chest':{if(at&&y>.185)return neck();const h=Math.abs(z+.025)<.05&&y>-.07&&y<.1;return[S,l('Muscle',.02,6e5,{bleed:.05}),l('Ribs',.008,8e6,{bone:1,brk:115}),...(h?[l('Heart',.06,4e5,{bleed:2.5})]:[]),l('Lung',.08,2e5,{bleed:.35}),...(c?[l('Spine',.04,9e6,{bone:1,brk:9e9})]:[l('Lung',.05,2e5,{bleed:.2})]),l('Back',.03,6e5,{bleed:.05})]}
 case'belly':return[S,l('Fat',.02,3e5,{bleed:.02}),l('Muscle',.015,6e5,{bleed:.06}),...(at&&y>.04&&z>.01?[l('Liver',.07,2.5e5,{bleed:.7})]:[]),l('Guts',at&&y<-.1?.07:.12,2.5e5,{bleed:.3}),...(at&&y<-.1?[l('Hip bone',.02,9e6,{bone:1,brk:420})]:c?[l('Spine',.04,9e6,{bone:1,brk:9e9})]:[]),l('Back',.04,6e5,{bleed:.05})];
 case'thigh':return[S,...(z*(/_L$/.test(part)?1:-1)>.02&&at?[l('Leg artery',.02,4e5,{bleed:1.6})]:[]),l('Muscle',.055,6e5,{bleed:.28}),l('Thigh bone',.03,9e6,{bone:1,brk:240}),l('Back muscle',.05,6e5,{bleed:.1})];
 case'shin':return[S,l('Shin bone',.026,9e6,{bone:1,brk:150}),l('Calf',.06,6e5,{bleed:.12})];
 case'upperarm':return[S,l('Muscle',.025,6e5,{bleed:.15}),l('Arm bone',.022,8e6,{bone:1,brk:115}),l('Back muscle',.025,6e5,{bleed:.08})];
 default:return[S,l('Muscle',.018,6e5,{bleed:.1}),l('Forearm bones',.018,8e6,{bone:1,brk:90}),l('Back muscle',.015,6e5,{bleed:.05})]}}
function layers(part,z,R){const c=Math.abs(z)<.16+R*.5;
 switch(part.replace(/_[LR]$/,'')){
 case'head':return[HIDE(.02),l('Skull',.04,1.1e7,{bone:1,brk:2600}),l('Brain',.24,2e5,{bleed:2}),l('Back of the skull',.05,1.1e7,{bone:1,brk:9e9})];
 case'chest':return[HIDE(.04),l('Muscle',.06,6e5,{bleed:.4}),l('Ribs',.02,8e6,{bone:1,brk:1900}),l('Lung',.22,2e5,{bleed:2.2}),...(c?[l('Heart',.13,4e5,{bleed:7}),l('Spine',.1,9e6,{bone:1,brk:9e9})]:[l('Lung',.12,2e5,{bleed:1.2})]),l('Back',.15,6e5,{bleed:.4})];
 case'belly':return[HIDE(.04),l('Fat',.12,3e5,{bleed:.15}),l('Muscle',.05,6e5,{bleed:.5}),l('Guts',.32,2.5e5,{bleed:1.6}),...(c?[l('Spine',.1,9e6,{bone:1,brk:9e9})]:[]),l('Back',.2,6e5,{bleed:.4})];
 case'thigh':return[HIDE(.03),l('Muscle',.09,6e5,{bleed:.6}),l('Thigh bone',.08,9e6,{bone:1,brk:3000}),l('Back muscle',.12,6e5,{bleed:.5})];
 case'shin':return[HIDE(.03),l('Shin bone',.06,9e6,{bone:1,brk:2500}),l('Calf',.1,6e5,{bleed:.4})];
 case'upperarm':return[HIDE(.02),l('Muscle',.05,6e5,{bleed:.5}),l('Arm bone',.05,8e6,{bone:1,brk:1500}),l('Back muscle',.05,6e5,{bleed:.4})];
 default:return[HIDE(.02),l('Muscle',.04,6e5,{bleed:.4}),l('Forearm bones',.05,8e6,{bone:1,brk:1300}),l('Back muscle',.04,6e5,{bleed:.3})]}}
const NAME={head:'head',chest:'chest',belly:'belly',thigh:'thigh',shin:'shin',upperarm:'upper arm',forearm:'forearm'},label=p=>(p.endsWith('_L')?'left ':p.endsWith('_R')?'right ':'')+((typeof whoNow!='undefined'&&whoNow()&&whoNow().names)||NAME)[p.replace(/_[LR]$/,'')];
// weapon {R radius m, sharp 0..1, hard}, m kg, v m/s
function strike(part,w,m,v,z=0,behind=false){
 const{R,sharp:s,hard}=w;const M=w.M||TROLL,K=w.tough||1;let lay=w.tough<1?thinLayers(part,z,w.at):layers(part,z,R);if(behind)lay=[lay[0],...lay.slice(1).reverse()];
 /* armour is simply one more layer on the outside. What it stops still arrives as a blunt blow, only weaker */
 const G=w.arm;if(G)lay=[l(G.n,G.t,w.edge?G.E:G.P,{arm:1}),...lay];
 let E0=.5*m*v*v*M/(m+M);if(G&&w.blunt)E0*=G.pass;let E=E0,x=0,r=R*(1-s)**1.6+.01*s;const tan=Math.tan(rad(50-38*s));
 const out=lay.map(q=>({n:q.n,f:0,state:'untouched',q}));
 if(w.blunt){const i=out.findIndex(o=>o.q.bone&&o.q.brk<1e6);if(i>=0&&E0>out[i].q.brk*w.blunt){out[i].state='broken';out[i].f=1;const k=out[i+1];if(k&&E0>out[i].q.brk*w.blunt*4){k.state='crushed';k.f=.6}}else if(G&&i>=0&&E0>out[i].q.brk*w.blunt*.62)out[i].state='cracked';if(G)out[0].state=G.mark;return{part,E0,left:0,depth:0,hole:0,out,bleed:out.some(o=>o.state=='crushed')?.5*K**.5*BLEED:0,pierced:false,through:false,severed:false,stuck:false,blunt:true}}
 for(const o of out){const q=o.q;let y=0;if(q.bone)r+=.02*s*(1-hard)+.004;
  while(y<q.t&&E>0&&!(x>=w.max)){if(w.pre&&!q.arm&&x<w.pre){y+=.004;x+=.004;continue}const a=Math.min(R,r+x*tan),S=w.edge?w.edge*((w.t0||.0025)+(w.wedge||.2)*x):Math.PI*a*a;E-=q.res*S*.004*(q.bone&&w.edge?2.4:1);if(E>0){y+=.004;x+=.004}}
  o.f=Math.min(1,y/q.t);if(o.f>0)o.state=o.f>=1?(q.bone?'broken':'pierced'):(q.bone?'cracked':'torn');if(E<=0||x>=w.max)break}
 const pierced=out[0].f>=1&&(!G||out[1].f>=1);if(G&&!pierced){E0*=G.pass;if(out[0].f<1)out[0].state=G.mark}
 for(const o of out)if(o.q.bone&&o.f<1&&E0>o.q.brk)o.state='broken';
 const hole=w.cut||Math.min(R,r+x*tan),through=out.every(o=>o.f>=1),limb=!/chest|belly/.test(part);
 if(part=='head'&&!pierced&&E0>6000*K){const b=out.find(o=>o.n=='Brain');b.state='crushed'}
 let bleed=0,burst=0;if(!pierced&&/chest|belly/.test(part)&&E0>8000*K){const o=out.find(o=>/Lung|Guts/.test(o.n));o.state='crushed';burst=1.4*(K<1?.1:1)}if(pierced)for(const o of out)bleed+=(o.q.bleed||0)*o.f*Math.min(2.2,hole/.09);
 return{part,E0,left:Math.max(0,E),depth:x,hole,out,bleed:(bleed+burst)*BLEED,pierced,through,severed:limb&&through&&!w.thin,stuck:pierced&&!limb&&x>.28}}
