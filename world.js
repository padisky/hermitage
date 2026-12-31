/* world.js: everything that is only drawn. Swap any model here without touching the physics. */
const $=i=>document.getElementById(i),T=THREE,V=(x=0,y=0,z=0)=>new T.Vector3(x,y,z);
const cv=$('c');let ren;
try{ren=new T.WebGLRenderer({canvas:cv,antialias:false})}catch(e){$('tip').textContent='This browser could not start 3D graphics (WebGL).';throw e}
ren.localClippingEnabled=true;ren.shadowMap.enabled=true;ren.shadowMap.type=T.PCFShadowMap;
const scene=new T.Scene(),FOG=0x6d6a61;scene.background=new T.Color(FOG);
const camO=new T.OrthographicCamera(-1,1,1,-1,.1,140),FOV=32,camP=new T.PerspectiveCamera(FOV,1,.2,140);let cam=camP;
/* trees between you and the clearing are cut away, so they never block the view */
const treeCut=new T.Plane(new T.Vector3(1,0,0),99);
scene.add(new T.HemisphereLight(0xb9b7ab,0x3c3329,.72));
const sun=new T.DirectionalLight(0xffe9c4,.85);sun.position.set(-9,17,10);sun.castShadow=true;sun.shadow.mapSize.set(2048,2048);
scene.add(sun.target);Object.assign(sun.shadow.camera,{left:-20,right:20,top:20,bottom:-20,near:1,far:70});sun.shadow.bias=-.0012;scene.add(sun);
const fire=new T.PointLight(0xff8a3c,1.5,9,1.6);fire.position.set(-9,1.2,3.5);scene.add(fire);
const mats={},mat=c=>mats[c]=mats[c]||new T.MeshPhongMaterial({shininess:0,specular:0,color:c,flatShading:true});
const mesh=(g,c,p,par=scene)=>{const m=new T.Mesh(g,typeof c=='number'?mat(c):c);if(p)m.position.set(...p);m.castShadow=m.receiveShadow=true;par.add(m);return m};
const box=(w,h,d)=>new T.BoxGeometry(w,h,d),cyl=(a,b,h,n=8)=>new T.CylinderGeometry(a,b,h,n),ball=(r,d=1)=>new T.IcosahedronGeometry(r,d);
/* bake: many small meshes become one per material, which is far cheaper to draw. toss: gives the memory back */
function bake(g){g.updateMatrixWorld(true);const inv=g.matrixWorld.clone().invert(),M=new Map();g.traverse(m=>{if(!m.isMesh)return;const k=m.material.uuid+m.castShadow;if(!M.has(k))M.set(k,{mat:m.material,sh:m.castShadow,p:[],n:[]});const e=M.get(k),q=m.geometry.index?m.geometry.toNonIndexed():m.geometry.clone();q.applyMatrix4(inv.clone().multiply(m.matrixWorld));e.p.push(q.attributes.position.array);e.n.push(q.attributes.normal.array);q.dispose();m.geometry.dispose()});
 const out=new T.Group(),join=A=>{const r=new Float32Array(A.reduce((s,a)=>s+a.length,0));let i=0;for(const a of A){r.set(a,i);i+=a.length}return r};for(const e of M.values()){const q=new T.BufferGeometry();q.setAttribute('position',new T.BufferAttribute(join(e.p),3));q.setAttribute('normal',new T.BufferAttribute(join(e.n),3));const m=new T.Mesh(q,e.mat);m.castShadow=e.sh;m.receiveShadow=true;out.add(m)}return out}
