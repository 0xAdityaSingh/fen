// The opening of Fen's site. It's the film itself, drawn live: scrolling picks the scene, and the scene plays by itself.
// The drawing code comes from video/source/film-4.html, in the same 1600 x 900 space, so the two always match.
(()=>{'use strict';
const cv=document.getElementById('stage'),story=document.getElementById('story');if(!cv||!cv.getContext)return;
const c=cv.getContext('2d'),chapters=[...story.querySelectorAll('.chapter')],calmly=matchMedia('(prefers-reduced-motion:reduce)').matches,night=matchMedia('(prefers-color-scheme:dark)');
const B={line:0,meet:2.05,talk:4.4,bub:4.6,cam:7.7,n1:8.75,n2:9.55,hw:11.2,c1:12.0,r1:12.2,h1:12.8,c2:13.05,r2:13.25,h2:13.85,map:14.9,go:16.1,turn:16.75,stop:17.2,there:17.7,q:18.7,pick:20.6,mail:21.15,type:21.8,ask:23.9,allow:25.0,load:25.55,ding:28.6,end:29.3,TOTAL:34.5};
// Where each scene comes to rest, waiting for the next bit of scrolling.
const REST=[4.05,7.05,10.9,14.75,18.35,19.8,24.15,29.25];
let O='#F2803F',K=1,TK=1,now=0;const INK='#18211F',COAL='#141416',CELL=440;
let sheet=null,HOME=[800,540,430],EDGE=-30;
// The thread comes in from the left, wanders, and ends where Fen's outline begins.
const STRING=(a,b)=>{const x=k=>EDGE+(a-EDGE)*k;return`M${EDGE} ${b+90}C${x(.12)} ${b-40} ${x(.27)} ${b+165} ${x(.45)} ${b+95}S${x(.78)} ${b-30} ${a-46} ${b+14}Q${a-14} ${b+30} ${a} ${b}`};
const cl=v=>Math.max(0,Math.min(1,v)),P=(t,a,d)=>cl((t-a)/d),lerp=(a,b,k)=>a+(b-a)*k;
const io=k=>k<.5?16*k**5:1-(-2*k+2)**5/2,ic=k=>k<.5?4*k*k*k:1-(-2*k+2)**3/2,eo=k=>1-(1-cl(k))**4,ex=k=>(1-2**(-6.5*k))/(1-2**-6.5);
const pop=k=>{k=cl(k);return 1+2.2*(k-1)**3+1.2*(k-1)**2};
const hex=h=>[1,3,5].map(i=>parseInt(h.slice(i,i+2),16)),col=(a,b,k)=>{a=hex(a);b=hex(b);return'#'+a.map((v,i)=>Math.round(lerp(v,b[i],cl(k))).toString(16).padStart(2,'0')).join('')};
const mixR=(a,b,k)=>a.map((v,i)=>lerp(v,b[i],k)),rnd=n=>{const x=Math.sin(n*127.1+31.7)*43758.5453;return x-Math.floor(x)};
const font=(s,w=500,f='Inter')=>{c.font=`${w} ${s}px ${f}`;c.letterSpacing=(s>60?-.028:-.012)*s+'px'};
const W=(s,size,w)=>{font(size,w);return c.measureText(s).width};
function txt(s,x,y,size,w=500,color=INK,al='left'){font(size,w);c.fillStyle=color;c.textAlign=al;c.textBaseline='alphabetic';c.fillText(s,x,y);c.textAlign='left'}
function rr(x,y,w,h,r,fill,stroke,lw){if(w<=0||h<=0)return;c.beginPath();c.roundRect(x,y,w,h,Math.max(0,Math.min(r,w/2,h/2)));if(fill){c.fillStyle=fill;c.fill()}if(stroke){c.strokeStyle=stroke;c.lineWidth=lw;c.stroke()}}
const shade=(blur,y,a)=>{c.shadowColor=`rgba(16,32,28,${a*c.globalAlpha})`;c.shadowBlur=blur*K;c.shadowOffsetY=y*K;c.shadowOffsetX=0},flat=()=>{c.shadowColor='transparent';c.shadowBlur=c.shadowOffsetY=c.shadowOffsetX=0};
const inn=f=>{c.save();f();c.restore()},alpha=(a,f)=>{if(a<=.003)return;c.save();c.globalAlpha*=cl(a);f();c.restore()};
const about=(x,y,sx,sy=sx,rot=0)=>{c.translate(x,y);c.rotate(rot);c.scale(sx,sy);c.translate(-x,-y)};

const MILK='#F4EEE2',WOOD='#C79A63',NIB='#2B2C33',sm=v=>{v=cl(v);return v*v*(3-2*v)};
const sip=t=>{const p=t%6.5;return p<3.6?0:p<4.3?sm((p-3.6)/.7):p<5.4?1:p<6?sm((6-p)/.6):0};
const flight=t=>{const p=t%11,w=p<7?1:p<7.8?1-sm((p-7)/.8):p<10.2?0:sm((p-10.2)/.8),x=Math.sin(t*1.1)*38,y=-20+Math.sin(t*1.9)*20;return[4+(x-4)*w,-23+(y+23)*w,w==0]};
const stroke=(col,w,f)=>{c.strokeStyle=col;c.lineWidth=w;c.lineCap='round';c.lineJoin='round';c.beginPath();f();c.stroke()},dot=(x,y,r,col)=>{c.beginPath();c.ellipse(x,y,Math.max(0,r),Math.max(0,r),0,0,7);c.fillStyle=col;c.fill()};
// A ball of yarn, round enough to fill the screen: threads run round it in bands that cross.
function yarnBall(x,y,r,turn,col){inn(()=>{c.beginPath();c.arc(x,y,r,0,7);c.clip();const g=c.createRadialGradient(x-r*.3,y-r*.35,r*.1,x,y,r*1.05);g.addColorStop(0,'#F68E50');g.addColorStop(1,'#D9682A');c.fillStyle=col=='#F2803F'?g:col;c.fillRect(x-r,y-r,2*r,2*r);
  const dark=col=='#F2803F'?'#C9571C':'#00000030',mid=col=='#F2803F'?'#F2803F':col,lit=col=='#F2803F'?'#FFAC7C':'#ffffff70';
  const bands=[[.35,.5,-9,9],[-1.0,-.45,-4,4],[1.25,.3,-3,3],[2.2,.65,-2,3]],step=.155;
  bands.forEach(([spin,tip,a,b])=>{for(let i=a;i<=b;i++){const la=i*step,pts=[];for(let u=0;u<=40;u++){const lo=-Math.PI/2*1.15+u/40*Math.PI*1.15+turn*.0;let X=Math.cos(la)*Math.sin(lo),Y=Math.sin(la),Z=Math.cos(la)*Math.cos(lo);let y1=Y*Math.cos(tip)-Z*Math.sin(tip),z1=Y*Math.sin(tip)+Z*Math.cos(tip);const q=spin+turn;pts.push([X*Math.cos(q)-y1*Math.sin(q),X*Math.sin(q)+y1*Math.cos(q),z1])}
    const path=(dx,dy)=>()=>{let on=false;for(const[px,py,pz]of pts){if(pz<-.05){on=false;continue}const X=x+(px+dx)*r,Y=y+(py+dy)*r;on?c.lineTo(X,Y):c.moveTo(X,Y);on=true}};
    stroke(dark,r*.158,path(0,0));stroke(mid,r*.132,path(0,0));stroke(lit,r*.022,path(-.026,-.03))}});
  const e=c.createRadialGradient(x-r*.25,y-r*.3,r*.35,x,y,r);e.addColorStop(0,'rgba(120,40,0,0)');e.addColorStop(1,'rgba(120,40,0,.34)');c.fillStyle=e;c.fillRect(x-r,y-r,2*r,2*r)})}
const BALL=[29,36,8.5];
const strand=t=>k=>{const a=[8,28],b=[22,21+Math.sin(t*3)*2],d=[18,43],e=[BALL[0]-3,BALL[1]-6],q=1-k;return[0,1].map(i=>q**3*a[i]+3*q*q*k*b[i]+3*q*k*k*d[i]+k**3*e[i])};
function knit(t,rows,col,{ball=1,tools=1,line=1}={}){ // needles and scarf can leave before the ball does
  if(line>0)stroke(col,1.4,()=>{const f=strand(t);for(let i=0;i<=24;i++)c.lineTo(...f(i/24))});
  if(ball)yarnBall(BALL[0],BALL[1],BALL[2],t*.5,col);
  if(tools>0)inn(()=>{about(0,28,tools);const full=Math.floor(rows),part=rows-full;for(let i=0;i<=full;i++){const h=i==full?3.9*part:3.9;if(h>.05)rr(-9,27+i*3.4,18,h,1.2,i%3==2?MILK:col)}
    for(const e of[-1,1]){const w=Math.sin(t*7+(e>0?1.6:0))*2.6,x=e*19,y=21+w;stroke(WOOD,2.2,()=>{c.moveTo(-e*7,30-w*.4);c.lineTo(x,y)});dot(x,y,2.2,NIB)}})}
function pointer([x,y],a,s=1){alpha(a,()=>{c.translate(x,y);c.scale(2*s,2*s);c.beginPath();[[0,0],[0,18.5],[4.6,14.4],[7.6,21.6],[10.8,20.2],[7.8,13.2],[14,13.2]].forEach((p,i)=>i?c.lineTo(...p):c.moveTo(...p));c.closePath();c.fillStyle='#111';c.strokeStyle='#fff';c.lineWidth=1.5;c.lineJoin='round';shade(6,2,.3);c.stroke();flat();c.fill()})}
// ---- pieces ----
const svgPath=d=>{const p=document.createElementNS('http://www.w3.org/2000/svg','path');p.setAttribute('d',d);return p};
const samp=(d,n=140)=>{const p=svgPath(d),L=p.getTotalLength();return[...Array(n+1)].map((_,i)=>{const q=p.getPointAtLength(L*i/n);return[q.x,q.y]})};
const mixL=(a,b,k)=>a.map((p,i)=>[lerp(p[0],b[i][0],k),lerp(p[1],b[i][1],k)]);
const N=140;
// Resampled so the points are evenly spread, however the line bends.
const even=(p,n=N)=>{const L=[0];for(let i=1;i<p.length;i++)L.push(L[i-1]+Math.hypot(p[i][0]-p[i-1][0],p[i][1]-p[i-1][1]));let j=0;return[...Array(n+1)].map((_,i)=>{const w=L[L.length-1]*i/n;while(j<p.length-2&&L[j+1]<w)j++;const k=(w-L[j])/Math.max(1e-6,L[j+1]-L[j]);return mixR(p[j],p[j+1],cl(k))})};
const draw1=(p,k,w,col=O)=>{const m=cl(k)*(p.length-1),n=Math.floor(m);if(m<=0)return p[0];c.strokeStyle=col;c.lineWidth=w;c.lineCap=c.lineJoin='round';c.beginPath();for(let i=0;i<=n;i++)i?c.lineTo(...p[i]):c.moveTo(...p[i]);const tip=n<p.length-1?mixR(p[n],p[n+1],m-n):p[n];c.lineTo(...tip);c.stroke();return tip};
const at1=(p,k)=>{const m=cl(k)*(p.length-1),n=Math.min(p.length-2,Math.floor(m));return mixR(p[n],p[n+1],m-n)};
const BUB=[440,250,720,206],CAM=[320,264,960,590],MAP=[280,264,1040,590],QB=[540,296,560,408],MAIL=[300,264,1000,590],BAR=[316,522,608,20],DL=[270,300,700,330];
function bar(r,name){rr(r[0],r[1],r[2],58,0,'#F1F0EC');for(let i=0;i<3;i++){c.beginPath();c.arc(r[0]+35+i*30,r[1]+29,9,0,7);c.fillStyle='#D5D9D6';c.fill()}txt(name,r[0]+r[2]/2,r[1]+37,22,650,'#5b5f5d','center')}
let tz=1; // tags shrink away together
function tag(s,x,y,t,a,color='#fff'){if(t<a||tz<.03)return;const k=pop(P(t,a,.38));alpha(P(t,a,.1),()=>inn(()=>{about(x,y,(.6+.4*k)*tz*TK);const w=W(s,30,650)+48;shade(16,6,.2);rr(x-w/2,y-29,w,58,18,COAL);flat();txt(s,x,y+11,30,650,color,'center')}))}

// ---- the line ----
let OUT=null; // Fen's own outline, traced from its picture
function outline(){if(OUT)return OUT;if(!sheet)return null;
  const n=600,v=document.createElement('canvas');v.width=v.height=n;const g=v.getContext('2d');g.drawImage(sheet,2*CELL,2*CELL,CELL,CELL,0,0,n,n);const D=g.getImageData(0,0,n,n).data,P2=[],[x,y,s]=HOME,M=720,cx=n*.5,cy=n*.56,start=Math.PI*.93;
  for(let i=0;i<=M;i++){const a=start+i/M*2*Math.PI;let r=n*.62;for(;r>10;r--){const X=Math.round(cx+Math.cos(a)*r),Y=Math.round(cy+Math.sin(a)*r);if(X>=0&&Y>=0&&X<n&&Y<n&&D[(Y*n+X)*4+3]>120)break}P2.push([x+(cx+Math.cos(a)*r-n/2)/n*s,y+(cy+Math.sin(a)*r-n/2)/n*s])}
  return OUT=even(P2,420)}
let WAN=null;const wander=()=>{const o=outline();if(!o)return null;const[a,b]=o[0];return WAN||(WAN=even(samp(STRING(a,b),400),N))};
const ROUTE=even([[450,422],[450,746],[1110,746]],N),TAIL=samp('M-20 770C140 700 250 840 380 780S500 640 548 600',N),FAR=samp('M-20 392C160 330 320 330 520 374S700 396 800 396S1000 372 1120 344S1440 350 1640 404',N);
const wave=t=>[...Array(N+1)].map((_,i)=>{const v=i/N,amp=P(t,B.talk+.45,.3)*(1-P(t,B.cam-.55,.35));return[476+v*560,414+amp*25*Math.sin(Math.PI*v)*Math.sin(v*46-now*15)*(.62+.38*Math.sin(v*11+now*6))]});
const run=t=>{const k=P(t,B.go,B.there-B.go);return k<1?lerp(k,k*k*(3-2*k),.6):1};
const bolt=t=>{const x=BAR[0]+BAR[2]*done(t),F=[1200,560,310],u=F[2]/64,e=[F[0]+BALL[0]*u-20,F[1]+BALL[1]*u-22],n=N;return[...Array(n+1)].map((_,i)=>{const k=i/n,q=1-k,a=[x,532],b=[Math.max(x+90,1010),532+Math.sin(now*2.2)*5],d=[e[0]-190,e[1]+70+Math.sin(now*1.7)*8];return[0,1].map(j=>q**3*a[j]+3*q*q*k*b[j]+3*q*k*k*d[j]+k**3*e[j])})};
const done=t=>{const k=P(t,B.load+.95,B.ding-B.load-.95);return .04+.96*(.55*k+.45*k*k*(3-2*k))};
function line(t){
  const w=wander();if(!w)return;
  if(t<B.meet+.5){const k=P(t,-.14,2.17),e=lerp(k,k*k*(3-2*k),.55),lw=t<1?13:13,all=[...w,...outline().slice(1)],L=even(all,900),fade=P(t,B.meet+.05,.35),nw=N/all.length;
    if(t<B.meet)  {const tip=draw1(L,e,12);inn(()=>{c.beginPath();c.arc(...tip,16+3*Math.sin(t*14),0,7);c.fillStyle=O;c.fill()})}
    else{alpha(1-fade,()=>draw1(outline(),1,12));draw1(w,1,lerp(12,11,fade))}return}
  if(t<B.cam+.25){const k=io(P(t,B.talk-.25,.8));alpha(1-P(t,B.cam,.2),()=>draw1(mixL(w,wave(t),k),1,lerp(11,5.5,k)));return}
  if(t>=B.go&&t<B.q){draw1(ROUTE,run(t),12);if(run(t)>.985){const a=P(t,B.there-.05,.22);stroke(O,12,()=>{c.moveTo(1110-26*a,746-24*a);c.lineTo(1112,746);c.lineTo(1110-26*a,746+24*a)})}return}
  if(t>=B.q&&t<B.mail+.75){const k=io(P(t,B.q,.75)),m=io(P(t,B.mail+.05,.62)),[x,y]=[466,428],car=[...Array(N+1)].map((_,i)=>[x+3,y+34-34*i/N]);draw1(m>0?mixL(TAIL,car,m):mixL(ROUTE,TAIL,k),1,m>0?lerp(11,5,m):lerp(12,11,k));return}
  if(t>=B.load+.9){const k=io(P(t,B.end,.95)),i=eo(P(t,B.load+.9,.5));draw1(k>0?mixL(bolt(B.end),FAR.map(([x,y],j)=>[x,y+Math.sin(j*.09+t*2.1)*4*k]),k):bolt(t),i,lerp(7,10,k))}}

// ---- what's in the window ----
const SAID=['Maya’s on the left, Dev’s on the right.','Add our names.'];
function bubble(t){let n=0;SAID.forEach((l,j)=>{font(35,560);let x=476;l.split(' ').forEach(s=>{const e=eo(P(t,B.talk+.45+n*.155+j*.12,.3)),w=(font(35,560),c.measureText(s+' ').width);alpha(e,()=>txt(s,x,312+j*46+(1-e)*8,35,560,'#fff'));x+=w;n++})});c.beginPath();c.arc(1104,414,26,0,7);c.fillStyle='rgba(255,255,255,.15)';c.fill();rr(1095,405,18,18,4,'#fff')}
function person(x,skin,hair,top,long,t,seen,ph){const f=d=>new Path2D(d),up=eo(P(t,seen,.3)),br=Math.sin(now*1.9+ph);inn(()=>{c.translate(x,CAM[1]+62+br*2);c.scale(1.02,1.02);const F=(d,col)=>{c.fillStyle=col;c.fill(f(d))};
  F('M-118 560C-118 392-64 368 0 368S118 392 118 560Z',top);rr(-24,318,48,68,22,skin);inn(()=>{c.rotate((br*.6-up*1.2*Math.cos(ph))*.012);if(long)F('M-76 352C-98 170-40 160 0 160S98 170 76 352Z',hair);c.beginPath();c.ellipse(0,262,62,74,0,0,7);c.fillStyle=skin;c.fill();
  F(long?'M-64 262C-66 196-20 206 4 204S66 214 64 262C74 170 34 168 0 168S-74 170-64 262Z':'M-66 250C-74 172-30 164 4 166S76 180 66 250C58 214 34 214 2 214S-58 216-66 250Z',hair);
  const bl=Math.abs((now+ph)%2.6-1.3),o=bl<.09?bl/.09:1;for(const e of[-22,22]){c.beginPath();c.ellipse(e,264-9*up,5.5,Math.max(.6,5.5*o),0,0,7);c.fillStyle='#2a2320';c.fill()}
  stroke('#2a2320',4,()=>{const s=lerp(14,22,up),d=lerp(8,22,up);c.moveTo(-s,294);c.quadraticCurveTo(0,294+d,s,294)})})})}
function camera(t){const[x,y,w,h]=CAM;rr(x,y+58,w,h-58,0,'#D9CDB6');rr(x+90,y+110,170,210,8,'#C7D6DC');rr(x+720,y+100,180,130,8,'#B98F6C');person(x+330,'#C98F68','#2b211e','#3F665E',1,t,B.n1,0);person(x+620,'#A86F4B','#1f1a19','#C8654A',0,t,B.n2,1.3);bar(CAM,'Camera');tag('Maya',x+330,424,t,B.n1);tag('Dev',x+620,424,t,B.n2)}
const RING=(x,y,a,b)=>[...Array(N+1)].map((_,i)=>{const q=i/N*2*Math.PI-Math.PI*.9;return[x+Math.cos(q)*a,y+Math.sin(q)*b]}),R1=RING(600,520,204,50),R2=RING(606,756,212,50),RED='#F0574A',GRN='#5BD08D';
function sums(t){const[x,y,w,h]=CAM;rr(x,y+58,w,h-58,0,'#FFFEFA');['7 × 8 = 56','12 + 19 = 32','81 ÷ 9 = 9','45 − 17 = 38'].forEach((s,i)=>{c.fillStyle='#DCE6EA';c.fillRect(x,y+182+i*118,w,3);c.font='58px Noteworthy';c.letterSpacing='0px';c.fillStyle='#26302e';c.textAlign='left';c.fillText(s,430,421+i*118)});bar(CAM,'Homework');
  draw1(R1,io(P(t,B.r1,.55)),8,RED);if(t<B.map)draw1(R2,io(P(t,B.r2,.55)),8,RED);tag('✓',846,402,t,B.c1,GRN);tag('Add 9 + 2 first',970,520,t,B.h1);tag('✓',846,638,t,B.c2,GRN);tag('Did you borrow a ten?',1024,756,t,B.h2)}
function spot(x,y,s,k=1){if(k<=0)return;c.beginPath();c.arc(x,y,15*pop(k),0,7);c.fillStyle='#3F665E';c.fill();alpha(k,()=>txt(s,x+24,y+48,29,680,INK))}
function map(t){const[x,y,w,h]=MAP;rr(x,y+58,w,h-58,0,'#E4EADF');c.fillStyle='#fff';for(const X of[450,780,1110])c.fillRect(X-19,y+58,38,h);for(const Y of[422,584,746])c.fillRect(x,Y-19,w,38);const k=pop(P(t,B.map+.75,.4));if(t>B.map+.75)inn(()=>{about(780,503,1,k);rr(761,444,38,120,0,RED)});alpha(P(t,B.map+.85,.25),()=>txt('Closed',814,512,25,680,'#c23a2f'));
  spot(450,422,'Home',P(t,B.map+.62,.3));spot(780,746,'Bakery',P(t,B.map+.8,.35));spot(1110,746,'Station',P(t,B.map+.92,.35));bar(MAP,'Map')}
const OPT=['Sam from work','Sam Patel','Somebody else'],or=i=>[QB[0]+30,QB[1]+100+i*96,QB[2]-60,82];
function question(t){txt('Who is the email for?',QB[0]+36,QB[1]+66,39,680,'#fff');OPT.forEach((s,i)=>{const k=eo(P(t,B.q+.5+i*.09,.4)),r=or(i),on=i==1?P(t,B.pick,.14):0;alpha(k,()=>inn(()=>{c.translate(0,(1-k)*22);const d=i==1?P(t,B.pick,.08)-P(t,B.pick+.08,.16):0;about(r[0]+r[2]/2,r[1]+41,1-.04*d);if(i!=1||t<B.mail)rr(...r,22,on?col('#3a3a3c',O,on):'rgba(255,255,255,.13)');if(i!=1||t<B.mail)txt(s,r[0]+28,r[1]+52,31,600,on>.5?'#1d0f06':'#fff')}))})}
const SUB='Friday lunch',BODY='Hi Sam,\nLunch on Friday at one?\nThe bakery by the station.',DS=.4,DB=1.25,TB=B.type+DS+.12;
const typed=(s,t,a,d)=>Math.floor(P(t,a,d)*s.length+1e-6);
function mail(t){const[x,y,w]=MAIL;bar(MAIL,'New message');txt('To',x+46,389,29,450,'#7b8683');txt('Subject',x+46,456,29,450,'#7b8683');c.fillStyle='#E6E8E4';c.fillRect(x+46,410,w-92,2);c.fillRect(x+46,476,w-92,2);
  const n=typed(SUB,t,B.type,DS);txt(SUB.slice(0,n),x+168,456,29,600);const m=typed(BODY,t,TB,DB),L=BODY.slice(0,m).split('\n');L.forEach((s,i)=>txt(s,x+46,534+i*48,31,450));
  if(t>B.mail+.72){const inB=t>=TB-.03,i=L.length-1,X=inB?x+46+W(L[i],31,450):x+168+W(SUB.slice(0,n),29,600),Y=inB?534+i*48:456;alpha(t<B.type||m==BODY.length?.5+.5*Math.cos(now*7):1,()=>rr(X+3,Y-29,5,38,2.5,O))}}
function chip(t){if(t<B.mail||t>B.load+.12)return;const k=io(P(t,B.mail,.65)),w=W('Sam Patel',lerp(31,28,k),600)+44,to=[MAIL[0]+96,355,w,48],r=mixR(or(1),to,k);alpha(1-P(t,B.load,.1),()=>{rr(...r,lerp(22,24,k),col(O,'#FBDCC8',k));txt('Sam Patel',lerp(r[0]+28,r[0]+22,k),lerp(r[1]+52,r[1]+34,k),lerp(31,28,k),600,'#1d0f06')})}
function main(t){if(t<B.bub||t>B.end+.7)return;
  const S=[[BUB,44,COAL],[CAM,22,'#D9CDB6'],[MAP,22,'#E4EADF'],[QB,44,COAL],[MAIL,22,'#FFFFFF'],[BAR,10,'#DDE3DD']],T=[0,B.cam,B.map,B.q,B.mail,B.load],D=[1,.7,.7,.7,.65,.62];let i=0;T.forEach((a,j)=>{if(t>=a)i=j});
  const k=i?io(P(t,T[i],D[i])):1,p=S[Math.max(0,i-1)],q=S[i],from=i==2?'#FFFEFA':p[2],r=mixR(p[0],q[0],k),rad=lerp(p[1],q[1],k),fill=i?col(from,q[2],ic(P(t,T[i],.4))):q[2],leave=1-ic(P(t,B.end,.4));
  if(t>=B.load+.3){const g=eo(P(t,B.load+.3,.6)),d=mixR(BAR,DL,g);alpha(P(t,B.load+.3,.1),()=>inn(()=>{about(620,465,.7+.3*leave,leave);shade(60,22,.3);rr(...d,lerp(10,22,g),'#fff');flat();c.beginPath();c.roundRect(...d,lerp(10,22,g));c.clip();alpha(P(t,B.load+.5,.3),()=>{bar(DL,'Downloads');txt('holiday-video.mov',316,434,33,680);const ok=t>=B.ding;txt(ok?'Done':'Almost there',316,484,26,ok?650:450,ok?'#2C8F5C':'#6B7774')})}))}
  inn(()=>{if(t>B.load)about(620,465,.7+.3*leave,leave);if(!i){const o=pop(P(t,B.bub,.4));about(800,440,.4+.6*o);c.globalAlpha=P(t,B.bub,.15)}
    const fk=t>=B.hw&&t<B.map?io(P(t,B.hw,.8)):0,cs=Math.cos(Math.PI*fk),back=cs<0;if(fk>0&&fk<1){const m=CAM[0]+CAM[2]/2,n=CAM[1]+CAM[3]/2;about(m,n,Math.max(.012,Math.abs(cs)),1+.07*Math.sin(Math.PI*fk))}
    if(i<5||k<.98)inn(()=>{shade(i?70:30,i?26:10,(i?.34:.3)*(i==5?1-k:1));rr(...r,rad,fill)});else rr(...BAR,10,'#E3E7E3');
    c.save();c.beginPath();c.roundRect(...r,Math.min(rad,r[2]/2));c.clip();
    if(t<B.cam+.2)alpha(1-P(t,B.cam,.16),()=>bubble(t));
    const fit=(R,a,b,f)=>{const e=ic(P(t,a+.22,.4)),z=1-P(t,b,.16);if(t>=a+.2&&t<b+.18)alpha(e*z,()=>{about(R[0]+R[2]/2,R[1]+R[3]/2,lerp(.94,1,eo(P(t,a+.22,.6))));f(t)})};
    if(t<B.hw+.8&&!back)fit(CAM,B.cam,99,camera);if(back||(t>=B.hw+.8&&t<B.map+.2)){tz=1-ic(P(t,B.map-.02,.2));alpha(1-P(t,B.map,.16),()=>sums(t));tz=1};
    fit(MAP,B.map,B.q,map);fit(QB,B.q-.1,B.mail,question);fit(MAIL,B.mail,B.load,mail);
    if(t>=B.load+.6)rr(BAR[0],BAR[1],Math.max(20,BAR[2]*done(t)),20,10,t>B.ding?col(O,'#3FB871',P(t,B.ding,.2)*0):O);
    c.restore()});
  if(t>=B.map&&t<B.map+.75){const k2=io(P(t,B.map,.72)),b=RING(lerp(606,450,k2),lerp(756,422,k2)-Math.sin(Math.PI*k2)*70,lerp(212,11,ic(k2)),lerp(50,11,ic(k2)));draw1(b,1,8,col(RED,'#3F665E',k2))}
  if(t>=B.turn&&t<B.q+.2){tz=1-ic(P(t,B.q-.02,.2));tag('Turn left',566,690,t,B.turn);tag('Stop here',800,690,t,B.stop);tz=1}}
function ask(t){if(t<B.ask||t>B.load+.1)return;const o=pop(P(t,B.ask,.42)),z=1-ic(P(t,B.allow+.14,.2)),d=P(t,B.allow,.08)-P(t,B.allow+.08,.12),X=740,Y=626;alpha(P(t,B.ask,.12)*z,()=>{about(X+520,Y+90,(.45+.55*o)*(.85+.15*z));shade(34,12,.35);rr(X,Y,520,186,40,COAL,'rgba(255,255,255,.16)',2);flat();txt('Click “Send”?',X+30,Y+58,31,680,'#fff');rr(X+26,Y+94,227,64,32,'rgba(255,255,255,.13)');txt('Don’t',X+139,Y+135,27,650,'#fff','center');about(X+381,Y+126,1-.07*d);rr(X+267,Y+94,227,64,32,'#fff');txt('Allow',X+381,Y+135,27,650,COAL,'center')})}
const bez=(a,b,d,k)=>[0,1].map(i=>(1-k)**2*a[i]+2*k*(1-k)*b[i]+k*k*d[i]);
function hand(t){const go=(a,b,A,M,Z,to)=>{if(t<a||t>to)return;const m=bez(A,M,Z,eo(P(t,a,b-a-.08))),d=P(t,b,.08)-P(t,b+.08,.12);pointer(m,P(t,a,.2)*(1-P(t,to-.25,.25)),1-.1*d);const k=P(t,b+.03,.55);if(k>0&&k<1)alpha(.9*(1-k),()=>{c.beginPath();c.arc(Z[0],Z[1],34+90*eo(k),0,7);c.strokeStyle='#fff';c.lineWidth=lerp(8,1,k);c.stroke()})};
  go(B.pick-.75,B.pick,[1230,870],[1090,760],[985,540],B.mail+.3);go(B.allow-.75,B.allow,[1260,890],[1190,830],[1140,760],B.load+.12)}

// ---- Fen ----
const POS=[[0,0,0,1,.1],[B.talk-.1,800,650,330,.5],[B.cam,1375,690,250,.7],[B.n1-.42,792,446,150,.42,90],[B.n2-.42,1094,440,150,.42,80],[B.n2+.55,1390,680,245,.6,60],[B.c1-.42,900,462,130,.42,70],[B.h2+.3,1400,610,235,.5,50],[B.go-.55,450,350,160,.5,70],[B.q-.05,1262,640,290,.7,40],[B.mail,1400,670,250,.65,30],[B.load,1200,560,310,.7,30],[B.end,800,280,246,.95,60]];
// While it draws, Fen is wherever the pen is.
const PEN=[[B.c1,846,402],[B.r1,...R1[0]],[B.h1,970,520],[B.c2,846,638],[B.r2,...R2[0]],[B.h2,1024,756]];
function pen(t){if(t<B.c1||t>B.h2+.3)return null;let i=0;PEN.forEach((p,j)=>{if(t>=p[0])i=j});const ring=i==1?R1:i==4?R2:null,at=j=>PEN[j].slice(1);let p=ring?at1(ring,io(P(t,PEN[i][0],.55))):at(i);const n=PEN[i+1];if(n){const a=ring?PEN[i][0]+.55:PEN[i][0]+.06,k=io(P(t,Math.min(a,n[0]-.12),Math.max(.12,n[0]-a)));p=mixR(p,at(i+1),k)}return[p[0]+54,p[1]+60]}
const LOOK=[[0,{}],[B.meet+.35,{joy:1,gy:-.1}],[B.meet+1.5,{open:1.08}],[B.talk-.08,{open:1.3,gy:-.3}],[B.talk+.3,{open:1.14,gx:.05,gy:-.55}],[B.cam,{open:1.05,gx:-.7,gy:-.1}],[B.n1-.1,{open:.92,gx:-.8,gy:-.1,brow:.5}],[B.n2+.45,{joy:1,gx:-.3}],[B.hw+.1,{open:1.12,gx:-.7,gy:-.1}],[B.c1-.1,{open:.92,gx:-.7,gy:-.4,brow:.55}],[B.h2+.35,{joy:1,gx:-.3}],[B.map+.1,{open:1.08,gx:-.8,gy:-.2}],[B.go-.1,{open:.95,gx:.0,gy:.8,brow:.5}],[B.turn-.05,{open:.95,gx:.9,gy:.1,brow:.5}],[B.there,{joy:1}],[B.q+.1,{open:1.14,gx:-.6,gy:-.5,brow:-.5}],[B.pick+.1,{joy:1,gx:-.4}],[B.mail+.4,{open:.92,gx:-.85,gy:-.1,brow:.55}],[B.ask-.05,{open:1.14,gx:-.6,gy:.3,brow:-.8}],[B.allow+.1,{joy:1,gx:-.3}],[B.load+.7,{open:.88,gy:1,gx:-.25}],[27.0,{open:1,gx:-.9,gy:-.1}],[27.6,{open:.88,gy:1,gx:-.25}],[B.ding,{joy:1,gy:-.2}],[B.end+1.2,{open:1.05}],[B.end+2.1,{joy:1}],[B.end+3.4,{open:1.02}]];
const HOP=[[B.talk-.05,24],[B.there+.02,46],[B.pick+.12,30],[B.allow+.12,34],[B.ding,44]];
const base={open:1,gx:-.25,gy:0,joy:0,brow:0,asleep:0};
function fen(t){let i=0;POS.forEach((p,j)=>{if(t>=p[0])i=j});let x,y,s,rot=0,sx=1,sy=1,lift=0;const where=(t,i)=>{const p=i?POS[i-1]:POS[0],q=POS[i],k=i?io(P(t,q[0],q[4])):1;let a=p.slice(1,4);if(i==7){const e=pen(B.h2+.29);a=[...e,130]}if(i==9)a=[1110,674,160];return[lerp(a[0],q[1],k),lerp(a[1],q[2],k),Math.exp(lerp(Math.log(a[2]),Math.log(q[3]),k)),k,q[1]-a[0]]};
  let k,dx;[x,y,s,k,dx]=where(t,i);lift+=Math.sin(Math.PI*k)*(POS[i][5]||0)*.8;rot+=Math.max(-.3,Math.min(.3,dx/900))*Math.sin(Math.PI*k)*.7;
  if(k<1&&i){const u=P(t,POS[i][0],POS[i][4]);if(u<.2)sy*=1-.1*Math.sin(Math.PI*u/.2)}
  const pn=pen(t);if(pn){const n=pen(Math.min(t+.03,B.h2+.29));x=pn[0];y=pn[1];s=130;rot=Math.max(-.35,Math.min(.35,(n[0]-pn[0])*.02))}
  if(t>=B.go&&t<B.q-.05){const p=at1(ROUTE,run(t)),n=at1(ROUTE,run(t+.03)),v=cl(Math.hypot(n[0]-p[0],n[1]-p[1])/14),st=Math.abs(Math.sin((t-B.go)*13));x=p[0];y=p[1]-72;s=160;lift+=st*20*v;rot=(n[0]-p[0])*.011+.05*Math.sin((t-B.go)*13)*v;sy*=1+.06*(st-.5)*v}
  const squash=a=>{const p=P(t,a,.09)-P(t,a+.09,.26);if(p>0){sy*=1-.2*p;sx*=1+.15*p}};for(const a of[B.n1,B.n2,B.c1,B.h1,B.c2,B.h2])squash(a);
  const tap=(a,d,n)=>{if(t<a||t>a+d)return;const u=(t-a)/d*n,f=u%1,p=Math.max(0,1-Math.abs(f-.35)/.35);sy*=1-.13*p;sx*=1+.09*p;rot+=(Math.floor(u)%2?1:-1)*.07*p};tap(B.type,DS,6);tap(TB,DB,17);
  if(t<B.meet+.9){const u=P(t,B.meet,.8);const w=Math.exp(-u*5)*Math.cos(u*15);sy*=1-.14*w*(t>=B.meet);sx*=1+.1*w*(t>=B.meet)}
  for(const[a,h]of HOP){const u=(t-a)/.62;if(u<=0||u>=1.5)continue;if(u<.18){const q=u/.18;sy*=1-.15*q;sx*=1+.12*q}else if(u<.8){const q=(u-.18)/.62;lift+=h*(s/300)*4*q*(1-q);sy*=1+.08*Math.sin(Math.PI*q)-.15*(1-Math.min(1,q*6));sx*=1-.05*Math.sin(Math.PI*q)+.12*(1-Math.min(1,q*6))}else{const q=(u-.8)/.7;sy*=1-.13*Math.sin(Math.PI*q)*(1-q)*1.6;sx*=1+.1*Math.sin(Math.PI*q)*(1-q)*1.6}}
  const calm=P(t,B.meet+.6,.8)*(pn||(t>B.go-.6&&t<B.q)?0:1);y+=Math.sin(now*2.1)*s*.012*calm;rot+=Math.sin(now*1.25)*.025*calm;
  if(t>B.q&&t<B.pick+.2)rot+=-.15*eo(P(t,B.q+.6,.4))*(1-P(t,B.pick,.2));if(t>B.ask&&t<B.allow+.2)rot+=-.15*eo(P(t,B.ask,.35))*(1-P(t,B.allow,.2));
  const kn=P(t,B.load+.8,.4)*(1-P(t,B.ding,.2));rot+=.04*Math.sin(t*5.7)*kn;
  let j=0;LOOK.forEach((l,n)=>{if(t>=l[0])j=n});const A={...base,...(LOOK[j-1]||LOOK[0])[1]},Z={...base,...LOOK[j][1]},kk=ic(P(t,LOOK[j][0],.24)),p={};for(const n in base)p[n]=lerp(A[n],Z[n],kk);
  if(kn>0)p.gx+=.22*Math.sin(t*5.7)*kn;else if(t>B.meet+1)p.gx+=.07*Math.sin(t*1.7)*(t>B.meet+1.5);const bl=Math.abs(now%3.9-1.9);if(bl<.09)p.open*=bl/.09;p.sway=t<B.meet?0:Math.max(-1,Math.min(1,P(t,B.meet,1)*.35*Math.sin(t*2.3)+rot*2.5));
  return{x,y:y-lift,s,rot,sx,sy,p,lift}}
function letters(t,F){const go=(s,a,d,n=1)=>{for(let i=0;i<s.length;i+=n){const b=a+(i+1)/s.length*d,u=(t-b)/.34;if(u<0||u>1||s[i]==' '||s[i]=='\n')continue;const x=F.x-F.s*.1-u*95,y=F.y-F.s*.42-Math.sin(u*2.6)*48;alpha(Math.min(1,u*8)*(1-u**3),()=>txt(s[i],x,y,lerp(36,22,u),850,O,'center'))}};go(SUB,B.type,DS);go(BODY,TB,DB,2)}
function yarn(t,F){if(t<B.load+.75||t>B.end+.6)return;const u=F.s/64,k=pop(P(t,B.load+.75,.45)),out=ic(P(t,B.end-.05,.4));inn(()=>{c.translate(F.x,F.y+F.lift);c.scale(u*k,u*k);knit(t<B.ding?t:B.ding,1.2+4.6*done(t),O,{ball:0,tools:1-out,line:1-out>.9?1:0})});const q=1-ic(P(t,B.end,.55));if(q>0&&k>0)yarnBall(F.x+BALL[0]*u*k,F.y+F.lift+BALL[1]*u*k,Math.max(.1,BALL[2]*u*k*q),t*(t<B.end?1.6:4),O)}
// ---- faces: the nearest of the pictures the app's own renderer made ----
function face(x,y,s,p,shadow,rot,sx,sy){if(!sheet)return;
  const f=(v,n)=>Math.round((Math.max(-1,Math.min(1,v))+1)/2*n);let u=f(p.gx,6),v=f(p.gy,4);if(p.joy>.5)[u,v]=[2,5];else if(p.open<.35)[u,v]=[0,5];else if(p.open<.65)[u,v]=[1,5];
  if(shadow>0){const g=c.createRadialGradient(0,0,0,0,0,1);[[0,.40],[.6,.13],[1,0]].forEach(([o,a])=>g.addColorStop(o,`rgba(10,26,22,${a*shadow})`));c.save();c.translate(x,y+s*.445);c.scale(s*.4,s*.085);c.fillStyle=g;c.fillRect(-1,-1,2,2);c.restore()}
  c.save();c.translate(x,y+s*.4);c.rotate(rot);c.scale(sx,sy);c.drawImage(sheet,u*CELL,v*CELL,CELL,CELL,-s/2,-s*.9,s,s);c.restore()}

// ---- the marsh, by day and by night ----
const DAY={sky:['#F0EFE6','#C9D8CE'],hills:['#B5C9BE','#8FACA1','#638A80','#3F665E'],paper:'#F6F6F2'},NIGHT={sky:['#101716','#28403A'],hills:['#2B4740','#243D37','#1D322D','#162621'],paper:'#121917'};
const reeds=[[90,880,82,690],[130,880,150,720],[60,880,40,756],[1490,880,1510,680],[1530,880,1522,730],[1562,880,1580,750]];
function land(t,z){const N=night.matches?NIGHT:DAY,g=c.createLinearGradient(0,0,0,900);N.sky.forEach((h,i)=>g.addColorStop(i,h));c.fillStyle=g;c.fillRect(-2000,-3000,5600,6000);
  [[545,46,.0052,1.0,.4],[648,34,.0061,2.1,.6],[762,26,.0068,3.7,.8],[846,16,.0074,5.2,1]].forEach(([y,a,f,ph,d],i)=>{const h=N.hills[i];c.save();about(800,640,1+(z-1)*(.55+.45*d));c.fillStyle=h;c.beginPath();c.moveTo(-600,1600);for(let x=-600;x<=2200;x+=20){const q=x+(t*22+now*4)*d;c.lineTo(x,y+a*Math.sin(q*f+ph)+a*.45*Math.sin(q*f*2.3+ph*2))}c.lineTo(2200,1600);c.fill();
    if(d==1)reeds.forEach(([x,y,x2,y2],i)=>{const s=Math.sin(now*1.1+i)*7;stroke(h,5,()=>{c.moveTo(x,y);c.quadraticCurveTo(x+(i<3?6:3),(y+y2)/2,x2+s,y2)});if(i%3<2)rr(x2+s-6.5,y2-42,13,50,7,h)});c.restore()})}

// ---- fitting it to the window ----
let W_=0,H_=0,D_=1,S=1,OX=0,OY=0,RIGHT=1600,SHIFT=0,TOP=0;
function fit(){
  if(W_==cv.clientWidth&&H_==cv.clientHeight&&TOP==chapters[1].querySelector('.say').offsetHeight)return;
  const say=chapters[1].querySelector('.say');W_=cv.clientWidth;H_=cv.clientHeight;D_=Math.min(2,devicePixelRatio||1);cv.width=Math.round(W_*D_);cv.height=Math.round(H_*D_);
  const top=TOP=say.offsetHeight,room=H_-top-26,wide=W_>820;
  S=Math.min(room/612,W_/(wide?1330:1136));SHIFT=wide?Math.max(0,1515-W_/S/2-800):8;OX=W_/2-800*S;OY=top-258*S+Math.max(0,(room-612*S)*(wide?.3:.16));TK=S<.55?1.3:1;EDGE=-OX/S-40;
  const size=wide?Math.min(W_*.38,H_*.62):Math.min(W_*.72,H_*.4),X=wide?W_*.735:W_*.56,Y=wide?H_*.56:H_-size*.62;
  HOME=[(X-OX)/S,(Y-OY)/S,size/S];POS[0]=[0,...HOME,.1];OUT=WAN=null;stale=true}

// ---- one frame ----
let mouse=null,stale=true;
function draw(t){
  c.setTransform(D_,0,0,D_,0,0);c.globalAlpha=1;flat();const paper=(night.matches?NIGHT:DAY).paper;c.fillStyle=paper;c.fillRect(0,0,W_,H_);
  const hx=HOME[0]*S+OX,hy=HOME[1]*S+OY;
  if(t>=B.meet){const k=ex(P(t,B.meet,1.5));inn(()=>{if(k<1){c.beginPath();c.arc(hx,hy,Math.max(1,k*Math.hypot(W_,H_)),0,7);c.clip()}const z=Math.max(W_/1600,H_/900);c.translate((W_-1600*z)/2,H_-900*z);c.scale(z,z);land(t,1.12-.12*io(P(t,B.talk,.6)))})}
  // Wide windows move over a little when there isn't room for Fen beside them.
  const over=SHIFT*io(P(t,B.cam,.7));RIGHT=(W_-OX)/S+over;c.translate(OX-over*S,OY);c.scale(S,S);K=S*D_;
  const F=fen(t);{const edge=RIGHT-F.s*.45,k=P(F.x,edge,F.s*.3);if(k>0){F.x=edge;if(W_<=820)F.y=lerp(F.y,940,sm(k))}} // on a phone there's no room beside the window, so it stands below
  if(mouse&&t>B.meet+1.5&&t<B.talk-.1){F.p.gx=(mouse[0]-hx)/420;F.p.gy=(mouse[1]-hy)/340;F.p.joy=0}
  if(t>=B.meet&&t<B.talk)line(t);main(t);chip(t);if(t<B.meet||t>=B.talk)line(t);ask(t);
  if(t>=B.meet)alpha(P(t,B.meet,.16),()=>face(F.x,F.y,F.s,F.p,(1-.5*Math.min(1,F.lift/60))*P(t,B.meet+.1,.3)*(pen(t)||(t>B.n1-.4&&t<B.n2+.6)?.5:1),F.rot,F.sx,F.sy));
  yarn(t,F);letters(t,F);hand(t)}

// ---- scrolling chooses the scene ----
let t=calmly?REST[0]:0,last=0,scene=0,seen=true,running=false;
function choose(){const y=innerHeight*.5;let i=0;chapters.forEach((s,j)=>{if(s.getBoundingClientRect().top<y)i=j});if(i!=scene||stale){scene=i;chapters.forEach((s,j)=>s.classList.toggle('on',j==i))}}
function step(ms){if(!seen||document.hidden){running=false;return}
  const dt=Math.min(.05,(ms-last)/1000||0),aim=REST[scene];last=ms;now+=dt;
  if(calmly)t=aim;else if(Math.abs(aim-t)>9)t=aim-(aim>t?1.5:0);else if(t<aim){const far=aim-t-(scene?aim-REST[scene-1]:aim);t=Math.min(aim,t+dt*(t<B.meet?1.5:far>.2?3.2:1.12))}else if(t>aim)t=Math.max(aim,t-dt*5);
  if(stale||!calmly){draw(t);stale=false}requestAnimationFrame(step)}
function wake(){if(!running&&seen){running=true;last=performance.now();requestAnimationFrame(step)}}
const wear=(im,color)=>{sheet=im;O=color;OUT=WAN=null;stale=true;wake()};
addEventListener('scroll',()=>{const was=scene;choose();if(was!=scene)stale=true},{passive:true});addEventListener('resize',()=>{fit();choose()});night.addEventListener('change',()=>stale=true);
document.addEventListener('visibilitychange',wake);new IntersectionObserver(([e])=>{seen=e.isIntersecting;wake()}).observe(cv);
if(!calmly)addEventListener('pointermove',e=>{mouse=[e.clientX,e.clientY-cv.getBoundingClientRect().top]});
fit();choose();stale=true;if(document.fonts)document.fonts.ready.then(()=>{fit();stale=true});
window.Stage={wear,at:v=>{t=v;stale=true}};wake()})();
