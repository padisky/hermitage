/* physics.js: a small rigid body solver (extended position based dynamics).
   Bodies are made of capsules. Joints, ropes, springs, gears and contacts all report the force they carry. */
const PH={hits:[],seen:new Set(),bodies:[],joints:[],ropes:[],mesh:[],ignore:new Set(),soft:new Set(),pairs:[],onHit:null,onBreak:null,time:0};
let bid=0;
const Q=(q,x,y,z)=>{const tx=2*(q.y*z-q.z*y),ty=2*(q.z*x-q.x*z),tz=2*(q.x*y-q.y*x);return[x+q.w*tx+q.y*tz-q.z*ty,y+q.w*ty+q.z*tx-q.x*tz,z+q.w*tz+q.x*ty-q.y*tx]};
const Qi=(q,x,y,z)=>Q({x:-q.x,y:-q.y,z:-q.z,w:q.w},x,y,z);
const qm=(a,b)=>({x:a.w*b.x+a.x*b.w+a.y*b.z-a.z*b.y,y:a.w*b.y-a.x*b.z+a.y*b.w+a.z*b.x,z:a.w*b.z+a.x*b.y-a.y*b.x+a.z*b.w,w:a.w*b.w-a.x*b.x-a.y*b.y-a.z*b.z}),qc=q=>({x:-q.x,y:-q.y,z:-q.z,w:q.w});
function mkBody(o){const b={id:++bid,x:0,y:0,z:0,q:{x:0,y:0,z:0,w:1},vx:0,vy:0,vz:0,wx:0,wy:0,wz:0,im:0,ii:[0,0,0],caps:[],root:null,...o};b.pq={...b.q};b.px=b.x;b.py=b.y;b.pz=b.z;b.br=0;for(const c of b.caps)b.br=Math.max(b.br,Math.hypot(...c.a)+c.r,Math.hypot(...c.b)+c.r);b.pts=[];for(const k of b.boxes||[])for(const i of[-1,1])for(const j of[-1,1])for(const l of[-1,1]){const p=[k.o[0]+i*k.h[0],k.o[1]+j*k.h[1],k.o[2]+l*k.h[2]];b.pts.push(p);b.br=Math.max(b.br,Math.hypot(...p))}PH.bodies.push(b);return b}
const setMass=(b,m,I)=>{const M=Math.max(...I);b.m=m;b.im=1/m;b.ii=I.map(i=>1/Math.max(i,M*.06))};
const toW=(b,p)=>{const r=Q(b.q,p[0],p[1],p[2]);return[r[0]+b.x,r[1]+b.y,r[2]+b.z]},toL=(b,p)=>Qi(b.q,p[0]-b.x,p[1]-b.y,p[2]-b.z);
const key=(a,b)=>a.id<b.id?a.id*65536+b.id:b.id*65536+a.id;
function angW(b,x,y,z){if(!b.im||b.root)return 0;const n=Qi(b.q,x,y,z);return n[0]*n[0]*b.ii[0]+n[1]*n[1]*b.ii[1]+n[2]*n[2]*b.ii[2]}
const wAt=(b,r,x,y,z)=>b.root?b.root.im*(x*x+z*z)+b.root.im*.4*y*y:b.im?b.im*(x*x+y*y+z*z)+angW(b,r[1]*z-r[2]*y,r[2]*x-r[0]*z,r[0]*y-r[1]*x):0;
function iMul(b,x,y,z){const t=Qi(b.q,x,y,z);return Q(b.q,t[0]*b.ii[0],t[1]*b.ii[1],t[2]*b.ii[2])}
function turn(b,x,y,z){if(!b.im||b.root)return;const w=iMul(b,x,y,z),q=b.q,a=w[0]*.5,c=w[1]*.5,d=w[2]*.5,X=q.x+a*q.w+c*q.z-d*q.y,Y=q.y+c*q.w+d*q.x-a*q.z,Z=q.z+d*q.w+a*q.y-c*q.x,W=q.w-a*q.x-c*q.y-d*q.z,n=1/Math.hypot(X,Y,Z,W);q.x=X*n;q.y=Y*n;q.z=Z*n;q.w=W*n}
/* bending: long parts remember which forces acted where along their length, so we can find the spot that bends most */
function track(b,ax,L,caps,sig,fix=0){const n=14;b.bn={ax,L,n,caps,sig,fix,F:new Float64Array(n*3),C:new Float64Array(n*3),u:[1,0,0],load:0,at:0,peak:0};return b}
const binOf=(e,s)=>Math.max(0,Math.min(e.n-1,Math.floor((s/e.L+.5)*e.n)));
function rec(b,r,x,y,z){const e=b.bn,i=3*binOf(e,r[0]*e.u[0]+r[1]*e.u[1]+r[2]*e.u[2]);e.F[i]+=x;e.F[i+1]+=y;e.F[i+2]+=z}
const recC=(b,s,x,y,z)=>{const e=b.bn,i=3*binOf(e,s);e.C[i]+=x;e.C[i+1]+=y;e.C[i+2]+=z};
function bendStart(){for(const b of PH.bodies){const e=b.bn;if(!e)continue;e.F.fill(0);e.C.fill(0);e.u=Q(b.q,+(e.ax==0),0,+(e.ax==2));e.v=[b.vx,b.vy,b.vz,b.wx,b.wy,b.wz]}}
function bendEnd(dt,h){const out=[];for(const b of PH.bodies){const e=b.bn;if(!e)continue;const{n,L,F,C,u}=e,K=1/(h*dt),mj=b.m/n,a=b.im?[(b.vx-e.v[0])/dt,(b.vy-e.v[1])/dt,(b.vz-e.v[2])/dt]:[0,0,0],w=b.im?[(b.wx-e.v[3])/dt,(b.wy-e.v[4])/dt,(b.wz-e.v[5])/dt]:[0,0,0],f=[];
  for(let i=0;i<n;i++){const s=(i+.5)/n*L-L/2,r=[u[0]*s,u[1]*s,u[2]*s];f.push([s,F[3*i]*K-mj*(a[0]+w[1]*r[2]-w[2]*r[1]),F[3*i+1]*K-mj*(GRAV+a[1]+w[2]*r[0]-w[0]*r[2]),F[3*i+2]*K-mj*(a[2]+w[0]*r[1]-w[1]*r[0]),C[3*i]*K,C[3*i+1]*K,C[3*i+2]*K])}
  let best=0,at=0;const X=e.caps.map(c=>Q(b.q,+(c.i==0),+(c.i==1),+(c.i==2)));for(let k=1;k<n;k++){const s=k/n*L-L/2;let x=0,y=0,z=0;const right=e.fix>=0?false:true;for(const q of f){const d=q[0]-s;if(right?d<0:d>0)continue;const g=d;x+=g*(u[1]*q[3]-u[2]*q[2])+q[4];y+=g*(u[2]*q[1]-u[0]*q[3])+q[5];z+=g*(u[0]*q[2]-u[1]*q[1])+q[6]}
   let st=0;for(let c=0;c<X.length;c++)st+=Math.abs(x*X[c][0]+y*X[c][1]+z*X[c][2])/e.caps[c].S;if(st>best){best=st;at=s}}
  const load=best/e.sig/(b.door?4:1);e.load+=(load-e.load)*Math.min(1,dt/.025);if(load>e.load*.7)e.at=at;if(PH.time>.2)e.peak=Math.max(e.peak,e.load);if(e.load>1&&PH.time>.25)out.push(b)}
 if(!PH.noSnap&&PH.onSnap)for(const b of out)PH.onSnap(b,b.bn.at)}
