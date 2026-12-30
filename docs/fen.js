// Fen on its own site. It stands in the hero, then stays in the corner, and does a few things on this very page.
// These are scripted: no model runs here.
(()=>{'use strict';
const $=s=>document.querySelector(s),calm=matchMedia('(prefers-reduced-motion:reduce)').matches,root=document.documentElement;
const cl=v=>Math.max(0,Math.min(1,v)),io=k=>k<.5?4*k*k*k:1-(-2*k+2)**3/2,lerp=(a,b,k)=>a+(b-a)*k;
const FACES={fen:['Fen','#F2803F','#C2D6EA'],bao:['Bao','#7FA66A','#D3E0C2'],hoot:['Hoot','#DDA04C','#CFD8D3'],bruno:['Bruno','#C38F5A','#DAD1E6'],clover:['Clover','#E79A9C','#CBE0D3'],onyx:['Onyx','#8C90A8','#F0D9A8'],lotl:['Lotl','#F08A98','#BFE0DE'],koa:['Koa','#7E9DC2','#F3D6C4'],pond:['Pond','#79B067','#F3DF9C']};

// ---- where Fen is, and where it looks ----
const fen=$('#fen'),skin=fen.firstElementChild,spot=$('#spot'),pop=$('#pop'),arrow=$('#arrow');
let who='fen',cell='',happy=0,mouse=null,tip=null,docked=false;
const box=()=>{const s=spot.getBoundingClientRect(),d=innerWidth<=820?72:100,k=io(cl(scrollY/(innerHeight*.72)));return{x:lerp(s.left,innerWidth-d-16,k),y:lerp(s.top+scrollY*.55,innerHeight-d-14,k),w:lerp(s.width,d,k),k}};
function look(){const b=box();fen.style.transform=`translate(${b.x}px,${b.y}px) scale(${b.w/430})`;
  if(docked!=(b.k>.97)){docked=!docked;fen.classList.toggle('docked',docked);fen.tabIndex=docked?0:-1;if(!docked)open(false);else if(run)open(true)}
  const to=tip||mouse,f=(v,n)=>Math.round((cl(v/2+.5))*n);let u=3,v=2;
  if(to){u=f((to.x-b.x-b.w/2)/(innerWidth*.45),6);v=f((to.y-b.y-b.w*.55)/(innerHeight*.5),4)}
  if(performance.now()<happy)[u,v]=[2,5];else if(!calm&&performance.now()%4300<110)[u,v]=[0,5];
  const c=`${u/6*100}% ${v/5*100}%`;if(c!=cell)skin.style.backgroundPosition=cell=c}
const tick=()=>{look();requestAnimationFrame(tick)};
addEventListener('pointermove',e=>{mouse={x:e.clientX,y:e.clientY}},{passive:true});
function open(on){pop.classList.toggle('open',on);fen.setAttribute('aria-expanded',on)}
fen.onclick=()=>{const quiet=!run&&pop.classList.contains('quiet');if(!run)pop.classList.remove('quiet');open(quiet||!pop.classList.contains('open'))};
function hop(){happy=performance.now()+1600;fen.classList.remove('hop');void fen.offsetWidth;fen.classList.add('hop')}
fen.addEventListener('animationend',()=>fen.classList.remove('hop'));

// ---- the nine faces, each with its own wallpaper ----
const line=$('#line');
for(const n of['bao','hoot','bruno','clover','fen','onyx','lotl','koa','pond']){const b=document.createElement('button');b.type='button';b.dataset.n=n;b.setAttribute('aria-pressed',n=='fen');b.innerHTML=`<img src="faces/${n}-small.webp" width="220" height="220" alt="">${FACES[n][0]}`;b.onclick=()=>wear(n);line.append(b)}
let want='';
function wear(n){want=n;const im=new Image();im.onload=()=>{if(want!=n)return;who=n;skin.style.backgroundImage=`url(${im.src})`;fen.style.visibility='visible';root.style.setProperty('--accent',FACES[n][1]);root.style.setProperty('--room',FACES[n][2]);line.querySelectorAll('button').forEach(b=>b.setAttribute('aria-pressed',b.dataset.n==n));label()};im.src=`faces/${n}.webp`}
const light=$('#light');light.onclick=()=>{root.toggleAttribute('data-night');label()};
const night=()=>root.hasAttribute('data-night');

// ---- doing things: its pointer glides over and presses the page's own controls ----
let run=null;const wait=s=>new Promise((y,n)=>{const r=run;setTimeout(()=>r===run?y():n(0),s*1000)});
const frames=(s,f)=>new Promise((y,n)=>{const r=run,a=performance.now();if(calm)s=0;(function go(){if(r!==run)return n(0);const k=s?cl((performance.now()-a)/s/1000):1;f(k);k<1?requestAnimationFrame(go):y()})()});
const mid=(e,fx=.5,fy=.6)=>{const r=e.getBoundingClientRect();return{x:r.left+r.width*fx,y:r.top+r.height*fy}};
const put=p=>{tip=p;arrow.style.transform=`translate(${p.x-4}px,${p.y-3}px)`};
async function glide(e,fx,fy){if(!tip){const b=box();put({x:b.x+b.w*.2,y:b.y+b.w*.5})}arrow.classList.add('on');const a=tip,z=mid(e,fx,fy),d=Math.hypot(z.x-a.x,z.y-a.y);
  await frames(.45+Math.min(.65,d/1500),k=>{const q=io(k),b=mid(e,fx,fy),up=Math.sin(Math.PI*q)*Math.min(70,d*.1);put({x:lerp(a.x,b.x,q),y:lerp(a.y,b.y,q)-up})});await wait(.14)}
function ripple(){const r=document.createElement('div');r.className='ring';r.style.left=tip.x+'px';r.style.top=tip.y+'px';document.body.append(r);setTimeout(()=>r.remove(),500)}
async function press(e,fx,fy){await glide(e,fx,fy);ripple();e.click()}
async function go(e){const a=scrollY,r=e.getBoundingClientRect(),z=Math.max(0,Math.min(root.scrollHeight-innerHeight,a+r.top-Math.max(70,(innerHeight-r.height)/2)));if(Math.abs(z-a)>4)await frames(Math.min(1.5,.6+Math.abs(z-a)/4500),k=>scrollTo({top:lerp(a,z,io(k)),behavior:'instant'}))}
async function type(e,s,d){if(calm){e.textContent=s;return}for(let i=1;i<=s.length;i++){e.textContent=s.slice(0,i);await wait(d)}}

const LETTER='Hi Sam,\n\nAre you free for lunch on Friday? The bakery by the station, at one?';
const to=$('#to'),sub=$('#sub'),body=$('#body'),okay=$('#okay');body.textContent=LETTER;
let answer=null;
const decide=yes=>{okay.hidden=true;const s=yes?'Sent! Well, pretend-sent. This is only a web page.':'Left as a draft. Nothing went out.';if(answer)answer(s);else if(!run){tell(s);hop();if(docked){pop.classList.add('quiet');open(true);shut()}}};
$('#yes').onclick=()=>decide(true);$('#no').onclick=()=>decide(false);

const ASK=[
  {say:()=>night()?'Turn the lights on':'Turn the lights off',async do(){tell('That switch is at the top.');await press(light);return'Done. Say it again to switch back.'}},
  {say:()=>who=='pond'?'Be a fox again':'Be a frog',async do(){const n=who=='pond'?'fen':'pond',b=line.querySelector(`[data-n=${n}]`);tell('Looking for the faces.');await go(line);await press(b);await wait(.5);return n=='pond'?'Ribbit. The wallpaper came with it.':'Good to be back.'}},
  {say:()=>'Email Sam about lunch',async do(){const m=$('#mail');okay.hidden=true;tell('Opening a new message.');to.textContent=sub.textContent=body.textContent='';await go(m);await glide(to.parentNode,.3);ripple();await type(to,'Sam Patel',.035);await glide(sub.parentNode,.4);ripple();await type(sub,'Lunch on Friday',.03);await glide(body,.2,.3);ripple();tell('Writing it.');await type(body,LETTER,.017);const s=$('#send');if(s.offsetParent)await glide(s);okay.hidden=false;tell('I won’t press Send without you.');
    const r=run;return await new Promise((y,n)=>{answer=s=>{answer=null;y(s)};r.end=()=>{answer=null;n(0)}})},drop(){to.textContent='Sam Patel';sub.textContent='Lunch on Friday';body.textContent=LETTER;okay.hidden=false}},
  {say:()=>'Show me how to get Fen',async do(){const d=$('#dl');d.classList.remove('here');tell('It’s near the end of the page.');await go(d);await glide(d,.5,1.3);d.classList.add('here');await wait(.9);return'This one. Then drag it into Applications.'}},
];
const HELLO='Pick one. It’s a scripted demo, on this very page.';
const decks=[...document.querySelectorAll('.talk')].map(t=>{const p=document.createElement('p');p.textContent=HELLO;if(t.id=='pop')p.setAttribute('role','status');t.append(p);const b=ASK.map(a=>{const b=document.createElement('button');b.type='button';b.onclick=()=>start(a);t.append(b);return b});return{t,p,b}});
function tell(s){decks.forEach(d=>d.p.textContent=s)}
function label(){decks.forEach(d=>d.b.forEach((b,i)=>b.textContent=ASK[i].say()));light.setAttribute('aria-label',night()?'Lights on':'Lights off')}
let closing=0;const shut=()=>{clearTimeout(closing);closing=setTimeout(()=>{if(!run){open(false);tell(HELLO);setTimeout(()=>run||pop.classList.remove('quiet'),250)}},5000)};
function mark(a){decks.forEach(d=>{if(a)d.t.classList.add('quiet');d.b.forEach((b,i)=>b.classList.toggle('now',ASK[i]===a))})}
async function start(a){stop();clearTimeout(closing);const me=run={a};mark(a);if(docked)open(true);
  try{const s=await a.do();if(run!==me)return;tell(s);hop()}catch(e){if(e)throw e;return}
  run=null;mark(null);arrow.classList.remove('on');tip=null;shut()}
function stop(){if(!run)return;const r=run;run=null;r.end&&r.end();r.a.drop&&r.a.drop();mark(null);arrow.classList.remove('on');tip=null;tell('Stopped. You’re in charge.');shut()}
// Your hand comes first, as in the app. While it waits for your answer, you can scroll as you like.
const mine=()=>{if(run&&!answer)stop()};addEventListener('wheel',mine,{passive:true});addEventListener('touchmove',mine,{passive:true});
addEventListener('keydown',e=>{if(e.key=='Escape'){if(run)stop();else open(false)}});
$('#again').onclick=()=>start(ASK[2]);

new IntersectionObserver(([e],o)=>{if(e.isIntersecting){e.target.classList.add('go');o.disconnect()}},{threshold:.5}).observe($('#sums'));
document.querySelectorAll('.cmd').forEach(c=>{const b=document.createElement('button');b.type='button';b.textContent='Copy';b.onclick=async()=>{try{await navigator.clipboard.writeText(c.querySelector('pre').textContent);b.textContent='Copied'}catch{b.textContent='Select it'}setTimeout(()=>b.textContent='Copy',1500)};c.append(b)});
fen.tabIndex=-1;label();wear('fen');tick();
})();
