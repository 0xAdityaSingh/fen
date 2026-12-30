// The app's own characters, drawn live. The shapes and light are the ones in Sources/Characters.swift, rewritten for the browser.
// Face.make(canvas) gives back null where that can't work, and the page then uses pictures.
window.Face=(()=>{'use strict';
const WHO={fen:[0,'0.115','0.8','0.84,0.245,0.070','0.93,0.87,0.78'],
bao:[2,'0.02','0.8','0.95,0.935,0.90','0.95,0.935,0.90'],
hoot:[3,'0.045','0.78','0.335,0.215,0.145','0.80,0.70,0.565'],
bruno:[4,'0.015','0.8','0.52,0.315,0.175','0.80,0.665,0.505'],
clover:[5,'0.27','0.89','0.955,0.90,0.875','0.955,0.90,0.875'],
onyx:[6,'0.055','0.785','0.120,0.125,0.150','0.06,0.06,0.075'],
lotl:[7,'-0.025','0.885','0.90,0.49,0.50','0.78,0.215,0.275'],
koa:[8,'0.0','0.9','0.375,0.435,0.515','0.745,0.745,0.755'],
pond:[9,'0.02','0.81','0.290,0.490,0.235','0.80,0.82,0.60']};
const SHAPES=`float ell(vec3 p,vec3 r){ float a=length(p/r),b=length(p/(r*r)); return a*(a-1.0)/b; }
float ell2(vec2 p,vec2 r){ float a=length(p/r),b=length(p/(r*r)); return a*(a-1.0)/max(b,1e-4); }
float rbox2(vec2 p,vec2 b,float r){ vec2 q=abs(p)-b+r; return length(max(q,0.0))+min(max(q.x,q.y),0.0)-r; }
float smin(float a,float b,float k){ float h=max(k-abs(a-b),0.0)/k; return min(a,b)-h*h*k*0.25; }
float smax(float a,float b,float k){ return -smin(-a,-b,k); }
float seg(vec2 p,vec2 a,vec2 b){ vec2 q=p-a,d=b-a; return length(q-d*clamp(dot(q,d)/dot(d,d),0.0,1.0)); }
mat2 rot(float a){ float c=cos(a),s=sin(a); return mat2(c,-s,s,c); }
float glassOf(vec2 p){
vec2 q=vec2(abs(p.x),p.y);
if(KIND==2){ vec2 e=rot(-0.42)*(q-vec2(0.245,-0.03)); return smin(ell2(e,vec2(0.185,0.235)),ell2(p-vec2(0,-0.03),vec2(0.17,0.085)),0.10); }
if(KIND==3) return smin(length(q-vec2(0.225,0.03))-0.262,1e3,0.01);
if(KIND==4) return rbox2(p-vec2(0,0.075),vec2(0.455,0.175),0.175);
if(KIND==5) return ell2(p-vec2(0,-0.05),vec2(0.435,0.285));
if(KIND==6) return smax(ell2(vec2(p.x,p.y+0.02-0.20*abs(p.x)+0.03),vec2(0.525,0.215)),-1e3,0.01);
if(KIND==7) return rbox2(p-vec2(0,0.0),vec2(0.525,0.205),0.205);
if(KIND==8) return smin(ell2(q-vec2(0.255,0.055),vec2(0.215,0.195)),ell2(p-vec2(0,0.10),vec2(0.16,0.075)),0.08);
if(KIND==9) return length(q-vec2(0.365,0.375))-0.185;
return smin(ell2(q-vec2(0.215,-0.05),vec2(0.25,0.215)),ell2(p-vec2(0,-0.13),vec2(0.23,0.15)),0.10);
}
vec2 map(vec3 p){
if(KIND>=2){ float side=p.x<0.0?-1.0:1.0,worry=max(-u_brow,0.0),low=u_asleep; vec3 a=vec3(abs(p.x),p.y,p.z); float s,extra=1e3;
if(KIND==2){ s=ell(p,vec3(0.71,0.575,0.56)); vec3 q=a-vec3(0.475,0.415-0.05*(worry+low),-0.05); float e=length(q*vec3(1,1,1.35))-0.205; s=smin(s,e,0.05); }
if(KIND==3){ s=ell(p,vec3(0.665,0.60,0.55)); vec3 q=a-vec3(0.385,0.375,0.03); q.xy=rot(-0.66+0.34*(worry+low)-u_sway*0.12*side)*q.xy; q.y-=0.085; s=smin(s,ell(q,vec3(0.125,0.255,0.105)),0.18); extra=ell(p-vec3(0,-0.175,0.535),vec3(0.050,0.078,0.065)); }
if(KIND==4){ s=ell(p,vec3(0.71,0.575,0.56)); vec3 q=a-vec3(0.47,0.415-0.05*(worry+low),-0.05); float e=length(q*vec3(1,1,1.35))-0.180; s=smin(s,e,0.07); s=smin(s,ell(p-vec3(0,-0.265,0.40),vec3(0.235,0.165,0.215)),0.10); extra=ell(p-vec3(0,-0.215,0.602),vec3(0.062,0.042,0.035)); }
if(KIND==5){ s=ell(p,vec3(0.660,0.560,0.555)); vec3 q=a-vec3(0.235,0.30,-0.05); q.xy=rot(-0.16-0.55*(worry*0.8+low)-u_sway*0.13*side)*q.xy; q.y-=0.37; q.x*=1.0+0.22*q.y; float e=ell(q,vec3(0.168,0.465,0.125)); s=smin(s,e,0.17); }
if(KIND==6){ s=ell(p,vec3(0.69,0.545,0.55)); vec3 q=a-vec3(0.385,0.33,-0.02); q.xy=rot(-0.16-0.45*(worry+low*0.8)+max(u_brow,0.0)*0.1-u_sway*0.12*side)*q.xy; float h=clamp((q.y+0.12)/0.50,0.0,1.0); float wide=mix(0.275,0.030,h*h*0.35+h*0.65); float e=(length(vec2(q.x,q.z*1.65))-wide)*0.78; e=smax(e,q.y-0.345,0.07); e=smax(e,-q.y-0.3,0.05); s=smin(s,e,0.16); }
if(KIND==7){ s=ell(p,vec3(0.72,0.520,0.53)); for(int i=0;i<3;i++){ float t=float(i)-1.0; float an=0.52-t*0.52-0.40*(worry+low)+u_sway*0.16*side; vec2 b0=vec2(0.57-abs(t)*0.05,0.11-t*0.185); vec3 q=vec3(a.xy-b0,p.z+0.06); q.xy=rot(an)*q.xy; q.x-=0.150; q.y-=0.8*q.x*q.x-0.010; s=smin(s,ell(q,vec3(0.225-abs(t)*0.012,0.082,0.075)),0.085); } }
if(KIND==8){ s=ell(p,vec3(0.635,0.555,0.545)); vec3 q=a-vec3(0.605,0.265-0.05*(worry+low),-0.06); float e=length(q*vec3(1.0,1.04,1.55))-0.292; s=smin(s,e,0.09); extra=ell(p-vec3(0,-0.095,0.545),vec3(0.088,0.140,0.065)); }
if(KIND==9){ s=ell(p-vec3(0,-0.10,0),vec3(0.75,0.455,0.53)); s=smin(s,length(a-vec3(0.365,0.335-0.03*low,0.13))-0.268,0.13); }
float g=glassOf(p.xy),front=sst(-0.05,0.12,p.z); if(KIND==9) front*=sst(0.10,0.20,p.z);
float in_=(1.0-sst(-0.012,0.004,g))*front; s+=0.012*in_;
return extra<s?vec2(extra,4.0):vec2(s,in_>0.5?1.0:0.0); }
{
float side=p.x<0.0?-1.0:1.0; vec3 a=vec3(abs(p.x),p.y,p.z);
float s=ell(p,vec3(0.68,0.53,0.54));
float lean=0.42-u_sway*0.15*side-max(-u_brow,0.0)*0.52-u_asleep*0.46+max(u_brow,0.0)*0.12;
vec3 q=a-vec3(0.463,0.298,-0.04); q.xy=rot(lean)*q.xy; q.y-=0.155;
float ear=ell(q,vec3(0.175,0.34,0.11));
s=smin(s,ear,0.20);
float g=glassOf(p.xy),front=sst(-0.05,0.12,p.z),in_=(1.0-sst(-0.012,0.004,g))*front;
s+=0.012*in_;
return vec2(s,in_>0.5?1.0:0.0);
}
}
vec3 nor(vec3 p){ vec2 e=vec2(0.0014,-0.0014); return normalize(e.xyy*map(p+e.xyy).x+e.yyx*map(p+e.yyx).x+e.yxy*map(p+e.yxy).x+e.xxx*map(p+e.xxx).x); }
float occl(vec3 p,vec3 n){ float o=0.0,s=1.0; for(int i=1;i<=4;i++){ float h=0.03*float(i*i)*0.55+0.012; o+=(h-map(p+n*h).x)*s; s*=0.66; } return clamp(1.0-1.9*o,0.0,1.0); }
float shade(vec3 p,vec3 l){ float r=1.0,t=0.04; for(int i=0;i<26;i++){ float h=map(p+l*t).x; r=min(r,7.0*h/t); t+=clamp(h,0.04,0.16); if(r<0.01||t>1.5) break; } return clamp(r,0.0,1.0); }
float arc(vec2 p,float w,float up,float th){ p.y*=up; float R=w*0.95; vec2 q=p+vec2(0,R*0.62); float a=clamp(atan(q.x,q.y),-0.86,0.86); return length(q-R*vec2(sin(a),cos(a)))-th; }
float eye(vec2 p,float s){
if(KIND>=2){ vec2 c=vec2(0.215,-0.03),z=vec2(0.080,0.095); float slant=0.0;
if(KIND==2){ c=vec2(0.225,-0.045); z=vec2(0.074,0.092); } if(KIND==3){ c=vec2(0.225,0.03); z=vec2(0.128,0.128); } if(KIND==4){ c=vec2(0.215,0.075); z=vec2(0.060,0.082); }
if(KIND==5){ c=vec2(0.190,-0.045); z=vec2(0.075,0.118); } if(KIND==6){ c=vec2(0.245,0.030); z=vec2(0.098,0.080); slant=0.26; } if(KIND==7){ c=vec2(0.295,0.0); z=vec2(0.066,0.066); }
if(KIND==8){ c=vec2(0.250,0.05); z=vec2(0.070,0.088); } if(KIND==9){ c=vec2(0.365,0.375); z=vec2(0.088,0.105); }
vec2 q=p-vec2(c.x*s+u_gx*0.030,c.y-u_gy*0.026); float w=max(z.x*1.15,0.085),open=clamp(u_open,0.0,1.3);
float up=arc(q-vec2(0,0.012),w,1.0,0.024),down=arc(q+vec2(0,0.028),w*0.92,-1.0,0.019); vec2 r=z*vec2(mix(1.12,1.0,min(open,1.0)),max(open,0.16));
vec2 e=rot(slant*s)*q; float d=ell2(e,r); if(abs(u_brow)>0.02){ vec2 t=rot(u_brow*0.80*s)*q; d=max(d,t.y-r.y*(1.0-abs(u_brow)*0.55)); }
if(KIND==3&&open>0.35) d=max(d,-(length(q-vec2(u_gx*0.03,-u_gy*0.02))-0.058));
d=mix(d,up,sst(0.0,1.0,u_joy)); return mix(d,down,sst(0.0,1.0,u_asleep)); }
vec2 q=p-vec2(0.215*s+u_gx*0.030,-0.045-u_gy*0.026); float w=0.098,up=arc(q-vec2(0,0.012),w,1.0,0.024),down=arc(q+vec2(0,0.028),w*0.92,-1.0,0.019),open=clamp(u_open,0.0,1.3);
vec2 r=vec2(0.0705,0.0936)*vec2(mix(1.12,1.0,min(open,1.0)),max(open,0.16)); float d=ell2(q,r); if(abs(u_brow)>0.02){ vec2 k=rot(u_brow*0.80*s)*q; d=max(d,k.y-r.y*(1.0-abs(u_brow)*0.55)); }
d=mix(d,up,sst(0.0,1.0,u_joy)); return mix(d,down,sst(0.0,1.0,u_asleep));
}
vec3 surface(vec3 p,vec3 rd,float m){
vec3 n=nor(p),v=-rd,L=normalize(vec3(-0.42,0.80,0.56)); float ao=occl(p,n);
if(m==1.0){
vec3 lc=glow; float power=1.0-0.45*u_asleep,a=eye(p.xy,-1.0),b=eye(p.xy,1.0),d=min(a,b);
vec3 c=vec3(0.0125,0.0130,0.0165)*(1.0+0.35*sst(-0.4,0.4,p.y)); float g=(exp(-max(a,0.0)*30.0)+exp(-max(b,0.0)*30.0))*0.045;
c+=lc*g*power; return mix(c,lc*power,1.0-sst(-0.0035,0.0035,d));
}
if(m==4.0){ vec3 a=KIND==3?vec3(0.86,0.42,0.10):vec3(0.030,0.029,0.034); float dif=clamp((dot(n,L)+0.45)/1.45,0.0,1.0); return a*(0.42+dif*0.62)*mix(0.6,1.0,ao); }
float sh=shade(p+n*0.006,L); vec3 a;
if(KIND>=2){ vec3 A=vec3(abs(p.x),p.y,p.z); a=main;
if(KIND==2) a=mix(a,tip,sst(0.010,0.018,ell(p,vec3(0.71,0.575,0.56)))*step(0.14,p.y));
if(KIND==3){ float g=glassOf(p.xy); a=mix(a,second,sst(0.066,0.058,g)*step(0.0,p.z)); }
if(KIND==4){ float z=ell(p-vec3(0,-0.265,0.40),vec3(0.245,0.175,0.225)); a=mix(a,second,sst(0.010,0.002,z)); }
if(KIND==7){ a=mix(a,second,sst(0.004,0.012,ell(p,vec3(0.72,0.520,0.53))-0.030)); }
if(KIND==8){ a=mix(a,second,sst(0.004,-0.004,length(A.xy-vec2(0.600,0.262))-0.165)*sst(0.004,0.012,ell(p,vec3(0.635,0.555,0.545)))*step(-0.10,p.z)); }
if(KIND==9) a=mix(a,second,sst(0.004,-0.004,p.y+0.205-0.09*p.x*p.x)); }
else { float belly=sst(0.006,-0.006,p.y+0.115+0.07*cos(p.x*3.2)-0.07); a=mix(main,second,belly); a=mix(a,tip,sst(0.594,0.606,p.y+0.12*(abs(p.x)-0.35))*step(0.1,abs(p.x))); }
float dif=clamp((dot(n,L)+0.55)/1.55,0.0,1.0); dif=mix(dif,dif*sh,0.35); float up=0.5+0.5*n.y;
vec3 c=a*(mix(vec3(0.53,0.505,0.50),vec3(0.66,0.66,0.665),up)*mix(0.66,1.0,ao)+vec3(1.0,0.985,0.96)*dif*0.62);
c+=a*pow(clamp(1.0-dot(n,v),0.0,1.0),3.0)*0.10; // a soft edge, like felt
return c;
}
void main(){
vec3 sum=vec3(0);float alpha=0.0;float cy=cos(u_yaw),sy=sin(u_yaw),cp=cos(u_pitch),sp=sin(u_pitch);
for(int i=0;i<SAMPLES;i++){
vec2 uv=((gl_FragCoord.xy+(SAMPLES==1?vec2(0):i==0?vec2(-0.25,0.25):vec2(0.25,-0.25)))/u_size*2.0-1.0)*ZOOM;
vec3 ro=vec3(0,0,5.2),rd=normalize(vec3(uv/5.2,-1.0));
ro.yz=vec2(cp*ro.y-sp*ro.z,sp*ro.y+cp*ro.z);rd.yz=vec2(cp*rd.y-sp*rd.z,sp*rd.y+cp*rd.z);
ro=vec3(cy*ro.x+sy*ro.z,ro.y,-sy*ro.x+cy*ro.z);rd=vec3(cy*rd.x+sy*rd.z,rd.y,-sy*rd.x+cy*rd.z);ro.y+=MID;
vec3 oc=ro-vec3(0,MID,0);float b=dot(oc,rd),q=b*b-dot(oc,oc)+1.35;if(q<0.0)continue;q=sqrt(q);float t=-b-q,end=-b+q,m=-1.0;
for(int k=0;k<130;k++){vec2 h=map(ro+rd*t);if(h.x<0.0010){m=h.y;break;}t+=h.x*0.66;if(t>end)break;}
if(m<0.0)continue;
vec3 c=surface(ro+rd*t,rd,m);float lum=dot(c,vec3(0.2126,0.7152,0.0722)),tl=lum*(1.0+lum/4.0)/(1.0+lum*0.58);c*=tl/max(lum,1e-4);c/=1.0+max(max(c.r,max(c.g,c.b))-1.0,0.0)*0.9;
sum+=pow(clamp(c,0.0,1.0),vec3(1.0/2.2));alpha+=1.0;}
color=vec4(sum,alpha)/float(SAMPLES);}`;
const top=(who,samples)=>{const[k,mid,zoom,a,b]=WHO[who];return`#version 300 es
precision highp float;precision highp int;
#define KIND ${k}
#define SAMPLES ${samples}
#define MID ${mid}
#define ZOOM ${zoom}
uniform float u_size,u_yaw,u_pitch,u_open,u_joy,u_asleep,u_brow,u_sway,u_gx,u_gy;out vec4 color;
const vec3 main_=vec3(${a}),second=vec3(${b}),tip=vec3(0.105,0.109,0.128),glow=vec3(0.97,0.93,0.86);
float sst(float a,float b,float x){float t=clamp((x-a)/(b-a),0.0,1.0);return t*t*(3.0-2.0*t);}
`};
function make(cv){
  const g=cv.getContext('webgl2',{alpha:true,antialias:false,depth:false,premultipliedAlpha:true,failIfMajorPerformanceCaveat:true});if(!g)return null;
  const slow=g.getExtension('KHR_parallel_shader_compile'),all=new Map();let on=null;
  const shader=(p,kind,src)=>{const s=g.createShader(kind);g.shaderSource(s,src);g.compileShader(s);g.attachShader(p,s)};
  const get=(who,n)=>{const id=who+n;if(!all.has(id)){const p=g.createProgram();shader(p,g.VERTEX_SHADER,'#version 300 es\nvoid main(){gl_Position=vec4(gl_VertexID==1?3:-1,gl_VertexID==2?3:-1,0,1);}');shader(p,g.FRAGMENT_SHADER,top(who,n)+SHAPES.replace(/\bmain\b(?!\()/g,'main_'));g.linkProgram(p);all.set(id,{p,at:null})}return all.get(id)};
  const ready=q=>{if(q.at)return true;if(slow&&!g.getProgramParameter(q.p,slow.COMPLETION_STATUS_KHR))return false;if(!g.getProgramParameter(q.p,g.LINK_STATUS)){me.lost=true;me.why=g.getProgramInfoLog(q.p)+g.getAttachedShaders(q.p).map(s=>g.getShaderInfoLog(s));return false}q.at={};for(const n of['size','yaw','pitch','open','joy','asleep','brow','sway','gx','gy'])q.at[n]=g.getUniformLocation(q.p,'u_'+n);return true};
  const me={lost:false,
    // Draws one pose. False while a new character is still getting ready.
    draw(who,f,px,samples=2){const q=get(who,samples);if(!ready(q))return false;if(cv.width!=px||cv.height!=px)cv.width=cv.height=px;if(on!=q){g.useProgram(q.p);on=q}g.viewport(0,0,px,px);
      const v={size:px,yaw:-.1-f.gx*.4,pitch:-f.gy*.24,open:f.open,joy:f.joy,asleep:0,brow:0,sway:f.sway,gx:f.gx,gy:f.gy};for(const n in v)g.uniform1f(q.at[n],v[n]);g.drawArrays(g.TRIANGLES,0,3);return true}};
  cv.addEventListener('webglcontextlost',()=>{me.lost=true});return me}
return{make}})();