let NOREC=false;function push(b,r,x,y,z){if(b.bn&&!NOREC)rec(b,r,x,y,z);if(b.root){const R=b.root,dx=x*R.im,dz=z*R.im;R.x+=dx;R.z+=dz;for(const p of R.parts)if(p.root){p.x+=dx;p.z+=dz}return}
 if(!b.im)return;b.x+=x*b.im;b.y+=y*b.im;b.z+=z*b.im;turn(b,r[1]*z-r[2]*y,r[2]*x-r[0]*z,r[0]*y-r[1]*x)}
function vpush(b,r,x,y,z){if(b.root){b.root.vx+=x*b.root.im;b.root.vz+=z*b.root.im;return}if(!b.im)return;b.vx+=x*b.im;b.vy+=y*b.im;b.vz+=z*b.im;const w=iMul(b,r[1]*z-r[2]*y,r[2]*x-r[0]*z,r[0]*y-r[1]*x);b.wx+=w[0];b.wy+=w[1];b.wz+=w[2]}
const velAt=(b,r)=>b.root?[b.root.vx,0,b.root.vz]:[b.vx+b.wy*r[2]-b.wz*r[1],b.vy+b.wz*r[0]-b.wx*r[2],b.vz+b.wx*r[1]-b.wy*r[0]];
// pull two world points together; returns the force
function pin(A,ra,B,rb,h,comp=0){const x=B.x+rb[0]-A.x-ra[0],y=B.y+rb[1]-A.y-ra[1],z=B.z+rb[2]-A.z-ra[2],d=Math.hypot(x,y,z);if(d<1e-9)return 0;const nx=x/d,ny=y/d,nz=z/d,w=wAt(A,ra,nx,ny,nz)+wAt(B,rb,nx,ny,nz)+comp/h/h;if(!w)return 0;const k=d/w;push(A,ra,nx*k,ny*k,nz*k);push(B,rb,-nx*k,-ny*k,-nz*k);return k/h/h}
function align(A,B,x,y,z,h,comp=0,j){const a=Math.hypot(x,y,z);if(a<1e-9)return 0;x/=a;y/=a;z/=a;const w=angW(A,x,y,z)+angW(B,x,y,z)+comp/h/h;if(!w)return 0;const k=a/w;if(j){if(A.bn)recC(A,j.la[A.bn.ax],x*k,y*k,z*k);if(B.bn)recC(B,j.lb[B.bn.ax],-x*k,-y*k,-z*k)}turn(A,x*k,y*k,z*k);turn(B,-x*k,-y*k,-z*k);return k/h/h}
/* joints: kind nail (rigid), hinge (turns round ax), ball (limit), stab (impaled, slides in) */
function mkJoint(kind,A,B,at,o={}){const j={kind,A,B,la:toL(A,at),lb:toL(B,at),rel:qm(qc(A.q),B.q),F:0,M:0,load:0,peak:0,age:0,...o};if(o.ax){j.aa=Qi(A.q,...o.ax);j.ab=Qi(B.q,...o.ax)}PH.joints.push(j);PH.ignore.add(key(A,B));return j}
/* lodged: a weapon in flesh. It is held straight, but slides along its own axis when pushed or pulled harder than the flesh can resist */
function solveLodge(j,h){const{A,B}=j,u=Q(A.q,...j.dir),ra=Q(A.q,j.la[0]-j.dir[0]*j.s,j.la[1]-j.dir[1]*j.s,j.la[2]-j.dir[2]*j.s),rb=Q(B.q,...j.lb),d=[B.x+rb[0]-A.x-ra[0],B.y+rb[1]-A.y-ra[1],B.z+rb[2]-A.z-ra[2]],a=d[0]*u[0]+d[1]*u[1]+d[2]*u[2],w=wAt(A,ra,...u)+wAt(B,rb,...u);
 if(w){let k=a/w;const lim=j.res(j.s,a<0)*h*h;if(Math.abs(k)>lim){const k0=Math.sign(k)*lim;j.s=Math.max(0,Math.min(j.max,j.s-(k-k0)*w));k=k0}push(A,ra,u[0]*k,u[1]*k,u[2]*k);push(B,rb,-u[0]*k,-u[1]*k,-u[2]*k)}
 const x=d[0]-a*u[0],y=d[1]-a*u[1],z=d[2]-a*u[2],L=Math.hypot(x,y,z);if(L>1e-9){const n=[x/L,y/L,z/L],q=wAt(A,ra,...n)+wAt(B,rb,...n);if(q){const k=L/q;push(A,ra,n[0]*k,n[1]*k,n[2]*k);push(B,rb,-n[0]*k,-n[1]*k,-n[2]*k)}}
 const t=qm(A.q,j.rel),e=qm(B.q,qc(t)),s=e.w<0?-2:2;align(A,B,e.x*s,e.y*s,e.z*s,h,1e-5)}
