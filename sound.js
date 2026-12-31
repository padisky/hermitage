/* sound.js: every sound is worked out here as a waveform, there are no recordings. SYN makes them, SND plays them in the right place */
const SR=32000,rnd_=(a=0,b=1)=>a+Math.random()*(b-a),buf=s=>new Float32Array(Math.ceil(s*SR)),mixIn=(A,B,at=0,g=1)=>{const o=at*SR|0;for(let i=0;i<B.length&&i+o<A.length;i++)A[i+o]+=B[i]*g;return A},
 norm=(A,p=.9)=>{let m=1e-6;for(const v of A)m=Math.max(m,Math.abs(v));const k=p/m;for(let i=0;i<A.length;i++)A[i]*=k;const f=Math.min(A.length,SR*.008|0);for(let i=0;i<f;i++)A[A.length-1-i]*=i/f;return A},soft=(A,d)=>{for(let i=0;i<A.length;i++)A[i]=Math.tanh(A[i]*d);return A};
/* a filter that lets one band through. f may be a function of time */
function band_(A,f,q,type='bp'){const O=new Float32Array(A.length);let x1=0,x2=0,y1=0,y2=0,b0=0,b1=0,b2=0,a1=0,a2=0;for(let i=0;i<A.length;i++){if(i%32==0){const F=Math.min(SR*.46,Math.max(20,typeof f=='function'?f(i/SR):f)),w=2*Math.PI*F/SR,s=Math.sin(w),c=Math.cos(w),al=s/(2*q),a0=1+al;if(type=='bp'){b0=al/a0;b1=0;b2=-al/a0}else if(type=='lp'){b0=b2=(1-c)/2/a0;b1=(1-c)/a0}else{b0=b2=(1+c)/2/a0;b1=-(1+c)/a0}a1=-2*c/a0;a2=(1-al)/a0}const x=A[i],y=b0*x+b1*x1+b2*x2-a1*y1-a2*y2;x2=x1;x1=x;y2=y1;y1=y;O[i]=y}return O}
const noise=(s,env)=>{const A=buf(s);for(let i=0;i<A.length;i++)A[i]=(Math.random()*2-1)*env(i/SR);return A},dec=(t,d)=>Math.exp(-t/d),
 /* something hard that rings: [pitch, seconds, loudness] for each way it can shake */
 ring__=(M,s,jit=.03)=>{const A=buf(s);for(const[f0,d,g]of M){const f=f0*rnd_(1-jit,1+jit),p=rnd_(0,6);for(let i=0;i<A.length;i++){const t=i/SR;A[i]+=Math.sin(6.2832*f*t+p)*Math.exp(-t/d)*g*Math.min(1,t*2500)}}return A},
 drop_=(f0,f1,d,s,g=1)=>{const A=buf(s);let p=0;for(let i=0;i<A.length;i++){const t=i/SR;p+=6.2832*(f1+(f0-f1)*Math.exp(-t/(d*.35)))/SR;A[i]=Math.sin(p)*Math.exp(-t/d)*g*Math.min(1,t*900)}return A},
 /* many tiny cracks, thick at the start and thinner later */
 cracks=(n,s,lo,hi,d=.006,pow=2.2)=>{const A=buf(s);for(let i=0;i<n;i++)mixIn(A,ring__([[rnd_(lo,hi),d*rnd_(.5,1.6),1],[rnd_(lo,hi)*1.7,d*.6,.6]],d*7),s*.8*Math.random()**pow,rnd_(.25,1)*(i?1:1.6));return A},
 bubbles=(n,s,lo=350,hi=1300)=>{const A=buf(s);for(let i=0;i<n;i++){const f=rnd_(lo,hi),l=rnd_(.012,.045),B=buf(l);let p=0;for(let j=0;j<B.length;j++){const u=j/B.length;p+=6.2832*f*(1+u*rnd_(.5,.9))/SR;B[j]=Math.sin(p)*Math.sin(Math.PI*u)**1.5}mixIn(A,B,Math.random()**1.5*(s-.05),rnd_(.2,.9))}return A};
/* wood: thousands of fibres. Each one is a dry tick without a pitch of its own; many weak ones, few strong ones */
const fibres=(s,rate,f0,f1,g=1)=>{const A=buf(s+.03);let t=0;while(t<s){t+=-Math.log(1-Math.random())/Math.max(8,rate(t/s));if(t>=s)break;const a=Math.random()**3.2*2.4+.06,d=rnd_(.0004,.0022)*(1+a*.6),o=t*SR|0,n=d*6*SR|0;let y=0;const k=rnd_(.25,.95);for(let i=0;i<n&&o+i<A.length;i++){y+=((Math.random()*2-1)-y)*k;A[o+i]+=y*a*Math.exp(-i/SR/d)}}return band_(band_(A,f0,.7,'hp'),f1,.7,'lp').map(v=>v*g*2.4)},
 /* a board torn along its grain */
 tearing=(s,g=1)=>{const A=buf(s);let k=0,v=0;for(let i=0;i<A.length;i++){const u=i/A.length;if(Math.random()<(420-330*u)/SR)k=Math.random()**2+.12;k*=.9955;v+=(k-v)*.12;A[i]=(Math.random()*2-1)*v*(1-u)**1.4}return mixIn(band_(A,t=>1500-600*t/s,.6),band_(A,430,.8),0,.8).map(q=>q*g*2.2)},
 bodyk=(f,d,g=1)=>{const A=noise(d*5,t=>dec(t,d*.5));return band_(A,f,1.6).map(v=>v*g*3)};
