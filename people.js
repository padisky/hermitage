/* people.js: the human body, and the switch that lets the same wound, ragdoll and pain code run for any creature */
const makeRig=(kind,who,build)=>{const old=[root,J,PARTS,ALL];root=new T.Object3D();scene.add(root);J={};PARTS={};build();ALL=Object.values(PARTS);const C={kind,who,root,J,PARTS,ALL};[root,J,PARTS,ALL]=old;return C};
const TROLLC={kind:'troll',who:'troll',It:'It',root,J,PARTS,ALL,M:TROLL,shove:SHOVE,blood:60,fatal:34,floor:14,E:6000,D:.4,knock:1.05,min:180,tough:1};
/* one man: skin, a tunic, trousers, boots, hair. Skin under cloth is only drawn once the cloth is torn */
const ragged=(d=.13,top=0)=>(x,w,h)=>{x.beginPath();x.moveTo(0,h);for(let i=0;i<=22;i++)x.lineTo(i/22*w,h-(i%2?rr_(.01,d*.45):rr_(d*.4,d))*h);x.lineTo(w,h);x.closePath();x.fill();for(let i=0;i<4;i++){const X=Math.random()*w,L=rr_(.1,.3)*h;x.beginPath();x.moveTo(X-1.6,h);x.lineTo(X+rr_(-2,2),h-L);x.lineTo(X+2,h);x.fill()}},
 hairCut=(x,w,h)=>{x.beginPath();x.moveTo(w*.27,h);for(let i=0;i<=12;i++)x.lineTo(w*(.27+.46*i/12),h*(.36+(i%2?.09:0)+.1*Math.abs(i/6-1)));x.lineTo(w*.73,h);x.fill();ragged(.12)(x,w,h)};