// a limp limb follows the body it hangs from, it does not drag that body around
function solveJoint(j,h){if(j.kind=='lodge')return solveLodge(j,h);const R=j.kind=='ball'&&j.B.troll&&!j.B.root&&j.A.root;if(R){j.A.root=null;solveJoint2(j,h);j.A.root=R}else solveJoint2(j,h)}
function solveJoint2(j,h){const{A,B}=j;let f,m=0;
 if(j.kind=='stab'){j.s=Math.min(j.depth,j.s+j.rate*h);const la=[j.la[0]-j.s*(j.sg||1),j.la[1],j.la[2]];pin(A,Q(A.q,...la),B,Q(B.q,...j.lb),h);return}
 f=pin(A,Q(A.q,...j.la),B,Q(B.q,...j.lb),h,j.give||0);
 if(j.kind=='nail'||j.kind=='ball'){const t=qm(A.q,j.rel),d=qm(B.q,qc(t)),s=d.w<0?-2:2;
  if(j.kind=='nail')m=align(A,B,d.x*s,d.y*s,d.z*s,h,j.bend||0,j);else{const a=Math.hypot(d.x,d.y,d.z)*2;if(a>j.lim){const k=s*(a-j.lim)/a;align(A,B,d.x*k,d.y*k,d.z*k,h)}}}
 else{const a=Q(A.q,...j.aa),b=Q(B.q,...j.ab);m=align(A,B,a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0],h,0,j)}
 if(j.Fmax){const k=Math.min(1,h*40);j.F+=(f-j.F)*k;j.M+=(m-j.M)*k;j.load=Math.max(j.F/j.Fmax,j.M/j.Mmax);j.age+=h;if(j.age>.12){j.peak=Math.max(j.peak,j.load);if(j.load>1){j.dead=1;PH.onBreak&&PH.onBreak(j)}}}}