/* the building blocks of a wound */
const sat_=(A,d)=>soft(norm(A,1),d*1.25);
const thud_=(f0,f1,d)=>{const A=buf(d*4.5);let p=0;for(let i=0;i<A.length;i++){const t=i/SR;p+=6.2832*1.5*(f1+(f0-f1)*Math.exp(-t/(d*.32)))/SR;A[i]=.5*(Math.tanh(3.4*Math.sin(p)+.5)-.46)*Math.exp(-t/d)*Math.min(1,t*1400)}return A},
 /* fibres giving way one after another */
 rip=(s,f0,f1,g)=>{const A=buf(s);let k=0,v=0;for(let i=0;i<A.length;i++){const t=i/SR,u=t/s;if(Math.random()<(150-90*u)/SR)k=rnd_(.5,1);k*=.9972;v+=(k-v)*.03;A[i]=(Math.random()*2-1)*(v*1.5+.12)*Math.min(1,t*160)*(1-u)**1.2}return band_(band_(A,t=>f0+(f1-f0)*t/s,.75),2300,.7,'lp').map(v=>v*g*2.6)},
 /* wet meat being pushed aside */
 squelch=(s,a,b,c)=>{const A=buf(s);let k=0;for(let i=0;i<A.length;i++){const u=i/A.length;if(Math.random()<55/SR)k=1;k*=.9984;A[i]=(Math.random()*2-1)*(.3+k*.9)*Math.sin(Math.PI*Math.min(1,u*1.05))**.7}const F=t=>{const u=t/s;return u<.4?a+(b-a)*u/.4:b+(c-b)*(u-.4)/.6};return band_(mixIn(band_(A,F,4.5),band_(A,t=>F(t)*2.1,3.5),0,.45),1500,.7,'lp').map(v=>v*3.4)},
 plaps=(n,s,g)=>{const A=buf(s+.12);for(let i=0;i<n;i++){const f=rnd_(170,620);mixIn(A,band_(noise(.07,t=>dec(t,rnd_(.007,.016))),f,1),Math.random()**1.25*s,rnd_(.4,1)*g*7)}return band_(A,850,.7,'lp').map(v=>v*1.6)},
 snap_=k=>{const A=noise(.05,t=>dec(t,.0022));mixIn(A,ring__([[620*k,.011,1.1],[1180*k,.009,1.2],[2050*k,.007,1],[3300*k,.004,.6]],.05,.08),0,1.1);return A};
/* a throat: a buzzing source, roughness, breath, and the shape of the mouth. f0, F: functions of 0..1 */
function voice(s,f0,F,o={}){const n=Math.ceil(s*SR),A=new Float32Array(n),rough=o.rough||0,br=o.breath||.12;let p=0,j=0,sub=0,am=1,lp=0;for(let i=0;i<n;i++){const u=i/n;if(i%64==0){j+=(rnd_(-1,1)*(.012+rough*.05)-j)*.35;am+=(rnd_(1-rough*.85,1)-am)*.3}const f=f0(u)*(1+j+.012*Math.sin(i/SR*36));p+=f/SR;if(p>=1){p-=1;sub^=1}const g=p<.62?Math.sin(Math.PI*p/.62)**2*(1-.35*p):-.55*Math.exp(-(p-.62)*22),nz=Math.random()*2-1;lp+=(nz-lp)*.6;A[i]=(g*(sub?1-rough*.55:1)*am+lp*br*(.4+g))*o.env(u)}
 const O=new Float32Array(n);[[0,7,1],[1,9,.75],[2,10,.5],[3,11,.28]].forEach(([k,q,g])=>{const f=[...F(0),3700*(o.size||1)][k],B=band_(A,t=>{const a=[...F(Math.min(1,t/s)),3700*(o.size||1)];return a[k]||f},q*.62);for(let i=0;i<n;i++)O[i]+=B[i]*g*2.4});for(let i=0;i<n;i++)O[i]+=A[i]*.07;return soft(O,o.drive||1.6)}
const env_=(a,r)=>u=>Math.min(1,u/a)*Math.min(1,(1-u)/r),lerp_=(...P)=>u=>{const x=u*(P.length-1),i=Math.min(P.length-2,x|0);return P[i]+(P[i+1]-P[i])*(x-i)},mouth=(a,b)=>u=>a.map((v,i)=>v+(b[i]-v)*u);
/* ---------- a throat that tries to speak. Each sound of a word: [shape of the mouth, voice, breath, hiss pitch, hiss] ---------- */
const PH_={AA:[[730,1090,2440],1],IY:[[280,2290,3010],1],IH:[[400,1950,2550],1],EH:[[540,1800,2480],1],AE:[[690,1660,2430],1],UW:[[310,870,2240],1],OW:[[520,900,2400],1],U_:[[370,820,2300],1],AH:[[640,1190,2390],1],ER:[[480,1350,1700],1],AO:[[580,860,2450],1],N:[[280,1650,2600],.42],M:[[260,1050,2200],.4],NG:[[280,2100,2700],.4],L:[[350,1080,2700],.62],R:[[400,1180,1620],.68],W:[[300,680,2200],.62],Y:[[280,2230,3000],.7],V:[[300,1100,2300],.4,0,3800,.12],Z:[[300,1700,2600],.35,0,5200,.35],B:[[250,850,2200],.1,0,500,0,'b'],D:[[260,1700,2600],.1,0,3300,0,'b'],G:[[250,1950,2400],.1,0,1700,0,'b'],P:[[400,1000,2300],0,0,700,0,'p'],T:[[400,1750,2650],0,0,3900,0,'p'],K:[[400,1800,2400],0,0,1900,0,'p'],CH:[[350,1900,2700],0,0,2900,.9,'p'],S:[[320,1700,2650],0,0,5600,.75],SH:[[320,1800,2600],0,0,2700,.85],F:[[320,1100,2300],0,0,3600,.3],H:[null,0,1.1],_:[null,0]};
function speak(W,o={}){const L=W.split(' ').map(x=>{const[p,d]=x.split(':');return{p,q:PH_[p],d:(d?+d:/^(AA|IY|IH|EH|AE|UW|OW|U_|AH|ER|AO)$/.test(p)?.15:p=='_'?.09:PH_[p][5]?.075:.08)*(o.slow||1)*rnd_(.92,1.1)}});for(let i=0;i<L.length;i++)L[i].F=L[i].q[0]||(L.slice(i+1).find(x=>x.q[0])||L.slice(0,i).reverse().find(x=>x.q[0])).q[0];let t=0;for(const x of L){x.t=t;t+=x.d}const S=t+.12,sz=o.size||1,at=T_=>{let i=L.findIndex(x=>T_<x.t+x.d);return i<0?L.length-1:i},
  mix=(T_,g)=>{const i=at(T_),x=L[i],w=Math.min(.045,x.d*.45),u=T_-x.t,n=x.t+x.d-T_,v=g(x);if(u<w&&i)return v+(g(L[i-1])-v)*.5*(1-u/w);if(n<w&&i<L.length-1)return v+(g(L[i+1])-v)*.5*(1-n/w);return v},
  F=u=>[0,1,2].map(k=>mix(Math.min(t,u*S),x=>x.F[k])*sz),am=T_=>T_>t?Math.max(0,1-(T_-t)/.1)*mix(t-.001,x=>x.q[1]):mix(T_,x=>x.q[1]),h=T_=>T_>t?0:mix(T_,x=>x.q[2]||0),f0=o.f0||lerp_(140,150,110);
 const A=voice(S,f0,F,{env:u=>Math.min(1,u*S/.02)*am(u*S),rough:o.rough??.55,breath:.22,drive:o.drive||2.8,size:sz}),B=noise(S,T_=>h(T_)*.55+(o.rasp||0)*am(T_)*.2),N=norm(A,1);for(const[k,g]of[[0,.9],[1,1],[2,.7]]){const C=band_(B,T_=>F(Math.min(1,T_/S))[k],5);mixIn(N,C,0,g*2.2)}
 for(const x of L){const[,,,hp,hg,st]=x.q;if(hg)mixIn(N,band_(noise(x.d*1.15,T_=>Math.sin(Math.PI*Math.min(1,T_/(x.d*1.15)))**.6),hp*(sz<.8?.72:1),1.6),x.t,hg*(st?1:.85));if(st){const b=st=='p'?1:.55;mixIn(N,band_(noise(.022,T_=>dec(T_,.005)),hp*(sz<.8?.72:1),1.3),x.t+x.d-.018,2.3*b);if(st=='p')mixIn(N,band_(noise(.05,T_=>dec(T_,.02)),T_=>F(Math.min(1,(x.t+x.d+T_)/S))[1],2),x.t+x.d-.004,.8)}}return soft(N,1.15)}