const matsOf=o=>({skin:painted('skin',o.skin),face:painted('face',o.skin,{hair:o.hair,beard:o.beard,crop:1}),cloth:painted('cloth',o.shirt,{side:T.DoubleSide}),hem:painted('cloth',o.shirt,{side:T.DoubleSide,cut:ragged()}),pant:painted('cloth',o.pant),boot:painted('leather',o.boot||0x35271c),hair:painted('cloth',o.hair,{side:T.DoubleSide,cut:hairCut}),bald:o.bald});
const handF=(p,c,s)=>{const[x,y,z]=p;return y<-.13?[x+(c>0?-.005*Math.abs(Math.sin((y+.13)*75)):0),y,z]:p};
const FOOT=[[-.1,0,0],[-.092,.03,.028],[-.06,.045,.04],[.02,.042,.043,-.002],[.1,.03,.05,.012],[.155,.018,.034,.022],[.17,0,0,.024]];
const manBuild=(M,extra)=>()=>{jnt('hips',root,0,.95,0);jnt('spine',J.hips,0,.2,0);jnt('neck',J.spine,.02,.42,0);
 for(const[s,k]of[['L',-1],['R',1]]){jnt('shoulder_'+s,J.spine,0,.35,.25*k);jnt('elbow_'+s,J['shoulder_'+s],0,-.3,0);jnt('hip_'+s,J.hips,0,-.03,.1*k);jnt('knee_'+s,J['hip_'+s],0,-.44,0)}
 const BN=0xe9dfc6,S=SHAPE,under=(K,g)=>{const m=mesh(loft(K,{n:14}),M.skin,null,g);m.userData.under=1;m.visible=false},cl=(geo,m,at,g)=>{const o=mesh(geo,m,at,g);o.userData.cl=1;return o};
 let g=limbDef('belly','hips',[0,.08,0],[.12,.13,.17],22);under(S.belly,g);cl(loft([[-.31,.155,.21,.004],[-.2,.138,.2],[-.1,.126,.187],[-.02,.112,.165],[.06,.108,.15],[.16,.106,.15]],{n:20}),M.hem,null,g);cl(loft([[-.045,.118,.17],[-.03,.124,.176],[0,.122,.172],[.015,.114,.162]],{n:18,rows:5}),M.boot,null,g);mesh(box(.016,.05,.045),0x6e5a2c,[.122,-.016,0],g);cl(loft([[-.05,.02,.03],[-.04,.03,.04],[.03,.028,.038],[.045,.01,.02]],{n:8,rows:5}),M.boot,[.03,-.06,.185],g);inner('belly','Guts',new T.TorusGeometry(.055,.028,5,8),0xc98f78,[.02,0,0],[0,1.2,0]);inner('belly','Spine',box(.035,.26,.04),BN,[-.06,0,0]);
 g=limbDef('chest','spine',[0,.2,0],[.13,.2,.2],24,'belly');under(S.chest,g);cl(loft(grow(slice(S.chest,-.235,.222),.013),{n:22,rows:14}),M.cloth,null,g);cl(loft([[.185,.085,.12,-.014],[.215,.075,.09,-.018],[.238,.066,.075,-.018]],{n:14,rows:4}),M.cloth,null,g);{const b=cl(new T.TorusGeometry(.2,.014,5,26),M.boot,[.004,.02,0],g);b.rotation.set(.75,Math.PI/2,0);b.scale.set(1.02,1.2,1)}
 for(let i=0;i<4;i++)sc(inner('chest','Ribs',new T.TorusGeometry(.11,.011,4,10),BN,[0,.11-i*.07,0],[Math.PI/2,0,0]),.9,1.35,1);for(const z of[-.08,.08])sc(inner('chest','Lung',ball(.065),0xd08a86,[.0,.02,z]),.7,1.5,.8);inner('chest','Heart',ball(.042),0x9c2a38,[.03,.01,-.03]);inner('chest','Spine',box(.035,.4,.04),BN,[-.085,0,0]);
 g=limbDef('head','neck',[.02,.14,0],[.1,.13,.09],5,'chest');mesh(loft(S.head,{n:30,rows:32,f:faceF}),M.face,null,g);if(!M.bald)cl(loft(grow(slice(S.head,-.09,.153),.012),{n:20,rows:10,f:(p,c)=>[p[0]-(c<0?.012:0),p[1]+(p[1]>.12?.008:0),p[2]]}),M.hair,null,g);sc(inner('head','Skull',ball(.1),BN,[0,.03,0]),.95,1,.68);inner('head','Brain',ball(.06),0xd98f93,[-.01,.06,0]);sc(inner('head','Neck bone',box(.03,.12,.03),BN,[-.04,-.13,0]),1,1,1);
 for(const s of['L','R']){const k=s=='L'?-1:1;g=limbDef('upperarm_'+s,'shoulder_'+s,[0,-.14,0],[.055,.17,.055],2.5,'chest');mesh(loft(S.upperarm,{n:14}),M.skin,null,g);cl(loft(grow(slice(S.upperarm,-.075,.185),.014),{n:14,rows:9}),M.cloth,null,g);inner('upperarm_'+s,'Arm bone',cyl(.016,.016,.3,5),BN);
  g=limbDef('forearm_'+s,'elbow_'+s,[0,-.17,0],[.05,.2,.05],2,'upperarm_'+s);mesh(loft(S.forearm,{n:16,rows:22,f:handF}),M.skin,null,g);{const t=mesh(loft([[-.035,0,0],[-.028,.011,.011],[.02,.012,.012],[.03,.004,.004]],{n:7,rows:5}),M.skin,[.052,-.158,-.022*k],g);t.rotation.set(.5*k,0,-.5);t.userData.nm=1}cl(loft(grow(slice(S.forearm,-.085,.06),.008),{n:14,rows:7}),M.boot,null,g);inner('forearm_'+s,'Forearm bones',cyl(.014,.014,.28,5),BN);
  g=limbDef('thigh_'+s,'hip_'+s,[0,-.21,0],[.085,.24,.085],8,'belly');under(S.thigh,g);cl(loft(grow(S.thigh,.012),{n:16}),M.pant,null,g);inner('thigh_'+s,'Thigh bone',cyl(.022,.022,.42,5),BN);
  g=limbDef('shin_'+s,'knee_'+s,[0,-.23,0],[.065,.25,.065],4,'thigh_'+s);under(S.shin,g);cl(loft(grow(slice(S.shin,-.03,.235),.012),{n:14,rows:9}),M.pant,null,g);cl(loft([[-.23,.046,.042],[-.17,.048,.044],[-.1,.05,.046,-.004],[-.02,.066,.06,-.01],[.035,.076,.07,-.014],[.05,.066,.062,-.014]],{n:14,rows:10}),M.boot,null,g);{const f=cl(loft(FOOT,{n:12}),M.boot,[.005,-.203,0],g);f.rotation.z=-Math.PI/2}inner('shin_'+s,'Shin bone',cyl(.018,.018,.42,5),BN)}
 PARTS.head.neck=1;if(extra)extra(M)};