/* gears: angle about their own axle, relative to what they are mounted on */
function theta(g){if(!g.par||!g.rel0i)return 0;const d=qm(g.rel0i,qm(qc(g.par.q),g.q));let a=2*Math.atan2(d.z,d.w);a+=Math.round((g.th-a)/6.283185)*6.283185;return g.th=a}
const spinBy=(g,k)=>{const a=Q(g.q,0,0,1);turn(g,a[0]*k,a[1]*k,a[2]*k)};
function solveMesh(m,h){const c=m.ra*theta(m.a)+m.s*m.rb*theta(m.b),wa=m.a.ii[2]*m.ra*m.ra,wb=m.b.ii[2]*m.rb*m.rb,k=-c/(wa+wb);spinBy(m.a,k*m.ra);spinBy(m.b,k*m.rb*m.s)}
function solveRatchet(g){if(!g.crank)return;const t=theta(g);if(t>g.top){if(g.drive)g.top=t}else if(t<g.top)spinBy(g,(g.top-t)/g.ii[2])}
/* ropes and springs run through any number of points; middle points are pulleys, a gear at the end winds the rope */
function solveRope(r,h){if(r.open||r.dead)return;const n=r.nodes.length,P=r.nodes.map(o=>{const a=o.drum?[0,0,0]:Q(o.b.q,...o.l);return{b:o.b,r:a,x:a[0]+o.b.x,y:a[1]+o.b.y,z:a[2]+o.b.z,gx:0,gy:0,gz:0,drum:o.drum}});let len=0;
 for(let i=0;i<n-1;i++){const a=P[i],b=P[i+1],x=b.x-a.x,y=b.y-a.y,z=b.z-a.z,d=Math.hypot(x,y,z)||1e-6;len+=d;a.gx-=x/d;a.gy-=y/d;a.gz-=z/d;b.gx+=x/d;b.gy+=y/d;b.gz+=z/d}
 r.len=len;let c=len-r.L,w=(r.k?1/r.k:r.soft>0?2.5e-4:r.give||0)/h/h;for(const p of P)if(p.drum){c+=p.drum*DRUM*theta(p.b);w+=DRUM*DRUM*p.b.ii[2]}
 if(r.soft>0){r.soft-=h;if(r.soft<=0&&c>0){r.L+=c;c=0}}let f=0;if(r.k||c>0){for(const p of P)w+=wAt(p.b,p.r,p.gx,p.gy,p.gz);if(w){const k=c/w;f=k/h/h;for(const p of P){push(p.b,p.r,-p.gx*k,-p.gy*k,-p.gz*k);if(p.drum)spinBy(p.b,-p.drum*DRUM*k)}}}
 r.F+=(Math.abs(f)-r.F)*Math.min(1,h*40);r.age+=h;if(r.age>.12){r.load=r.F/r.max;r.peak=Math.max(r.peak,r.load);if(r.load>1&&!(r.soft>0)){r.dead=1;PH.onBreak&&PH.onBreak(r)}}}
function segseg(p,q,a,b){const ux=q[0]-p[0],uy=q[1]-p[1],uz=q[2]-p[2],vx=b[0]-a[0],vy=b[1]-a[1],vz=b[2]-a[2],wx=p[0]-a[0],wy=p[1]-a[1],wz=p[2]-a[2],A=ux*ux+uy*uy+uz*uz,E=vx*vx+vy*vy+vz*vz,F=vx*wx+vy*wy+vz*wz,C=ux*wx+uy*wy+uz*wz;let s=0,t=0;const cl=x=>x<0?0:x>1?1:x;
 if(A<1e-9&&E<1e-9){}else if(A<1e-9)t=cl(F/E);else if(E<1e-9)s=cl(-C/A);else{const B=ux*vx+uy*vy+uz*vz,D=A*E-B*B;s=D>1e-9?cl((B*F-C*E)/D):.5;t=(B*s+F)/E;if(t<0){t=0;s=cl(-C/A)}else if(t>1){t=1;s=cl((B-C)/A)}}
 return{s,t,p:[p[0]+ux*s,p[1]+uy*s,p[2]+uz*s],q:[a[0]+vx*t,a[1]+vy*t,a[2]+vz*t]}}