/* the words. up: shouted, low: threatened, beg: thin and breaking */
const SAY={no:'N:.08 AH:.05 AO:.16 U_:.1 UW:.12',nooo:'N:.1 AH:.06 AO:.45 U_:.25 UW:.2',nonono:'N:.07 AH:.04 AO:.09 UW:.08 _:.04 N:.07 AH:.04 AO:.09 UW:.08 _:.04 N:.07 AH:.05 AO:.17 UW:.16',killyou:'AA:.13 IY:.07 _:.02 K:.08 IH:.13 L:.1 _:.02 Y:.06 UW:.34',die:'D:.08 AA:.26 IY:.22',comehere:'K:.08 AH:.12 M:.1 H:.07 IY:.14 ER:.24',bleed:'B:.07 L:.09 IY:.32 D:.09 AH:.03',please:'P:.1 L:.07 IH:.05 IY:.27 Z:.12 S:.1',mercy:'M:.1 ER:.2 S:.12 IY:.28',helpme:'H:.12 AE:.04 EH:.12 L:.07 P:.12 _:.02 M:.08 IH:.04 IY:.26',stop:'S:.11 T:.07 AA:.2 P:.08 AH:.02',myarm:'M:.09 AA:.12 IY:.08 AA:.26 R:.12 M:.16',myleg:'M:.09 AA:.12 IY:.07 L:.09 EH:.22 G:.08 AH:.03',mother:'M:.1 AH:.17 V:.05 D:.03 ER:.3',getup:'G:.07 EH:.13 T:.07 AH:.15 P:.08 AH:.02',dead:'Y:.05 ER:.13 D:.06 EH:.24 D:.08 AH:.03',
 t_meat:'M:.13 IY:.34 T:.11',t_smash:'S:.13 M:.11 AE:.4 SH:.24',t_eatyou:'AA:.16 IY:.08 _:.02 IY:.22 T:.08 Y:.06 UW:.42',t_no:'N:.09 AH:.06 AO:.26 UW:.24',t_little:'L:.1 IH:.14 T:.07 AH:.1 L:.09 _:.03 M:.1 AE:.3 N:.15',t_crush:'K:.09 R:.1 AH:.36 SH:.24',t_hurts:'IH:.12 T:.06 H:.08 ER:.35 T:.07 S:.16'};