function toss(g){scene.remove(g);g.traverse(m=>{if(m.geometry&&m.geometry!==HELIX)m.geometry.dispose();if(m.material&&!Object.values(mats).includes(m.material)&&m.material.dispose)m.material.dispose()})}
const rnd=i=>{const s=Math.sin(i*127.1+3.7)*43758.5;return s-Math.floor(s)};
const PITU=Array.from({length:8},()=>new T.Vector4(9999,9999,9999,9999));const SCN=scene.children.length;
let dirt;{ // ground, path, forest
 dirt=new T.Mesh(new T.BoxGeometry(42,12,42),new T.MeshBasicMaterial({color:0x2a231c,side:T.BackSide}));dirt.position.y=-6.05;scene.add(dirt);
 const deco=new T.Group();scene.add(deco);
 for(let i=0;i<46;i++){const a=rnd(i*5)*6.28,r=8+rnd(i*9)*10,z=Math.sin(a)*r;if(Math.abs(z)<2.6)continue;const m=mesh(new T.DodecahedronGeometry(.18+rnd(i)*.55),0x6d6a62,[Math.cos(a)*r,.1,z],deco);m.rotation.set(i,i*2,0)}
 for(let i=0;i<150;i++){const a=rnd(i*2.3)*6.28,r=4+rnd(i*1.7)*13;mesh(new T.ConeGeometry(.07,.35+rnd(i)*.3,4),i%3?0x6f6c42:0x8a7d4e,[Math.cos(a)*r,.15,Math.sin(a)*r],deco).castShadow=false}
 scene.remove(deco);scene.add(bake(deco));
 // camp: stakes, a lean-to, a fire
 for(let i=0;i<13;i++){const a=2.1+i*.18,s=mesh(cyl(.02,.17,2.2,6),0x5a4836,[Math.cos(a)*12.5,.9,Math.sin(a)*12.5]);s.rotation.z=.25}
 const tent=mesh(new T.ConeGeometry(1.7,2.3,4),0x7d6a4e,[-10.6,1.1,-3.6]);tent.rotation.y=.8;
 for(let i=0;i<4;i++){const s=mesh(cyl(.09,.09,1.1,6),0x40312a,[-9,.13,3.5]);s.rotation.set(Math.PI/2,0,i*.8)}
 for(let i=0;i<3;i++){const f=mesh(new T.ConeGeometry(.26-i*.06,.8+i*.2,5),new T.MeshBasicMaterial({color:[0xd8502a,0xf08a35,0xffd27a][i]}),[-9,.45+i*.03,3.5]);f.castShadow=false}
}
/* ---------- troll. Physics body (h, m) and visible skin are separate, so skins can be swapped ---------- */
const SK=new T.MeshPhongMaterial({shininess:0,specular:0,color:0x7c8360,flatShading:true,transparent:true}),SK2=new T.MeshPhongMaterial({shininess:0,specular:0,color:0x5f6749,flatShading:true,transparent:true}),SK3=new T.MeshPhongMaterial({shininess:0,specular:0,color:0x969a75,flatShading:true,transparent:true}),CL=new T.MeshPhongMaterial({shininess:0,specular:0,color:0x4d3528,flatShading:true,transparent:true}),SKINS=[SK,SK2,SK3,CL];
let root=new T.Object3D(),J={},PARTS={},ALL;scene.add(root);const jnt=(n,p,x,y,z)=>{const o=J[n]=new T.Object3D();o.position.set(x,y,z);p.add(o);return o};
jnt('hips',root,0,1.45,0);jnt('spine',J.hips,0,.75,0);jnt('neck',J.spine,.38,.98,0);
for(const[s,k]of[['L',-1],['R',1]]){jnt('shoulder_'+s,J.spine,.08,.72,.82*k);jnt('elbow_'+s,J['shoulder_'+s],0,-.85,0);jnt('hip_'+s,J.hips,0,-.05,.34*k);jnt('knee_'+s,J['hip_'+s],0,-.68,0)}
const limbDef=(n,j,at,h,m,par)=>{const a=new T.Object3D();a.position.set(...at);J[j].add(a);const g=new T.Group();scene.add(g);PARTS[n]={n,j,a,h,m,par,g,bones:{},kids:[]};if(par)PARTS[par].kids.push(n);return g};
const inner=(P,n,geo,c,p,rot)=>{const m=mesh(geo,new T.MeshPhongMaterial({shininess:0,specular:0,color:c,flatShading:true}),p,PARTS[P].g);if(rot)m.rotation.set(...rot);m.castShadow=false;(PARTS[P].bones[n]=PARTS[P].bones[n]||[]).push(m);m.userData.c=c;return m};
const sc=(m,x,y,z)=>{m.scale.set(x,y,z);return m};
{let g=limbDef('belly','hips',[.05,.35,0],[.48,.45,.55],300);sc(mesh(ball(.62),SK,[0,0,0],g),1,.92,1.1);sc(mesh(ball(.5),SK3,[.2,-.02,0],g),.95,.85,.95);sc(mesh(cyl(.6,.72,.5,8),CL,[0,-.42,0],g),.85,1,1);
 inner('belly','Guts',new T.TorusGeometry(.2,.08,5,8),0xc98f78,[.1,-.02,0],[0,1.2,0]);inner('belly','Guts',new T.TorusGeometry(.13,.07,5,8),0xb87a68,[.16,.06,0],[1,.4,0]);inner('belly','Spine',box(.12,.85,.12),0xe9dfc6,[-.33,0,0]);
 g=limbDef('chest','spine',[.05,.42,0],[.48,.5,.7],330,'belly');sc(mesh(ball(.68),SK,[0,0,0],g),.95,.86,1.24);sc(mesh(ball(.5),SK2,[-.3,.2,0],g),.9,.9,1.4);sc(mesh(ball(.36),SK3,[.36,-.04,.27],g),.8,.8,1);sc(mesh(ball(.36),SK3,[.36,-.04,-.27],g),.8,.8,1);
 for(let i=0;i<4;i++)inner('chest','Ribs',new T.TorusGeometry(.42-i*.03,.035,4,10,Math.PI*1.5),0xe9dfc6,[0,.27-i*.17,0],[Math.PI/2,0,-Math.PI*.75]);for(const z of[-.21,.21])sc(inner('chest','Lung',ball(.2),0xd08a86,[.05,.03,z]),.8,1.4,.9);inner('chest','Heart',ball(.12),0x9c2a38,[.14,-.06,-.04]);inner('chest','Spine',box(.12,.9,.12),0xe9dfc6,[-.36,0,0]);
 g=limbDef('head','neck',[.16,.22,0],[.38,.36,.33],80,'chest');sc(mesh(ball(.38),SK,[0,0,0],g),1,.95,.92);sc(mesh(ball(.28),SK3,[.2,-.17,0],g),1,.7,1.05);sc(mesh(ball(.12),SK2,[.4,.0,0],g),1.6,.8,.9);mesh(box(.14,.08,.5),SK2,[.3,.14,0],g);
 for(const z of[-1,1]){const e=mesh(new T.ConeGeometry(.12,.45,4),SK2,[-.1,.08,z*.45],g);e.rotation.x=z*1.35;mesh(box(.05,.07,.09),0xffd873,[.365,.07,z*.15],g);mesh(new T.ConeGeometry(.045,.22,5),0xefe6cc,[.38,-.08,z*.17],g)}
 inner('head','Skull',ball(.3,0),0xe9dfc6,[-.03,.02,0]);inner('head','Brain',ball(.2),0xd98f93,[-.06,.1,0]);
 for(const s of['L','R']){g=limbDef('upperarm_'+s,'shoulder_'+s,[0,-.4,0],[.22,.45,.22],50,'chest');sc(mesh(ball(.3),SK2,[0,.25,0],g),1,1,1);mesh(cyl(.24,.19,.85,7),SK,[0,0,0],g);inner('upperarm_'+s,'Arm bone',cyl(.06,.06,.8,5),0xe9dfc6);
  g=limbDef('forearm_'+s,'elbow_'+s,[0,-.45,0],[.24,.55,.24],45,'upperarm_'+s);mesh(cyl(.2,.24,.8,7),SK,[0,.05,0],g);sc(mesh(ball(.27),SK3,[.03,-.46,0],g),1.1,.85,.9);inner('forearm_'+s,'Forearm bones',cyl(.05,.05,.8,5),0xe9dfc6);
  g=limbDef('thigh_'+s,'hip_'+s,[0,-.33,0],[.27,.38,.27],60,'belly');mesh(cyl(.33,.25,.78,7),SK2,[0,0,0],g);inner('thigh_'+s,'Thigh bone',cyl(.07,.07,.7,5),0xe9dfc6);
  g=limbDef('shin_'+s,'knee_'+s,[0,-.32,0],[.24,.38,.24],45,'thigh_'+s);mesh(cyl(.24,.2,.7,7),SK,[0,.04,0],g);mesh(box(.62,.2,.4),SK3,[.12,-.28,0],g);inner('shin_'+s,'Shin bone',cyl(.06,.06,.65,5),0xe9dfc6)}}