/* flat things: signed distance from a point to a box, both in the box body's own space */
function sdBox(k,x,y,z){const p=[x-k.o[0],y-k.o[1],z-k.o[2]],q=p.map((v,i)=>Math.abs(v)-k.h[i]),o=q.map(v=>Math.max(v,0)),d=Math.hypot(...o);if(d>1e-7)return{d,n:o.map((v,i)=>v/d*(p[i]<0?-1:1))};const i=q[0]>q[1]?(q[0]>q[2]?0:2):(q[1]>q[2]?1:2),n=[0,0,0];n[i]=p[i]<0?-1:1;return{d:q[i],n}}
function segBox(k,a,b){const at=t=>[a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t,a[2]+(b[2]-a[2])*t];let l=0,r=1;for(let i=0;i<12;i++){const m=l+(r-l)*.382,n=l+(r-l)*.618;if(sdBox(k,...at(m)).d<sdBox(k,...at(n)).d)r=n;else l=m}const t=(l+r)/2,p=at(t);return{t,p,...sdBox(k,...p)}}
let CT=[];const GROUND=mkBody({name:'ground'});PH.bodies.length=0;
function touch(A,ra,B,rb,nx,ny,nz,pen,h,mu){ // n points from A to B
 const va=velAt(A,ra),vb=velAt(B,rb),vn=(vb[0]-va[0])*nx+(vb[1]-va[1])*ny+(vb[2]-va[2])*nz,w=wAt(A,ra,nx,ny,nz)+wAt(B,rb,nx,ny,nz);if(!w)return;
 let k=Math.min(pen,.02)/w;if(B.root)k=Math.min(k,1.5e4*h*h);NOREC=!!B.root;push(A,ra,-nx*k,-ny*k,-nz*k);push(B,rb,nx*k,ny*k,nz*k);NOREC=false;CT.push({A,B,ra,rb,nx,ny,nz,k,vn,mu})}
/* the ground is flat apart from pits: a point inside one meets its floor and sides instead */
PH.pits=[];PH.hAt=()=>0;PH.nAt=()=>[0,1,0];const pitAt=(x,z,m=0)=>PH.pits.find(p=>x>p.x0-m&&x<p.x1+m&&z>p.z0-m&&z<p.z1+m),groundAt=(x,z)=>{const p=pitAt(x,z);return p?-p.d:PH.hAt(x,z)};
function ground(b,r,rad,h,mu){const x=b.x+r[0],y=b.y+r[1],z=b.z+r[2],T=(nx,ny,nz,pen)=>touch(GROUND,[x-nx*rad,y-ny*rad,z-nz*rad],b,[r[0]-nx*rad,r[1]-ny*rad,r[2]-nz*rad],nx,ny,nz,pen,h,mu);
 if(PH.pits.length){if(b.door&&(y<-.25||pitAt(x,z,.7)))return;const p=pitAt(x,z);if(p){if(rad-y-p.d>0)T(0,1,0,rad-y-p.d);if(y<-.1&&!b.door){const a=rad-(x-p.x0),c=rad-(p.x1-x),d=rad-(z-p.z0),e=rad-(p.z1-z);if(a>0)T(1,0,0,a);if(c>0)T(-1,0,0,c);if(d>0)T(0,0,1,d);if(e>0)T(0,0,-1,e)}return}
  if(y<rad){const q=pitAt(x,z,.7);if(q){const dx=x<q.x0?q.x0-x:x>q.x1?q.x1-x:0,dz=z<q.z0?q.z0-z:z>q.z1?q.z1-z:0,d=Math.hypot(dx,dz);if(rad-y>d+.12){if(!b.door&&d>1e-4)T(dx/d,0,dz/d,d+rad);return}}}}
 if(x*x+z*z>324){const n=PH.nAt(x,z),p=rad-(y-PH.hAt(x,z))*n[1];if(p>0)T(n[0],n[1],n[2],p);return}if(rad-y>0)T(0,1,0,rad-y)}