const TONE={up:()=>{const f=BP*1.28*rnd_(.98,1.02);return{f0:lerp_(f*.95,f*1.22,f*1.1,f*.7),rough:.55,drive:3.2,rasp:.3}},low:()=>{const f=BP*.92*rnd_(.98,1.02);return{f0:lerp_(f*1.05,f*1.14,f*.95,f*.72),rough:.8,drive:3,rasp:.8,slow:1.1}},beg:()=>{const f=BP*1.2*rnd_(.98,1.02);return{f0:lerp_(f,f*1.2,f*.92,f*1.02,f*.7),rough:.4,drive:2,rasp:.3,slow:1.18}},cry:()=>{const f=BP*1.5*rnd_(.98,1.02);return{f0:lerp_(f*.85,f*1.3,f*1.2,f*.65),rough:.6,drive:3.8,rasp:.6}},troll:()=>{const f=64*rnd_(.98,1.02);return{f0:lerp_(f*1.05,f*1.25,f*1.05,f*.7),rough:.92,drive:4.2,rasp:1.1,size:.7,slow:1.18}}};
const TONEOF={no:'up',nooo:'cry',nonono:'beg',killyou:'low',die:'up',comehere:'low',bleed:'low',please:'beg',mercy:'beg',helpme:'beg',stop:'up',myarm:'cry',myleg:'cry',mother:'beg',getup:'low',dead:'low'};
/* the pitch a man speaks at. Everything he utters is so many times this */
const BP=122,hz=(...K)=>{const w=rnd_(.98,1.02);return lerp_(...K.map(k=>k*BP*w))};
const AH=[780,1250,2650],UH=[560,1050,2450],EH=[620,1750,2600],OH=[480,850,2400],SYN={
 // fighting
 clang:()=>{const k=rnd_(.85,1.15);return mixIn(mixIn(ring__([[310*k,.16,.7],[655*k,.2,.8],[1120*k,.24,.75],[1735*k,.2,.6],[2510*k,.15,.5],[3620*k,.1,.4],[5100*k,.06,.3]],.75),noise(.03,t=>dec(t,.005)),0,1.1),drop_(150,70,.06,.2),0,.9)},
 parry:()=>{const k=rnd_(.9,1.12);return mixIn(mixIn(ring__([[1480*k,.4,.5],[2230*k,.45,.6],[3390*k,.36,.6],[4870*k,.26,.5],[6610*k,.16,.4],[8300*k,.1,.3]],1),band_(noise(.2,t=>dec(t,.05)),t=>7000-t*16000,2),0,1.3),noise(.02,t=>dec(t,.003)),0,1.2)},
 chain:()=>{const A=buf(.4);for(let i=0;i<34;i++)mixIn(A,ring__([[rnd_(2300,7200),.018,1],[rnd_(3800,9500),.012,.7]],.09),Math.random()**2*.24,rnd_(.2,.8));return mixIn(A,drop_(170,85,.05,.15),0,1.1)},
 shield:()=>mixIn(mixIn(ring__([[128,.07,1],[236,.06,.9],[395,.045,.7],[640,.03,.5],[1080,.018,.4]],.35),noise(.05,t=>dec(t,.007)),0,.8),cracks(3,.12,500,1700,.004),0,.4),
 leather:()=>mixIn(band_(noise(.16,t=>dec(t,.022)),750,.8),drop_(140,70,.05,.16),0,.9),
 // flesh is heavy and thick: a deep blow, fibres tearing, something wet closing again. Nothing here rings or bubbles
 cut:()=>mixIn(mixIn(mixIn(buf(.42),thud_(118,44,.1),0,1.25),rip(.2,1500,480,.75),.004,1.15),band_(noise(.05,t=>dec(t,.012)),2700,1.2),0,.45),
 cutdeep:()=>{const A=mixIn(buf(.75),thud_(96,34,.16),0,1.6);mixIn(A,rip(.34,1250,300,.9),.004,1.5);mixIn(A,squelch(.36,240,560,210),.09,.9);return sat_(mixIn(A,plaps(5,.4,.2),.2,.5),1.5)},
 stab:()=>{const A=mixIn(buf(.62),thud_(132,48,.085),0,1.5);mixIn(A,cracks(4,.05,380,1300,.006),0,.35);mixIn(A,squelch(.3,200,680,260),.03,1.05);return sat_(mixIn(A,rip(.13,900,420,.6),.01,.8),1.5)},
 stabdeep:()=>{const A=mixIn(buf(.95),thud_(104,36,.14),0,1.7);mixIn(A,rip(.2,900,300,.8),.008,1);mixIn(A,squelch(.62,170,520,150),.04,1.3);return sat_(mixIn(A,squelch(.25,330,210,120),.52,.7),1.6)},
 smack:()=>sat_(mixIn(mixIn(mixIn(buf(.3),thud_(128,46,.09),0,1.6),band_(noise(.1,t=>dec(t,.014)),480,.8),0,1.7),band_(noise(.02,t=>dec(t,.004)),1700,.9),0,.5),1.6),
 smackdeep:()=>sat_(mixIn(mixIn(mixIn(buf(.6),thud_(128,52,.15),0,1.1),band_(noise(.16,t=>dec(t,.03)),320,.8),0,2.6),squelch(.2,260,330,150),.03,.5),1.8),
 // bone: dry, hard, right in front of you
 bone:()=>{const A=mixIn(buf(.42),snap_(1),0,1.7);mixIn(A,snap_(.8),rnd_(.018,.04),1.1);mixIn(A,cracks(9,.2,700,2600,.005,1.5),.03,.45);return sat_(mixIn(A,thud_(190,80,.045),0,1),1.9)},
 bonebig:()=>{const A=mixIn(buf(.75),snap_(.62),0,2);for(let i=0;i<4;i++)mixIn(A,snap_(rnd_(.55,1)),.02+i*rnd_(.03,.05),rnd_(.7,1.2));mixIn(A,cracks(26,.42,420,2100,.007,1.6),.03,.75);mixIn(A,thud_(110,40,.13),0,1.6);return sat_(mixIn(A,squelch(.25,240,380,170),.1,.5),2)},
 gore:()=>{const A=mixIn(buf(1.35),thud_(76,26,.24),0,2.2);mixIn(A,snap_(.55),0,1.5);mixIn(A,cracks(24,.35,350,1700,.009),.01,.9);mixIn(A,rip(.42,1000,240,.95),.01,1.6);mixIn(A,squelch(.5,200,420,130),.12,1.2);return sat_(mixIn(A,plaps(17,.95,.3),.25,.95),1.8)},
 // blood under pressure: thick jets with the beat of the heart, and heavy drops landing
 gush:()=>{const A=buf(1.5),n=2+(Math.random()*2|0);for(let i=0;i<n;i++){const l=rnd_(.24,.34),B=noise(l,t=>Math.min(1,t*28)*dec(t,.1)*(.55+.45*Math.random()));mixIn(A,band_(band_(B,t=>640*dec(t,.2)+190,1.1),900,.7,'lp'),i*.4,(i?.8:1.25)*1.9);mixIn(A,squelch(l,150,300,120),i*.4,.7)}return sat_(mixIn(A,plaps(22,1.3,.24),.08,.8),1.6)},
 splash:()=>sat_(mixIn(plaps(7,.38,.26),band_(noise(.12,t=>dec(t,.03)),330,.9),0,1),1.4),
 // wooshes: band, width, seconds
 ...Object.fromEntries([['w_knife',2100,.13],['w_sword',1050,.24],['w_axe',680,.27],['w_mace',470,.3],['w_spear',1350,.17],['w_fist',620,.15],['w_big',210,.55],['w_throw',800,.3]].map(([k,f,s])=>[k,()=>{const v=rnd_(.88,1.12),A=band_(noise(s,t=>Math.exp(-(((t/s-.52)/.2)**2))),t=>f*v*(.6+.9*Math.exp(-(((t/s-.55)/.22)**2))),k=='w_big'?1:1.7);return k=='w_sword'?mixIn(A,ring__([[3150*v,.09,.05],[4700*v,.07,.04]],s),s*.35,.5):A}])),
 // the world
 thump:()=>mixIn(mixIn(drop_(98,36,.13,.45,1.4),band_(noise(.2,t=>dec(t,.03)),230,.7),0,1.6),band_(noise(.3,t=>dec(t,.06)*(Math.random()<.3?1:.15)),1500,.8),.01,.35),
 rock:()=>mixIn(mixIn(cracks(5,.09,700,2400,.006,1.5),ring__([[420,.02,.7],[930,.016,.6]],.12),0,1),drop_(150,70,.04,.12),0,.9),
 rubble:()=>{const A=buf(1.1);mixIn(A,cracks(12,.18,400,1800,.01),0,1.3);mixIn(A,drop_(90,38,.13,.4),0,1.4);for(let i=0;i<30;i++)mixIn(A,ring__([[rnd_(500,2200),.007,1],[rnd_(900,3000),.005,.7]],.05),.08+Math.random()**1.4*.9,rnd_(.06,.45));return A},
 wood:()=>{const k=rnd_(.8,1.2);return norm(mixIn(mixIn(mixIn(buf(.28),bodyk(190*k,.03),0,1.5),bodyk(520*k,.014),0,.9),fibres(.05,()=>260,500,3800),0,.5),1)},
 snapwood:()=>{const A=buf(1.75),q=rnd_(.1,.2);
  mixIn(A,fibres(q,u=>60+900*u*u,300,4200,.55),0,1);mixIn(A,tearing(q,.35),0,.6);                      // it gives: single fibres go first
  mixIn(A,noise(.05,t=>dec(t,.0065)),q,2.1);mixIn(A,fibres(.11,()=>1500,250,5200,1),q,2.3);             // and then all at once
  mixIn(A,bodyk(150,.075),q,1.9);mixIn(A,bodyk(340,.04),q,1.5);mixIn(A,thud_(74,30,.13),q,1);
  mixIn(A,tearing(rnd_(.4,.6),1),q+.015,1.7);mixIn(A,fibres(.75,u=>620*(1-u)**2+25,350,4600,.8),q+.04,1.3); // the long splinters tear out
  mixIn(A,noise(.03,t=>dec(t,.004)),q+rnd_(.09,.16),1);mixIn(A,fibres(.4,u=>90*(1-u)+6,600,5200,.7),q+.75,.6);return soft(norm(A,1),1.9)},
 snaprope:()=>{const A=buf(1);mixIn(A,noise(.035,t=>dec(t,.0045)),0,2.4);mixIn(A,cracks(12,.1,1400,5200,.004),0,1.1);const B=buf(.7);let p=0;for(let i=0;i<B.length;i++){const t=i/SR,f=95+190*dec(t,.1)*(1+.05*Math.sin(t*90));p+=f/SR;B[i]=((p%1)*2-1)*dec(t,.16)*Math.min(1,t*400)}mixIn(A,band_(B,t=>1500*dec(t,.12)+240,1.1),.004,1.5);mixIn(A,band_(noise(.45,t=>Math.exp(-(((t-.14)/.07)**2))),t=>2600-t*4200,1.6),.03,.9);return soft(A,1.4)},
 snapchain:()=>{const A=mixIn(buf(1),SYN.clang(),0,1);for(let i=0;i<40;i++)mixIn(A,ring__([[rnd_(1700,6000),.03,1]],.12),.04+Math.random()**1.3*.75,rnd_(.1,.5));return mixIn(A,noise(.02,t=>dec(t,.004)),0,1.5)},
 spring:()=>{const A=buf(.9);let p=0;for(let i=0;i<A.length;i++){const t=i/SR;p+=(170+45*Math.sin(t*70)*dec(t,.25))/SR;A[i]=(Math.sin(6.2832*p)+.5*Math.sin(12.9*p)+.4*Math.sin(23.7*p))*dec(t,.2)}return mixIn(A,ring__([[1250,.2,.3],[2130,.14,.2]],.5),0,1)},
 creak:()=>{const s=rnd_(.4,1),A=buf(s+.05);let t=0;const r=rnd_(24,46),w=rnd_(4,9);while(t<s){const e=Math.sin(Math.PI*t/s);mixIn(A,bodyk(rnd_(280,330),.006),t,e*rnd_(.5,1));mixIn(A,bodyk(rnd_(760,900),.004),t,e*.5);t+=1/(r*(1+.5*Math.sin(t*w)))}return mixIn(A,fibres(s,()=>70,500,3600,.4),0,.5)},
 tooth:()=>mixIn(ring__([[430,.011,1],[880,.008,.7]],.06),noise(.008,t=>dec(t,.002)),0,.5),
 /* an axe or a stone biting into wood */
 chop:()=>{const A=buf(.6);mixIn(A,bodyk(170,.035),0,1.9);mixIn(A,noise(.02,t=>dec(t,.003)),0,1.1);mixIn(A,fibres(.09,()=>900,300,4600,1),0,1.6);mixIn(A,tearing(.2,.7),.004,1);return soft(mixIn(norm(A,1),fibres(.35,u=>140*(1-u)+8,500,5000,.5),.06,.35),1.5)},
 lever:()=>mixIn(mixIn(buf(.35),SYN.wood(),0,1),ring__([[850,.03,.6],[1720,.025,.4]],.2),.09,.9),
 metal:()=>{const k=rnd_(.85,1.3),A=buf(.5);for(let i=0;i<4;i++)mixIn(A,ring__([[1350*k,.09,.7],[2470*k,.08,.6],[3980*k,.05,.5],[5600*k,.03,.3]],.35),i*rnd_(.03,.075),dec(i,1.5));return A},
 rattle:()=>{const A=buf(.45);for(let i=0;i<9;i++)mixIn(A,ring__([[rnd_(700,2600),.03,1],[rnd_(1800,5200),.02,.6]],.12),Math.random()*.3,rnd_(.15,.6));return A},
 cloth:()=>band_(noise(.26,t=>Math.sin(Math.min(1,t/.26)*Math.PI)*(.6+.4*Math.sin(t*95))),1500,.6),
 step:()=>{const A=buf(.2);mixIn(A,band_(noise(.09,t=>Math.min(1,t*120)*dec(t,.022)),rnd_(260,380),.8),0,1.5);return mixIn(A,band_(noise(.12,t=>dec(t,.03)*(Math.random()<.35?1:.1)),rnd_(1700,2800),.9),.012,.55)},
 bigstep:()=>mixIn(mixIn(drop_(62,27,.15,.5,1.5),band_(noise(.25,t=>dec(t,.05)),150,.7),0,1.5),cracks(8,.25,700,2200,.005),.03,.18),
 body:()=>mixIn(mixIn(mixIn(buf(.45),drop_(88,40,.09,.3),0,1.4),band_(noise(.16,t=>dec(t,.032)),340,.7),0,1.3),band_(noise(.2,t=>dec(t,.05)),1300,.6),.03,.25),
 place:()=>mixIn(ring__([[240,.03,1],[520,.02,.6]],.12),noise(.006,t=>dec(t,.002)),0,.4),
 heart:()=>mixIn(mixIn(buf(.5),drop_(66,38,.06,.2),0,1),drop_(58,34,.05,.2),.19,.7),
 // people
 grunt:()=>voice(rnd_(.14,.22),hz(1.1,.88),mouth(UH,OH),{env:env_(.08,.5),rough:.35,breath:.35,drive:2}),
 heave:()=>voice(rnd_(.28,.4),hz(1,1.35,.9),mouth(UH,AH),{env:env_(.12,.35),rough:.6,breath:.3,drive:2.6}),
 hurt:()=>voice(rnd_(.25,.42),hz(1.3,1.5,.95),mouth(Math.random()<.5?AH:EH,UH),{env:env_(.05,.55),rough:.5,breath:.25,drive:2.4}),
 scream:()=>voice(rnd_(.85,1.45),hz(1.5,2.1,2,1.85,1.2),mouth([860,1420,2850],[720,1200,2650]),{env:env_(.05,.3),rough:rnd_(.6,.85),breath:.3,drive:3.4}),
 dying:()=>voice(rnd_(1.1,1.7),hz(1.15,.95,.82,.68),mouth(AH,OH),{env:env_(.06,.6),rough:.75,breath:.5,drive:2}),
 gurgle:()=>{const s=rnd_(.9,1.4),A=voice(s,hz(1,.82,.92,.7),mouth(OH,UH),{env:env_(.08,.4),rough:.95,breath:.6,drive:2.4}),B=bubbles(46,s,180,700);for(let i=0;i<A.length;i++)A[i]*=.45+.55*Math.abs(Math.sin(i/SR*rnd_(56,58)));return mixIn(A,B,0,.8)},
 hurt2:()=>voice(rnd_(.3,.5),hz(1.35,1.05,1.12,.75),mouth(OH,AH),{env:env_(.03,.6),rough:.8,breath:.4,drive:2.8}),
 hurt3:()=>voice(rnd_(.18,.3),hz(1.4,1.6,1.1),mouth(EH,AH),{env:env_(.04,.45),rough:.6,breath:.35,drive:3}),
 scream2:()=>voice(rnd_(1,1.7),hz(1.4,2,1.6,2.1,1.5,.9),mouth([700,1650,2700],[880,1300,2800]),{env:env_(.03,.35),rough:.95,breath:.45,drive:4}),
 scream3:()=>{const s=rnd_(.8,1.2);return voice(s,u=>BP*2.15*(1+.08*Math.sin(u*s*52))*(u>.7?1-(u-.7)*1.4:1),mouth([830,1550,2900],[640,1100,2600]),{env:env_(.03,.25),rough:.75,breath:.5,drive:3.6})},
 sob:()=>{const s=rnd_(.9,1.4);return voice(s,hz(1.4,1.55,1.2,1.35,1.05),mouth(EH,UH),{env:u=>env_(.05,.3)(u)*(.25+.75*Math.abs(Math.sin(u*s*13))),rough:.5,breath:.9,drive:1.8})},
 pant:()=>{const s=.55;return mixIn(band_(noise(s,t=>Math.sin(Math.PI*Math.min(1,t/.22))*(t<.22?1:0)+.8*Math.max(0,Math.sin(Math.PI*(t-.27)/.26))),t=>t<.25?1300:850,1.4),voice(s,lerp_(105,90),mouth(UH,OH),{env:env_(.2,.5),rough:.9,breath:1,drive:1.4}),0,.25)},
 dying2:()=>{const s=rnd_(1.5,2.2);return voice(s,hz(1.3,1.02,1.1,.78,.62),mouth(EH,UH),{env:u=>env_(.03,.5)(u)*(.55+.45*Math.sin(u*s*19)**2),rough:.95,breath:.8,drive:2.4})},
 rattle_:()=>voice(rnd_(1.4,2),hz(.72,.62,.68,.54),mouth(UH,OH),{env:env_(.1,.6),rough:1,breath:1.4,drive:2.2}),
 growl:()=>voice(rnd_(.5,.8),hz(.8,.94,.84),mouth([420,900,2300],[600,1100,2450]),{env:env_(.2,.4),rough:1,breath:.6,drive:3}),
 roar2:()=>{const s=rnd_(1.5,2.1);return voice(s,u=>(58+34*Math.sin(Math.PI*u)**.6)*(1+.12*Math.sin(u*s*31)),mouth([500,900,1700],[300,560,1250]),{env:env_(.05,.4),rough:1,breath:.9,drive:5,size:.55})},
 trollhurt2:()=>voice(rnd_(.7,1.1),lerp_(84,106,78,56),mouth([520,1000,1800],[330,640,1400]),{env:env_(.03,.55),rough:1,breath:.8,drive:4.6,size:.55}),
 trollbreath:()=>voice(rnd_(.8,1.2),lerp_(44,52,40),mouth([330,620,1300],[290,520,1200]),{env:env_(.35,.45),rough:1,breath:1.5,drive:2.6,size:.55}),
 ...Object.fromEntries(Object.keys(SAY).map(k=>[k,()=>speak(SAY[k],TONE[k.startsWith('t_')?'troll':TONEOF[k]]())])),
 // the troll: a much bigger throat
 roar:()=>{const s=rnd_(1.3,1.8);return mixIn(voice(s,lerp_(62,92,84,48),mouth([430,760,1500],[330,610,1350]),{env:env_(.1,.35),rough:.95,breath:.7,drive:4.5,size:.55}),band_(noise(s,t=>Math.sin(Math.PI*Math.min(1,t/s))),170,.8),0,.5)},
 trollhurt:()=>voice(rnd_(.5,.8),lerp_(78,98,60),mouth([460,820,1600],[340,640,1400]),{env:env_(.05,.5),rough:.9,breath:.6,drive:4,size:.55}),
 trolldie:()=>voice(2.4,lerp_(84,70,52,36),mouth([420,700,1500],[280,520,1200]),{env:env_(.04,.6),rough:.95,breath:.8,drive:4,size:.55}),
 trollgrunt:()=>voice(rnd_(.3,.45),lerp_(70,82,55),mouth([380,680,1450],[320,600,1350]),{env:env_(.1,.5),rough:.8,breath:.6,drive:3.5,size:.55}),
 // round you
 wind:()=>{const s=9,A=band_(noise(s,t=>.5+.3*Math.sin(t*6.2832/s)+.2*Math.sin(t*6.2832*3/s+1)),t=>330+150*Math.sin(t*6.2832/s)+70*Math.sin(t*6.2832*2/s),.55),n=SR|0;for(let i=0;i<n;i++){const k=i/n;A[i]=A[i]*k+A[A.length-n+i]*(1-k)}return A.slice(0,A.length-n)},
 /* a weapon meeting something solid: the thump you feel in your arms */
 whump:()=>{const A=buf(.5),k=rnd_(.92,1.08);mixIn(A,thud_(135*k,52*k,.075),0,1.5);mixIn(A,bodyk(118*k,.06),0,2);mixIn(A,bodyk(245*k,.03),0,1.3);mixIn(A,noise(.012,t=>dec(t,.0025)),0,.5);return soft(norm(A,1),1.7)},
 treecrack:()=>{const A=buf(1.3);for(let i=0;i<3;i++)mixIn(A,fibres(.12,()=>700,250,3800,1),.12+i*rnd_(.28,.38),rnd_(.5,1.2));mixIn(A,bodyk(170,.06),.12,1.2);mixIn(A,fibres(1.2,u=>30+160*u,300,3600,.7),0,1);return norm(A)},
 treefall:()=>{const s=2.6,A=buf(s),g=noise(s,t=>.05+.95*(t/s)**2.4);mixIn(A,band_(g,t=>260+900*(t/s)**2,.8),0,1.6);mixIn(A,fibres(1.3,u=>900*(1-u)**2+60,220,4200,1),0,1.5);mixIn(A,bodyk(120,.12),.02,2.2);for(let i=0;i<6;i++)mixIn(A,bodyk(rnd_(240,330),.02),.1+i*rnd_(.1,.17),1);return soft(norm(A,1),1.4)},
 treecrash:()=>{const A=buf(2.4);mixIn(A,thud_(70,27,.26),.03,2.3);mixIn(A,bodyk(95,.16),.03,2.4);mixIn(A,fibres(.9,u=>1700*(1-u)**2+60,250,5200,1),0,1.7);mixIn(A,tearing(.6,1),.02,1.2);mixIn(A,band_(noise(2.2,t=>dec(t,.5)*(Math.random()<.25?1:.25)),2300,.7),.03,1.3);mixIn(A,thud_(60,30,.12),.42,1);return soft(norm(A,1),1.6)},
 snapstick:()=>{const A=buf(.3);mixIn(A,noise(.02,t=>dec(t,.0028)),.01,1.6);mixIn(A,fibres(.07,()=>700,700,6000,1),0,1);mixIn(A,bodyk(520,.012),.01,1.2);return norm(A)},
 rustle:()=>{const s=rnd_(.35,.5);return norm(mixIn(band_(noise(s,t=>Math.sin(Math.PI*t/s)*(Math.random()<.22?1:.16)),3600,.8),fibres(s,()=>70,900,5000,.6),0,.5),.8)},
 pull:()=>{const A=buf(.55);mixIn(A,band_(noise(.3,t=>Math.sin(Math.PI*t/.3)*(Math.random()<.25?1:.15)),3000,.8),0,.8);mixIn(A,fibres(.18,u=>300+900*u,400,4200,1),.14,1.4);mixIn(A,band_(noise(.12,t=>dec(t,.03)),420,.8),.3,1.6);return norm(A)},
 peel:()=>{const s=rnd_(.7,1),A=tearing(s,1);return norm(mixIn(A,fibres(s,u=>180+260*Math.sin(u*9)**2,350,4200,1),0,1.2),.85)},
 pick:()=>{const A=buf(.5);mixIn(A,noise(.006,t=>dec(t,.0011)),0,1.5);mixIn(A,cracks(4,.03,1300,3600,.004,1),0,1.1);mixIn(A,bodyk(300,.018),0,1.5);for(let i=0;i<10;i++)mixIn(A,band_(noise(.02,t=>dec(t,.003)),rnd_(1500,4200),2),.06+Math.random()**1.4*.38,rnd_(.1,.5));return norm(A)},
 rocksplit:()=>{const A=buf(1.2);mixIn(A,noise(.02,t=>dec(t,.004)),0,1.7);mixIn(A,cracks(9,.07,500,2600,.008,1.2),0,1.6);mixIn(A,thud_(105,40,.11),0,1.6);for(let i=0;i<16;i++)mixIn(A,mixIn(band_(noise(.05,t=>dec(t,.008)),rnd_(300,1700),1.6),thud_(rnd_(130,210),80,.02),0,.5),.12+Math.random()**1.3*.9,rnd_(.15,.75));return soft(norm(A,1),1.3)},
 knap:()=>{const A=buf(.42),k=rnd_(.88,1.15);mixIn(A,noise(.004,t=>dec(t,.0007)),0,1.5);for(const[f,d,g]of[[2350,.011,.8],[3700,.008,.6],[5400,.005,.4]])mixIn(A,band_(noise(.06,t=>dec(t,d)),f*k,7),0,g*3);mixIn(A,bodyk(420,.01),0,1);for(let i=0;i<4;i++)mixIn(A,band_(noise(.02,t=>dec(t,.0025)),rnd_(3000,6000),4),.09+Math.random()*.25,rnd_(.2,.6));return norm(A)},
 grindstone:()=>{const s=.62,A=noise(s,t=>{const u=t/s;return Math.sin(Math.PI*Math.min(1,u*1.15))**.8*(.35+.65*Math.abs(Math.sin(t*34+Math.sin(t*90))))});return norm(mixIn(band_(A,t=>1500+900*Math.sin(Math.PI*t/s),1),band_(A,430,.8),0,.7),.8)},
 whittle:()=>{const s=.3;return norm(mixIn(band_(noise(s,t=>Math.min(1,t*30)*dec(Math.max(0,t-.1),.05)*(Math.random()<.5?1:.3)),t=>1100+2600*t/s,1.2),fibres(s,()=>260,900,4800,1),0,.9),.8)},
 twist:()=>{const s=.8;return norm(mixIn(fibres(s,u=>120+140*Math.sin(u*14)**2,500,3600,1),band_(noise(s,t=>.25+.25*Math.sin(t*22)),900,.9),0,.5),.7)},
 skinning:()=>{const s=rnd_(.9,1.2),A=buf(s);mixIn(A,rip(s*.8,1700,420,1),0,1);mixIn(A,squelch(s*.9,260,560,200),.05,1);mixIn(A,fibres(s*.7,()=>200,300,2600,.6),.1,.6);return norm(A)},
 wade:()=>{const A=buf(.6);mixIn(A,band_(noise(.35,t=>Math.min(1,t*40)*dec(t,.09)*(Math.random()<.5?1:.4)),t=>520+900*t,.9),0,1.6);return norm(mixIn(A,plaps(9,.32,.6),.08,.7),.8)},
 stream:()=>{const s=5,A=band_(noise(s,t=>.5+.18*Math.sin(t*2.5133)+.12*Math.sin(t*6.2832*1.4)),560,.6);mixIn(A,band_(noise(s,t=>.3+.2*Math.sin(t*3.7699)),1700,.8),0,.45);const P=plaps(150,s-.3,.5);mixIn(A,P,0,.5);const f=SR*.25|0;for(let i=0;i<f;i++){const k=i/f;A[i]=A[i]*k+A[A.length-f+i]*(1-k)}return norm(A.slice(0,A.length-f),.7)},
 hoof:()=>{const A=buf(.2);mixIn(A,thud_(120,62,.026),0,1.3);mixIn(A,band_(noise(.08,t=>dec(t,.014)),rnd_(420,640),1),0,1.4);return norm(A,.8)},
 /* animals. Almost right */
 deer:()=>voice(rnd_(.35,.6),lerp_(310,420,250),mouth([620,1500,2700],[520,1050,2500]),{env:env_(.03,.5),rough:.8,breath:.6,drive:3.2}),
 deercry:()=>voice(rnd_(1,1.5),lerp_(420,640,600,380),mouth([900,1700,2900],[650,1200,2600]),{env:env_(.03,.35),rough:.9,breath:.4,drive:4}),
 bellow:()=>voice(rnd_(1.6,2.3),lerp_(96,150,190,128,84),mouth([380,800,2200],[720,1150,2500]),{env:env_(.12,.35),rough:.85,breath:.5,drive:3.6,size:.8}),
 boar:()=>{const A=buf(.9),n=2+Math.random()*3|0;for(let i=0;i<n;i++)mixIn(A,voice(rnd_(.12,.2),lerp_(rnd_(92,120),70),mouth([330,900,1900],[420,1200,2100]),{env:env_(.06,.5),rough:1,breath:1.1,drive:3.5,size:.8}),i*rnd_(.17,.24),rnd_(.6,1));return norm(A)},
 boarcry:()=>voice(rnd_(.8,1.4),lerp_(520,960,820,990,480),mouth([900,1900,3100],[1100,2300,3300]),{env:env_(.02,.3),rough:1,breath:.5,drive:4.5}),
 wolf:()=>voice(rnd_(.7,1.1),lerp_(84,102,88),mouth([400,1000,2300],[560,1350,2500]),{env:env_(.15,.4),rough:1,breath:.9,drive:3.6,size:.85}),
 wolfbite:()=>voice(rnd_(.22,.34),lerp_(150,215,120),mouth([700,1500,2600],[420,900,2200]),{env:env_(.04,.4),rough:1,breath:.7,drive:4}),
 howl:()=>{const s=rnd_(2.6,3.6);return voice(s,u=>(u<.18?230+u/.18*190:420+26*Math.sin(u*9)-(u>.75?(u-.75)*620:0))*(1+.012*Math.sin(u*s*33)),mouth([420,820,2500],[340,640,2300]),{env:env_(.12,.35),rough:.25,breath:.3,drive:1.7})},
 yelp:()=>voice(rnd_(.25,.45),lerp_(620,900,420),mouth([800,1700,2900],[600,1200,2700]),{env:env_(.03,.5),rough:.5,breath:.3,drive:3}),
 harecry:()=>voice(rnd_(.9,1.4),u=>1050+240*Math.sin(u*19)-u*260,mouth([1100,2300,3600],[900,1900,3300]),{env:env_(.03,.3),rough:.8,breath:.4,drive:4}),
 crow:()=>{const A=buf(1.2),n=2+Math.random()*2|0;for(let i=0;i<n;i++)mixIn(A,voice(.24,lerp_(480,560,430),mouth([950,1650,2700],[820,1500,2600]),{env:env_(.06,.35),rough:1,breath:.8,drive:4}),i*.33,rnd_(.7,1));return norm(A,.7)},
 fire:()=>{const s=5,A=band_(noise(s,()=>.16),380,.6);for(let i=0;i<70;i++)mixIn(A,ring__([[rnd_(900,4200),.003,1]],.025),Math.random()*(s-.05),rnd_(.05,.6)**1.6);return A}};
if(typeof module!='undefined')module.exports={SYN,SR,norm,SAY,speak,TONE};