ALL=Object.values(PARTS);const PARENT_ANGLE={spine:.3,neck:.5,shoulder:1.2,elbow:.9,hip:.8,knee:.7};
/* ---------- you ---------- */
const you=new T.Group();scene.add(you);const yl=[],ya=[];{mesh(box(.3,.62,.44),0x6e2a2a,[0,1.08,0],you);mesh(box(.33,.1,.47),0x2c2420,[0,.82,0],you);mesh(ball(.19),0xd2a27c,[0,1.56,0],you);const h=mesh(new T.ConeGeometry(.27,.5,7),0x4c3f37,[-.05,1.68,0],you);h.rotation.z=.25;
 mesh(box(.08,.66,.5),0x4c3f37,[-.2,1.04,0],you);for(const z of[-.12,.12]){const g=new T.Group();g.position.set(0,.78,z);you.add(g);mesh(box(.18,.78,.18),0x3a322c,[0,-.39,0],g);yl.push(g)}for(const z of[-.29,.29]){const g=new T.Group();g.position.set(0,1.35,z);you.add(g);mesh(box(.13,.6,.13),0x86604a,[0,-.28,0],g);ya.push(g)}}
/* ---------- pixel filter ---------- */
let rt,PW,PHh;const post=new T.Scene(),pc=new T.OrthographicCamera(-1,1,1,-1,0,1),pm=new T.ShaderMaterial({uniforms:{a:{value:null},d:{value:null},r:{value:new T.Vector2()},f:{value:140},n:{value:0},on:{value:1}},depthTest:false,
 vertexShader:'varying vec2 u;void main(){u=uv;gl_Position=vec4(position.xy,0.,1.);}',
 fragmentShader:`varying vec2 u;uniform sampler2D a,d;uniform vec2 r;uniform float f,on,n;
 float z(vec2 o){float q=texture2D(d,u+o/r).x;return n>0.?n*f/(f-q*(f-n)):q*f;}
 float b2(vec2 p){p=mod(floor(p),2.);return mod(2.*p.x+3.*p.y-4.*p.x*p.y,4.);}
 void main(){vec3 c=texture2D(a,u).rgb;float m=z(vec2(0));float e=max(z(vec2(1,0))+z(vec2(-1,0)),z(vec2(0,1))+z(vec2(0,-1)))-2.*m;if(n>0.)e*=min(1.,14./m);
 c*=1.-.5*on*smoothstep(.45,.9,e);vec2 q=u-.5;c*=1.-dot(q,q)*.55;
 if(n>0.){float q2=smoothstep(34.,86.,m);c=mix(c,vec3(.345,.335,.305),q2*q2*.25+q2*.75);}if(on>.5){float g=(b2(gl_FragCoord.xy)*4.+b2(gl_FragCoord.xy*.5))/16.;c=floor(c*14.+g*.8+.1)/14.;}
 gl_FragColor=vec4(c,1.);}`});