/* a hard knock between two things is written down, the game decides afterwards what breaks */
const ZERO3=[0,0,0];/* what you carry only leans on things: it never counts as a blow */
function note(pr,A,B,ra,rb,nx,ny,nz){if(A.held)A.bump=PH.time;if(B.held)B.bump=PH.time;if(!PH.watch||(pr.hot||0)>PH.time||(B.troll&&!B.troll.loose)||(A.troll&&!A.troll.loose))return;const va=A.held?ZERO3:velAt(A,ra),vb=B.held?ZERO3:velAt(B,rb),v=(va[0]-vb[0])*nx+(va[1]-vb[1])*ny+(va[2]-vb[2])*nz;if(v<3)return;const w=wAt(A,ra,nx,ny,nz)+wAt(B,rb,nx,ny,nz);if(!w)return;const E=.5*v*v/w;if(E<18)return;pr.hot=PH.time+.12;PH.hits.push({A,B,pt:[A.x+ra[0],A.y+ra[1],A.z+ra[2]],n:[nx,ny,nz],v,E,va:[A.vx,A.vy,A.vz],vb:[B.vx,B.vy,B.vz]})}
function contacts(h){CT=[];
 for(const b of PH.bodies){if(!b.im||b.root)continue;const wild=b.x*b.x+b.z*b.z>256;if(b.y-b.br>(wild?PH.hAt(b.x,b.z)+.1+b.br*.8:.02))continue;
  if(b.disc){const a=Q(b.q,0,0,1),x=a[1]*a[0],y=-1+a[1]*a[1],z=a[1]*a[2],d=Math.hypot(x,y,z)||1;ground(b,[x/d*b.disc,y/d*b.disc,z/d*b.disc],0,h,.9);continue}
  for(const p of b.pts){const r=Q(b.q,...p);if(wild||b.y+r[1]<0)ground(b,r,0,h,.7)}
  for(const c of b.caps)for(const e of c.a===c.b?[c.a]:[c.a,c.b]){const r=Q(b.q,...e);if(wild||b.y+r[1]<c.r)ground(b,r,c.r,h,b.lodge?2.5:.7)}}
 for(const pr of PH.pairs){const[A,B]=pr;if(pr.off)continue;if(A.boxes||B.boxes){boxPair(pr,A,B,h);continue}for(const c of A.caps)for(const d of B.caps){const s=segseg(toW(A,c.a),toW(A,c.b),toW(B,d.a),toW(B,d.b)),x=s.q[0]-s.p[0],y=s.q[1]-s.p[1],z=s.q[2]-s.p[2],dist=Math.hypot(x,y,z),pen=c.r+d.r-dist;if(pen<=0)continue;
   const k=1/(dist||1),nx=dist?x*k:0,ny=dist?y*k:1,nz=dist?z*k:0,ra=[s.p[0]+nx*c.r-A.x,s.p[1]+ny*c.r-A.y,s.p[2]+nz*c.r-A.z],rb=[s.q[0]-nx*d.r-B.x,s.q[1]-ny*d.r-B.y,s.q[2]-nz*d.r-B.z];
   if(PH.onHit&&B.troll){const va=velAt(A,ra),vb=velAt(B,rb),v=(va[0]-vb[0])*nx+(va[1]-vb[1])*ny+(va[2]-vb[2])*nz;if(v>1.8&&(A.im||!B.root)&&PH.onHit(A,B,[s.p[0]+nx*c.r,s.p[1]+ny*c.r,s.p[2]+nz*c.r],[nx,ny,nz],v,s.s)){pr.off=1;break}if(B.troll.C.me&&B.root)continue}
   note(pr,A,B,ra,rb,nx,ny,nz);touch(A,ra,B,rb,nx,ny,nz,pen,h,.5)}}}
function boxPair(pr,A,B,h){const hit=(X,Y,w,n,pen,s)=>{const f=X==A?1:-1,nx=n[0]*f,ny=n[1]*f,nz=n[2]*f,ra=[w[0]-A.x,w[1]-A.y,w[2]-A.z],rb=[w[0]-B.x,w[1]-B.y,w[2]-B.z];
  if(PH.onHit&&B.troll&&(A.im||!B.root)){const va=velAt(A,ra),vb=velAt(B,rb),v=(va[0]-vb[0])*nx+(va[1]-vb[1])*ny+(va[2]-vb[2])*nz;if(v>1.8&&PH.onHit(A,B,w,[nx,ny,nz],v,s)){pr.off=1;return}if(B.troll.C.me&&B.root)return}note(pr,A,B,ra,rb,nx,ny,nz);touch(A,ra,B,rb,nx,ny,nz,pen,h,.6)};
 for(const[X,Y]of[[A,B],[B,A]]){if(!X.boxes)continue;for(const c of Y.caps){const a=toL(X,toW(Y,c.a)),b=toL(X,toW(Y,c.b));const M=[(a[0]+b[0])/2,(a[1]+b[1])/2,(a[2]+b[2])/2],hl=Math.hypot(a[0]-b[0],a[1]-b[1],a[2]-b[2])/2+c.r;for(const k of X.boxes){const x=Math.abs(M[0]-k.o[0])-k.h[0],y=Math.abs(M[1]-k.o[1])-k.h[1],z=Math.abs(M[2]-k.o[2])-k.h[2];if(x>hl||y>hl||z>hl)continue;const m=segBox(k,a,b),L=c.a===c.b||m.d>c.r?[m]:[m,{t:0,p:a,...sdBox(k,...a)},{t:1,p:b,...sdBox(k,...b)}];for(const e of L)if(e.d<c.r&&!pr.off){const n=Q(X.q,...e.n),w=toW(X,e.p.map((v,i)=>v-e.n[i]*e.d));hit(X,Y,w,n,c.r-e.d,e.t)}}}
  if(Y.boxes)for(const p of Y.pts){const a=toL(X,toW(Y,p));for(const k of X.boxes){const e=sdBox(k,...a);if(e.d<0)hit(X,Y,toW(X,a),Q(X.q,...e.n),-e.d,.5)}}}}
