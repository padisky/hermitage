/* body.js: what a person can do. Attributes run from 0 to 5000 and 1000 is an ordinary human. Everything else follows from them */
const ME={start:{str:1000,end:1000},str:1000,end:1000},HAND0=HAND,BACK=260,WEIGHT=80;
const rel=k=>ME[k]/1000,capOf=k=>ME.start[k]+Math.max(ME.start[k],1000);
const BODY={
 carry:()=>60*rel('str')**1.2,                       // kg you can hold off the ground
 drag:()=>175*rel('str')**1.2,                       // kg you can pull along by one end
 throwE:()=>235*rel('str')**1.25,                    // joules your arms put into a throw
 throwV:(m,c=1)=>Math.min(70,Math.sqrt(2*BODY.throwE()/(m+.55)))*(.3+.7*c),
 punchE:()=>110*rel('str')**1.4,
 push:()=>420*rel('str'),                            // newtons, but your feet only grip so much
 grip:load=>.8*(WEIGHT+load)*GRAV,
 crank:()=>HAND0*rel('str')**.8,
 jump:load=>5.1*Math.min(1.7,rel('str')**.22)*Math.max(.25,1-.75*load/BODY.carry()),
 tire:()=>1/rel('end')**.8                           // how fast effort wears you out
};
const LEVEL=['almost no','very little','little','below average','average','above average','great','very great','immense'],
 word=k=>{const d=ME[k]-1000,i=d<=-750?0:d<=-500?1:d<=-250?2:d<=-100?3:d<100?4:d<250?5:d<500?6:d<1000?7:8,n=k=='str'?'strength':'endurance';return ME[k]>capOf(k)?`Superhuman ${n}`:(LEVEL[i]+' '+n).replace(/^./,c=>c.toUpperCase())};
/* only work near your limit makes you better, and it gets slower the closer you are to your ceiling */
function train(k,effort,dt){const cap=capOf(k);if(ME[k]>=cap||effort<.5)return;ME[k]=Math.min(cap,ME[k]+dt*7*(Math.min(1.2,effort)-.4)*Math.max(.04,1-(ME[k]-ME.start[k])/(cap-ME.start[k])))}
function setBody(k,v){ME[k]=v;HAND=BODY.crank()}