post.add(new T.Mesh(new T.PlaneGeometry(2,2),pm));

function resize(k){const w=innerWidth,h=innerHeight;PW=Math.max(2,Math.ceil(w/k));PHh=Math.max(2,Math.ceil(h/k));ren.setPixelRatio(1);ren.setSize(PW,PHh,false);if(rt){rt.depthTexture.dispose();rt.dispose()}rt=new T.WebGLRenderTarget(PW,PHh,{minFilter:T.NearestFilter,magFilter:T.NearestFilter});rt.depthTexture=new T.DepthTexture(PW,PHh);rt.depthTexture.type=T.UnsignedIntType;pm.uniforms.a.value=rt.texture;pm.uniforms.d.value=rt.depthTexture;pm.uniforms.r.value.set(PW,PHh);pm.uniforms.on.value=k>1?1:0}
function render(){ren.setRenderTarget(rt);ren.render(scene,cam);ren.setRenderTarget(null);ren.render(post,pc)}
/* ---------- machine part models, all built along local X (gears face local Z) ---------- */
const MODEL={
 beam(p,len){const g=new T.Group(),t=p.t/100,w=(p.t2||p.t)/100;mesh(box(len,t,w),MATS[p.mat].c,null,g);for(const s of[-1,1])mesh(box(.03,t*.8,w*.8),p.mat=='Iron'?0x777a7e:0xc7a678,[s*len/2,0,0],g);return g},
 log(p,len){const g=new T.Group(),R=p.t/200,s=p.sharp/100,n=Math.min(len*.5,.08+s*.85),r0=R*(1-s)+.012,c=MATS[p.mat].c,z=-Math.PI/2;mesh(cyl(R,R,len-n,10),c,[-n/2,0,0],g).rotation.z=z;mesh(cyl(r0,R,n,10),p.mat=='Iron'?0x8b8f94:0xd9bd86,[len/2-n/2,0,0],g).rotation.z=z;mesh(cyl(R*.92,R*.92,.03,10),p.mat=='Iron'?0x8b8f94:0xd9bd86,[-len/2,0,0],g).rotation.z=z;return g},
 // thrown weapons are drawn a little thicker than they are, so you can see them
 spear(p,len){const g=new T.Group(),z=-Math.PI/2;mesh(cyl(.024,.027,len-.26,6),0xa07a4a,[-.13,0,0],g).rotation.z=z;mesh(cyl(.034,.034,.14,6),0x4a3524,[len/2-.33,0,0],g).rotation.z=z;const h=mesh(new T.ConeGeometry(.062,.3,4),0xb4babf,[len/2-.13,0,0],g);h.rotation.z=z;h.scale.set(1,1,.45);return g},
 sword(p,len){const g=new T.Group(),S=0xb9c0c6;mesh(box(.72,.065,.022),S,[.08,0,0],g);const t=mesh(new T.ConeGeometry(.046,.12,4),S,[.49,0,0],g);t.rotation.z=-Math.PI/2;t.scale.set(1,1,.35);mesh(box(.035,.24,.05),0x6d5a2e,[-.29,0,0],g);mesh(box(.15,.04,.04),0x3a2a1e,[-.38,0,0],g);mesh(ball(.035),0x6d5a2e,[-.47,0,0],g);return g},
 knife(p,len){const g=new T.Group();mesh(box(.19,.05,.018),0xb9c0c6,[.05,0,0],g);const t=mesh(new T.ConeGeometry(.035,.06,4),0xb9c0c6,[.17,0,0],g);t.rotation.z=-Math.PI/2;t.scale.set(1,1,.35);mesh(box(.12,.045,.04),0x4a3222,[-.1,0,0],g);return g},
 mace(p,len){const g=new T.Group();mesh(cyl(.022,.026,.6,6),0x5a4030,[-.04,0,0],g).rotation.z=-Math.PI/2;mesh(ball(.075),0x6b7076,[.28,0,0],g);for(let i=0;i<6;i++){const f=mesh(box(.12,.06,.02),0x8b9197,[.28,Math.cos(i*1.047)*.085,Math.sin(i*1.047)*.085],g);f.rotation.x=i*1.047}return g},
 axe(p,len){const g=new T.Group(),z=-Math.PI/2;mesh(cyl(.022,.028,len,6),0x9a6f40,null,g).rotation.z=z;mesh(box(.1,.1,.06),0x767c82,[len/2-.07,0,0],g);const s=new T.Shape();s.moveTo(-.045,.03);s.lineTo(.045,.03);s.lineTo(.1,.17);s.quadraticCurveTo(0,.215,-.13,.17);const e=mesh(new T.ExtrudeGeometry(s,{depth:.03,bevelEnabled:false}),0xb9bfc4,[len/2-.07,0,-.015],g);return g},
 stone(p){const g=new T.Group(),r=p.size/200,m=mesh(new T.DodecahedronGeometry(r*1.04,1),MATS.Stone.c,null,g);m.scale.set(1,.95,1.03);m.rotation.set(.4,.9,0);return g},
 gear(p){const g=new T.Group(),r=gearR(p),c=MATS[p.mat].c;mesh(cyl(r-.01,r-.01,.1,Math.max(12,p.teeth)),c,null,g).rotation.x=Math.PI/2;
  if(!p.smooth)for(let i=0;i<p.teeth;i++){const a=(i+(p.odd?.5:0))/p.teeth*6.2832,t=mesh(box(.07,3.1*r/p.teeth,.1),c,[Math.cos(a)*(r+.005),Math.sin(a)*(r+.005),0],g);t.rotation.z=a}
  mesh(box(r*1.6,.07,.13),0x3a322b,null,g);mesh(cyl(.05,.05,.3,8),0x2f2a27,null,g).rotation.x=Math.PI/2;if(typeof bp!='undefined'&&bp.links.some(l=>l.nodes&&l.nodes.some(n=>n.p==p.id)))mesh(cyl(DRUM,DRUM,.2,10),0x7d6344,[0,0,.1],g).rotation.x=Math.PI/2;
  if(p.crank){mesh(box(HANDLE,.06,.05),0xa58a5c,[HANDLE/2,0,.24],g);mesh(cyl(.035,.035,.3,6),0xc8202c,[HANDLE,0,.36],g).rotation.x=Math.PI/2}return g},
 lever(p){const g=new T.Group(),c=COL[p.col];mesh(box(.5,.25,.35),0x3a322b,[0,.12,0],g);const a=new T.Group();a.name='arm';a.rotation.z=.45;g.add(a);mesh(cyl(.045,.055,1.25,6),0xa58a5c,[0,.7,0],a);mesh(ball(.12),c,[0,1.33,0],a);return g},
 plate(p){const g=new T.Group();mesh(box(1.5,.08,1.5),0x5b5348,[0,.04,0],g);const m=mesh(box(1.2,.1,1.2),COL[p.col],[0,.08,0],g);m.name='pad';return g}};