// how deep two bodies are inside each other (0 or less: apart)
function depth2(A,B){let m=-9;for(const[X,Y]of[[A,B],[B,A]])if(X.boxes){for(const k of X.boxes){for(const c of Y.caps)m=Math.max(m,c.r-segBox(k,toL(X,toW(Y,c.a)),toL(X,toW(Y,c.b))).d);for(const p of Y.pts)m=Math.max(m,-sdBox(k,...toL(X,toW(Y,p))).d)}}
 if(!A.boxes&&!B.boxes)for(const c of A.caps)for(const d of B.caps){const s=segseg(toW(A,c.a),toW(A,c.b),toW(B,d.a),toW(B,d.b));m=Math.max(m,c.r+d.r-Math.hypot(s.p[0]-s.q[0],s.p[1]-s.q[1],s.p[2]-s.q[2]))}return m}
/* once nothing fastens two parts any more they may collide again. If they still sit deep inside each other, that waits until they have come apart */
function unfasten(A,B){if(A.troll||B.troll||A==GROUND||B==GROUND)return;const k=key(A,B);if(PH.joints.some(j=>!j.dead&&((j.A==A&&j.B==B)||(j.A==B&&j.B==A))))return;PH.ignore.delete(k);PH.soft.add(k)}
function broad(dt){PH.pairs=[];const L=PH.bodies;for(let i=0;i<L.length;i++)for(let j=i+1;j<L.length;j++){let a=L[i],b=L[j];if(!(a.im||a.root)&&!(b.im||b.root))continue;if(a.troll&&b.troll&&(!!a.troll.loose==!!b.troll.loose||a.troll.C==b.troll.C&&!(a.thrown>PH.time||b.thrown>PH.time)))continue;if(a.stick||b.stick||(a.held&&b.troll)||(b.held&&a.troll))continue;{const M=a.troll&&a.troll.C.me?b:b.troll&&b.troll.C.me?a:null;if(M&&(M.free>PH.time||M.thrown>PH.time||M.fly))continue}if(a.ghost||b.ghost){if(a.ghost&&b.ghost||(a.grp!=null&&a.grp===b.grp)||(a.ghost?a:b).caps.length+((a.ghost?a:b).boxes?1:0)==0)continue}if(PH.ignore.has(key(a,b))||(a.door&&!b.im&&!b.root)||(b.door&&!a.im&&!a.root))continue;{const X=a.troll&&!a.troll.loose?a:b.troll?b:null,Y=X==a?b:a;if(X&&X.root&&Y.walk&&/thigh|shin/.test(X.troll.n))continue}
  const m=a.br+b.br+.15+(Math.hypot(a.vx,a.vy,a.vz)+Math.hypot(b.vx,b.vy,b.vz))*dt*1.5,x=a.x-b.x,y=a.y-b.y,z=a.z-b.z;if(x*x+y*y+z*z<m*m){const kk=key(a,b);if(a.snap||b.snap){PH.soft.add(kk);continue}if(PH.soft.has(kk)){if(depth2(a,b)>.06)continue;PH.soft.delete(kk)}if((a.ghost||b.ghost)&&!a.troll&&!b.troll&&!PH.seen.has(kk)){PH.seen.add(kk);if(depth2(a,b)>-.03){PH.soft.add(kk);continue}}if(a.troll&&!(b.troll&&a.troll.loose))[a,b]=[b,a];PH.pairs.push([a,b])}}}