const HAIRS=[0x241c16,0x4a3522,0x141110,0x5b4027,0x6d675e],TONES=[0x9a7258,0x8c664c,0xa57f66,0x7b563f],SHIRTS=[0x33383b,0x3a2d20,0x2b3227,0x3f1f1f,0x2b2832,0x453f30,0x252322],PANTS=[0x322c25,0x282a2c,0x3b3022];
const pick_=A=>A[Math.random()*A.length|0],someMats=i=>matsOf({skin:pick_(TONES),hair:pick_(HAIRS),beard:Math.random()<.55,bald:Math.random()<.18,shirt:SHIRTS[i%SHIRTS.length],pant:PANTS[i%3]});
const MANC=makeRig('man','man',manBuild(someMats(0)));
// you: the same body in a worn, hooded cloak
const MEC=makeRig('man','you',manBuild(matsOf({skin:0x946e55,hair:0x1f1813,beard:1,shirt:0x4b1f1e,pant:0x2b2620}),()=>{const hood=painted('cloth',0x211d1b,{side:T.DoubleSide,cut:(x,w,h)=>{x.beginPath();x.ellipse(w/2,h*.6,w*.17,h*.34,0,0,7);x.fill();x.fillRect(w*.38,h*.7,w*.24,h*.3)}}),cape=painted('cloth',0x211d1b,{side:T.DoubleSide,cut:(x,w,h)=>{x.fillRect(w*.24,h*.12,w*.52,h);ragged(.12)(x,w,h)}});
 const a=mesh(loft([[-.2,.1,.13,-.02],[-.12,.105,.105,-.02],[0,.128,.105,-.014],[.09,.128,.1,-.022],[.15,.1,.07,-.045],[.19,.05,.035,-.085],[.21,0,0,-.11]],{n:22,rows:14}),hood,null,PARTS.head.g),b=mesh(loft([[-.6,.2,.27,-.05],[-.3,.175,.25,-.04],[0,.16,.235,-.02],[.13,.15,.24,-.01],[.2,.11,.16,-.012],[.235,.08,.09,-.014]],{n:26,rows:16}),cape,null,PARTS.chest.g);for(const m of[a,b])m.userData.hood=m.userData.nm=1}));
Object.assign(MANC,{It:'He',M:84,shove:900,blood:5,fatal:3.1,floor:1.3,E:420,D:.12,knock:.9,min:25,tough:.035});
Object.assign(MEC,{It:'You',me:1,M:80,shove:900,blood:5,fatal:3.1,floor:1.3,E:420,D:.12,knock:.9,min:25,tough:.035});
for(const C of[TROLLC,MANC,MEC])for(const P of C.ALL)P.C=C;
let whoNow=()=>TROLLC;
/* determination: how much pain someone can take before the body switches off */
let WILL=1000,MYWILL=1000;const will=()=>(whoNow().me?MYWILL:WILL)/1000,grit=()=>100*will()**.6;
/* joules a blunt blow needs to burst a part instead of only breaking it */
/* every man after the first gets a body of his own, with his own shirt */
let menMade=1;const MAN0={It:'He',M:84,shove:900,blood:5,fatal:3.1,floor:1.3,E:420,D:.12,knock:.9,min:25,tough:.035};
function newMan(){const i=menMade++;const C=Object.assign(makeRig('man','man',manBuild(someMats(i))),MAN0);for(const P of C.ALL)P.C=C;return C}
const BURST={man:{head:850,chest:3500,belly:3000,limb:1300},troll:{head:22000,chest:70000,belly:60000,limb:18000}};
/* hand weapons. J: what an ordinary person puts into one blow. hit and dur: seconds */
const ARMS=/^(spear|axe|sword|knife|mace)$/,WP={
 fist:{J:55,kg:4,len:.1,hit:.13,dur:.42,cost:5,way:'thrust',w:{R:.04,sharp:0,hard:.5}},
 knife:{J:65,len:.36,hit:.1,dur:.27,cost:2.5,way:'thrust',w:{R:.013,sharp:.95,hard:1,cut:.05,thin:1,max:.2}},
 sword:{J:135,len:.98,hit:.21,dur:.45,cost:5,way:'slash',w:{R:.05,sharp:.95,hard:1,edge:.12,wedge:.05,t0:.0015,cut:.13,max:.2}},
 axe:{J:140,len:.55,hit:.23,dur:.5,cost:5.5,way:'slash',w:{R:.05,sharp:.95,hard:1,edge:.1,cut:.11,max:.14}},
 mace:{J:165,len:.72,hit:.29,dur:.62,cost:7.5,way:'slash',w:{R:.032,sharp:0,hard:1,max:.1}},
 spear:{J:120,len:1.9,hit:.17,dur:.42,cost:5,way:'thrust',w:{R:.022,sharp:.95,hard:1,cut:.07,thin:1,max:.5}},
 log:{J:130,len:1.9,hit:.3,dur:.7,cost:9,way:'thrust',w:{sharp:0,hard:.6,max:.5}},
 stone:{J:120,len:.3,hit:.36,dur:.75,cost:8,way:'slash',w:{R:.05,sharp:0,hard:.9,max:.05}}};
const ITEM={spear:{kg:1.3,t:3,L:1.9},axe:{kg:.9,t:5,L:.5},sword:{kg:1.2,t:4,L:.95},knife:{kg:.3,t:3,L:.34},mace:{kg:1.7,t:6,L:.68}},item=(k,id)=>({k,mat:'Iron',kg:ITEM[k].kg,t:ITEM[k].t,sharp:k=='mace'?0:95,a:[0,0,0],b:[ITEM[k].L,0,0],id,loose:1});