const gearR=p=>p.k=='winch'?.34:p.teeth*.014;
Object.assign(MODEL,{
 box(p){const g=new T.Group(),c=p.mat=='Stone'?0x7d786d:MATS[p.mat].c,B=boxesOf(p),S=B.boxes;
  if(p.k=='platform'){const h=S[0].h,n=Math.max(2,Math.round(h[2]*2/.32));for(let i=0;i<n;i++)mesh(box(h[0]*2,h[1]*2,h[2]*2/n-.03),i%2?c:new T.Color(c).multiplyScalar(.9).getHex(),[0,0,-h[2]+(i+.5)*h[2]*2/n],g);mesh(box(h[0]*2-.1,h[1]*1.2,h[2]*2-.1),0x33271d,[0,-h[1]*.3,0],g)}
  else if(p.k=='wall'){const h=S[0].h,st=p.mat=='Stone',u=st?.62:.3,v=st?.36:h[1]*2,ny=Math.max(1,Math.round(h[1]*2/v));for(let j=0;j<ny;j++){const nx=Math.max(1,Math.round(h[0]*2/u));for(let i=0;i<nx;i++){const w=h[0]*2/nx,o=st&&j%2?.5:0;if(o&&i==nx-1){mesh(box(w/2-.02,h[1]*2/ny-.02,h[2]*2),c,[-h[0]+w/4,-h[1]+(j+.5)*h[1]*2/ny,0],g);mesh(box(w/2-.02,h[1]*2/ny-.02,h[2]*2),c,[h[0]-w/4,-h[1]+(j+.5)*h[1]*2/ny,0],g);continue}mesh(box(w-.02,h[1]*2/ny-.02,h[2]*2*(.92+rnd(i+j*7)*.08)),new T.Color(c).multiplyScalar(.85+rnd(i*3+j*5)*.2).getHex()&0xf8f8f8,[-h[0]+(i+.5+o)*w,-h[1]+(j+.5)*h[1]*2/ny,0],g)}}mesh(box(h[0]*2-.04,h[1]*2-.04,h[2]*1.7),0x33271d,null,g);if(!st)for(const y of[-.55,.55])mesh(box(h[0]*2,.16,h[2]*2+.08),MATS[p.mat].c,[0,y*h[1],0],g)}
  else for(const k of S)mesh(box(k.h[0]*2-.01,k.h[1]*2,k.h[2]*2),c,k.o,g);return g},
 winch(p){const g=new T.Group(),r=.3;for(const z of[-.3,.3]){const w=mesh(cyl(r,r,.06,14),0x6d4a2c,[0,0,z],g);w.rotation.x=Math.PI/2}mesh(cyl(DRUM,DRUM,.56,10),0xc9b68c,null,g).rotation.x=Math.PI/2;for(let i=0;i<4;i++)mesh(box(.56,.05,.05),0x3a322b,[0,0,.35],g).rotation.z=i*Math.PI/4;mesh(box(HANDLE,.06,.05),0xa58a5c,[HANDLE/2,0,.56],g);mesh(cyl(.035,.035,.28,6),0xc8202c,[HANDLE,0,.68],g).rotation.x=Math.PI/2;return g},
 winchFrame(){const g=new T.Group();for(const z of[-.46,.46]){const a=mesh(box(.13,1.1,.1),0x54412f,[-.22,.48,z],g);a.rotation.z=-.4;const b=mesh(box(.13,1.1,.1),0x54412f,[.22,.48,z],g);b.rotation.z=.4}mesh(box(1.1,.12,1.1),0x463627,[0,.06,0],g);return g},
 pulley(){const g=new T.Group();mesh(cyl(.15,.15,.09,12),0xa58a5c,null,g).rotation.x=Math.PI/2;mesh(cyl(.05,.05,.2,8),0x2f2a27,null,g).rotation.x=Math.PI/2;for(const z of[-.08,.08])mesh(box(.07,.34,.03),0x2f2a27,[0,.1,z],g);return g}});