function substep(h,RS){PH.time+=h;
 for(const b of PH.bodies){if(b.root||!b.im)continue;b.px=b.x;b.py=b.y;b.pz=b.z;b.pq={x:b.q.x,y:b.q.y,z:b.q.z,w:b.q.w};b.vy-=GRAV*h;if(b.press){const r=[b.press[0]-b.x,b.press[1]-b.y,b.press[2]-b.z];vpush(b,r,0,-b.press[3]*h,0);if(b.bn)rec(b,r,0,-b.press[3]*h*h,0)}
  if(b.drive){const a=Q(b.q,0,0,1),w=b.wx*a[0]+b.wy*a[1]+b.wz*a[2];const rt=b.ratio||1;if(w<CRANKSPEED/rt){const k=HAND*HANDLE*rt*b.ii[2]*h;b.wx+=a[0]*k;b.wy+=a[1]*k;b.wz+=a[2]*k}}
  b.x+=b.vx*h;b.y+=b.vy*h;b.z+=b.vz*h;const q=b.q,a=b.wx*h/2,c=b.wy*h/2,d=b.wz*h/2,X=q.x+a*q.w+c*q.z-d*q.y,Y=q.y+c*q.w+d*q.x-a*q.z,Z=q.z+d*q.w+a*q.y-c*q.x,W=q.w-a*q.x-c*q.y-d*q.z,n=1/Math.hypot(X,Y,Z,W);q.x=X*n;q.y=Y*n;q.z=Z*n;q.w=W*n}
 for(const R of RS)if(R.on){const ax=R.gx-R.vx,az=R.gz-R.vz,d=Math.hypot(ax,az),m=R.force*R.im*h,k=d>m?m/d:1;R.vx+=ax*k;R.vz+=az*k;R.px=R.x;R.pz=R.z;R.x+=R.vx*h;R.z+=R.vz*h;for(const p of R.parts)if(p.root){p.x+=R.vx*h;p.z+=R.vz*h}}
 for(const r of PH.ropes)solveRope(r,h);for(const m of PH.mesh)solveMesh(m,h);for(const b of PH.bodies)if(b.crank)solveRatchet(b);
 for(const j of PH.joints)if(!j.dead)solveJoint(j,h);contacts(h);
 for(const b of PH.bodies){if(b.root||!b.im)continue;b.vx=(b.x-b.px)/h;b.vy=(b.y-b.py)/h;b.vz=(b.z-b.pz)/h;if(b.troll){const s=Math.hypot(b.vx,b.vy,b.vz);if(s>14){const k=14/s;b.vx*=k;b.vy*=k;b.vz*=k}}const d=qm(b.q,qc(b.pq)),s=(d.w<0?-2:2)/h,k=1-(b.door&&PH.pits.length?1.6:b.damp||.08)*h;b.wx=d.x*s*k;b.wy=d.y*s*k;b.wz=d.z*s*k;const L=k<.999?1-.1*h:1-.05*h;b.vx*=L;b.vy*=L;b.vz*=L}
 for(const R of RS)if(R.on){R.vx=(R.x-R.px)/h;R.vz=(R.z-R.pz)/h}
 for(const c of CT){const{A,B,ra,rb,nx,ny,nz}=c,va=velAt(A,ra),vb=velAt(B,rb);let x=vb[0]-va[0],y=vb[1]-va[1],z=vb[2]-va[2];const vn=x*nx+y*ny+z*nz;x-=vn*nx;y-=vn*ny;z-=vn*nz;const t=Math.hypot(x,y,z);
  if(t>1e-4){const tx=x/t,ty=y/t,tz=z/t,w=wAt(A,ra,tx,ty,tz)+wAt(B,rb,tx,ty,tz),k=Math.min(c.mu*c.k/h,t/w);vpush(A,ra,tx*k,ty*k,tz*k);vpush(B,rb,-tx*k,-ty*k,-tz*k)}
  const want=Math.max(0,c.vn<-1?-.12*c.vn:0);if(vn>want){const w=wAt(A,ra,nx,ny,nz)+wAt(B,rb,nx,ny,nz),k=(vn-want)/w;vpush(A,ra,nx*k,ny*k,nz*k);vpush(B,rb,-nx*k,-ny*k,-nz*k)}}
 for(const r of PH.ropes)if(r.k&&!r.open&&!r.dead){const a=r.nodes[0],b=r.nodes[r.nodes.length-1],ra=Q(a.b.q,...a.l),rb=Q(b.b.q,...b.l),x=b.b.x+rb[0]-a.b.x-ra[0],y=b.b.y+rb[1]-a.b.y-ra[1],z=b.b.z+rb[2]-a.b.z-ra[2],d=Math.hypot(x,y,z)||1,va=velAt(a.b,ra),vb=velAt(b.b,rb),v=((vb[0]-va[0])*x+(vb[1]-va[1])*y+(vb[2]-va[2])*z)/d,w=wAt(a.b,ra,x/d,y/d,z/d)+wAt(b.b,rb,x/d,y/d,z/d);if(w){const k=v*Math.min(.5,.6*h)/w/d;vpush(a.b,ra,x*k,y*k,z*k);vpush(b.b,rb,-x*k,-y*k,-z*k)}}
 const gone=PH.joints.filter(j=>j.dead);if(gone.length){PH.joints=PH.joints.filter(j=>!j.dead);for(const j of gone)if(j.kind!='stab')unfasten(j.A,j.B)}}
function simulate(dt,R){R=[].concat(R||[]);if(dt<=0)return;broad(dt);const n=Math.max(2,Math.ceil(dt*960));bendStart();for(let i=0;i<n;i++)substep(dt/n,R);bendEnd(dt,dt/n)}
function clearPhysics(){PH.bodies=[];PH.joints=[];PH.ropes=[];PH.mesh=[];PH.ignore=new Set();PH.soft=new Set();PH.hits=[];PH.seen=new Set();PH.pairs=[];PH.pits=[];CT=[]}
const dropBody=b=>{PH.bodies=PH.bodies.filter(x=>x!=b);PH.joints=PH.joints.filter(j=>j.A!=b&&j.B!=b)};