for(const k of['platform','wall','stairs'])MODEL[k]=MODEL.box;
const UPY=V(0,1,0),UPX=V(1,0,0),UPZ=V(0,0,1);
function stretch(m,a,b){const d=b.clone().sub(a),L=d.length()||1e-4;m.position.copy(a).add(b).multiplyScalar(.5);m.scale.y=L;m.quaternion.setFromUnitVectors(UPY,d.multiplyScalar(1/L))}
class Helix extends T.Curve{getPoint(t){const a=t*8*6.2832,k=t<.04||t>.96?.2:1;return V(Math.cos(a)*.1*k,t-.5,Math.sin(a)*.1*k)}}
const HELIX=new T.TubeGeometry(new Helix(),110,.022,5);

MODEL.pit=p=>{const g=new T.Group(),w=Math.abs(p.b[0]-p.a[0]),l=Math.abs(p.b[2]-p.a[2]),m=(c,s=T.BackSide)=>new T.MeshPhongMaterial({color:c,shininess:0,specular:0,flatShading:true,side:s});const e=mesh(box(w,p.depth,l),m(0x5b4632),[0,-p.depth/2,0],g);e.castShadow=false;const n=Math.max(1,Math.round(p.depth/.5));for(let i=1;i<n;i++)for(const[x,z,a,b]of[[-w/2,0,.03,l],[w/2,0,.03,l],[0,-l/2,w,.03],[0,l/2,w,.03]])mesh(box(a,.05,b),0x43331f,[x,-i*p.depth/n,z],g).castShadow=false;for(const[x,z,a,b]of[[-w/2,0,.14,l+.28],[w/2,0,.14,l+.28],[0,-l/2,w+.28,.14],[0,l/2,w+.28,.14]])mesh(box(a,.08,b),0x4c3a28,[x+Math.sign(x)*.07,.02,z+Math.sign(z)*.07],g).castShadow=false;return g};
/* a broken part: solid wood up to the break, then splinters. Both halves use the same random seed, so their teeth fit each other */
MODEL.piece=(p,len)=>{const g=new T.Group(),{ax,lo,hi,sl,sh}=p.brk,c=p.bark||MATS[p.mat].c,raw=p.mat=='Iron'?0x9a9da2:p.mat=='Stone'?0x9a958a:0xdcc08a,log=p.k=='log',pl=p.k=='platform',iron=p.mat=='Iron',H=pl?p.size[1]*2:p.t/100,W=pl?p.size[ax?0:2]*2:(p.t2||p.t)/100;
 const J=(iron?.25:1)*Math.min(len*.35,pl?.55:Math.min(1,Math.max(.22,Math.max(H,W)*1.5))),in0=lo!=null?J*1.05:0,in1=hi!=null?J*1.05:0,G=new T.Group();if(ax==2)G.rotation.y=-Math.PI/2;g.add(G);const x0=-len/2+in0,x1=len/2-in1,L=Math.max(.05,x1-x0),mx=(x0+x1)/2;
 const nz=pl?Math.max(3,Math.round(W/.3)):log?0:Math.max(3,Math.min(5,Math.round(W/.07))),ny=pl?1:log?0:Math.max(3,Math.min(5,Math.round(H/.07)));
 if(log){mesh(cyl(H/2,H/2,L,10),c,[mx,0,0],G).rotation.z=-Math.PI/2;if(hi==null&&p.sharp>20)mesh(cyl(.02,H/2,Math.min(.8,p.sharp/130),10),raw,[len/2,0,0],G).rotation.z=-Math.PI/2}
 else if(pl)for(let i=0;i<nz;i++)mesh(box(L,H,W/nz-.03),i%2?c:new T.Color(c).multiplyScalar(.9).getHex(),[mx,0,-W/2+(i+.5)*W/nz],G);else mesh(box(L,H,W),c,[mx,0,0],G);
 const tooth=(x,y,z,l,h,w,dir,k)=>{const bl=l*.45;if(bl>.01)mesh(box(bl,h,w),c,[x+dir*bl/2,y,z],G);const m=mesh(new T.CylinderGeometry(0,.7071,1,4),k?raw:c,null,G);m.geometry.rotateY(Math.PI/4);m.geometry.translate((k%3-1)*.3,0,((k>>2)%3-1)*.3);m.rotation.z=-dir*Math.PI/2;m.scale.set(h,l-bl+J*.35,w);m.position.set(x+dir*(bl+(l-bl+J*.35)/2),y,z)};
 for(const[seed,X,dir,flip]of[[lo,x0,-1,sl],[hi,x1,1,sh]]){if(seed==null)continue;if(log){for(let i=0;i<11;i++){const a=i*2.4,r=i?H*.34*Math.sqrt(i/10):0,q=rnd(seed+i*3.3),l=J*(.15+.95*(flip?1-q:q)),w=H*(.24+.12*rnd(seed+i));tooth(X,Math.sin(a)*r,Math.cos(a)*r,l,w,w,dir,i%4+(i%3?1:0))}mesh(cyl(H*.46,H*.5,J*.12,10),raw,[X+dir*J*.05,0,0],G).rotation.z=-Math.PI/2}
  else{const sub=pl?3:1;for(let i=0;i<nz;i++){const base=pl?rnd(seed+i*7.7):0;for(let k=0;k<sub;k++)for(let j=0;j<ny;j++){let q=pl?base*.65+rnd(seed+i*5+k*2.1)*.35:rnd(seed+i*4.1+j*9.7);if(flip)q=1-q;const w=(pl?W/nz-.03:W/nz)/sub,z=-W/2+(i+.5)*W/nz+(k-(sub-1)/2)*w,h=H/ny,y=-H/2+(j+.5)*h;tooth(X,y,z,J*(.1+.9*q),h,w,dir,1+((i*3+j+k)%6))}}}}
 return g};
for(const k of Object.keys(MODEL))if(!/lever|plate|pit/.test(k)){const f=MODEL[k];MODEL[k]=(...a)=>bake(f(...a))}
