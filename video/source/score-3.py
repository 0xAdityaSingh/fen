# Original music and sound effects for the Fen film, made from scratch. Timing comes from the film: events.json.
import json,sys,wave,numpy as np
SR=48000;ev=json.load(open(sys.argv[1]));B={e['name']:e['t'] for e in ev if e['name'] not in('move','request','flip')};T=B['TOTAL'];N=int(T*SR)
rng=np.random.default_rng(4);music=np.zeros((N,2));fx=np.zeros((N,2));wet=np.zeros((N,2))
hz=lambda m:440*2**((m-69)/12)
def filt(x,lo=0,hi=24000):
    f=np.fft.rfft(x);w=np.fft.rfftfreq(len(x),1/SR);g=1/(1+(w/hi)**6)
    if lo:g=g*(w/lo)**4/(1+(w/lo)**4)
    return np.fft.irfft(f*g,len(x))
def put(bus,x,t,db,pan=0,send=0):
    i=int(t*SR)
    if i<0:x=x[-i:];i=0
    x=x[:max(0,N-i)]*10**(db/20);s=np.stack([x*np.cos((pan+1)*np.pi/4),x*np.sin((pan+1)*np.pi/4)],1)*1.2;bus[i:i+len(x)]+=s;wet[i:i+len(x)]+=s*send
tt=lambda d:np.arange(int(d*SR))/SR
def pluck(m,d=.7,b=1):
    t=tt(d);f=hz(m);x=np.sin(2*np.pi*f*t)*np.exp(-t/.22)+.35*b*np.sin(2*np.pi*f*3.93*t)*np.exp(-t/.045)+.18*np.sin(2*np.pi*f*2*t)*np.exp(-t/.12);return x*np.minimum(t/.003,1)*np.minimum((d-t)/.03,1)
def pad(ms,d,hi=1600):
    t=tt(d);x=sum(sum(2/np.pi*np.arcsin(np.sin(2*np.pi*hz(m)*k*t+rng.random()*6)) for k in(.997,1.003)) for m in ms)/len(ms);return filt(x,120,hi)*np.minimum(np.minimum(t/.5,(d-t)/.6),1)
def bass(m,d):t=tt(d);return np.tanh(1.5*np.sin(2*np.pi*hz(m)*t)+.25*np.sin(4*np.pi*hz(m)*t))*np.minimum(np.minimum(t/.008,(d-t)/.05),1)
def kick():t=tt(.32);return np.sin(2*np.pi*(46*t+9*(1-np.exp(-t/.03))*.45))*np.exp(-t/.11)
def noise(d,lo,hi,a,r):t=tt(d);return filt(rng.standard_normal(len(t)),lo,hi)*np.minimum(t/a,1)*np.exp(-t/r)
def whoosh(d,lo,hi):
    t=tt(d);n=rng.standard_normal(len(t));u=t/d;a=filt(n,lo,lo*3);b=filt(n,hi*.4,hi);k=np.sin(np.pi*u)**2;x=a*(1-k)+b*k;return x/np.abs(x).max()*k
def popp(f=520,d=.13):t=tt(d);return np.sin(2*np.pi*(f*t+f*.9*.03*(1-np.exp(-t/.03))))*np.exp(-t/.035)*np.minimum(t/.002,1)
def click():t=tt(.05);return .7*filt(rng.standard_normal(len(t)),1500,7000)*np.exp(-t/.004)+.6*np.sin(2*np.pi*1150*t)*np.exp(-t/.008)
def riser(d):t=tt(d);u=t/d;x=filt(rng.standard_normal(len(t)),700,6500)*.35+.4*np.sin(2*np.pi*(110*t+110*t*t/d));return x*u**2.6*np.minimum((d-t)/.02,1)
# --- music: 120 beats a minute, so every half second is a beat. It opens up when Fen is revealed.
R=2.0;beat=.5
CH=[(41,[60,64,67,69]),(48,[60,64,67,71]),(45,[60,64,67,72]),(43,[59,62,67,71])] # F  C  Am  G
put(music,pad([36,43,48],2.8,500),0,-15,0,.4)
put(fx,riser(1.35),R-1.35,-19,0,.3)
end=B['end'];bar=0;t=R
while t<end+.4:
    r,ch=CH[bar%4];d=min(2,end+.5-t);full=t>=B['gmail']-1.1
    put(music,pad(ch,d+.5),t,-21,0,.5)
    arp=[0,2,1,3,2,1,3,2]
    for i in range(8):
        q=t+i*.25
        if q>=end:break
        if i%2==0 or full:put(music,pluck(ch[arp[i]]+12,.6,.7),q+(.012 if i%2 else 0),-20-(3 if i%2 else 0)+rng.uniform(-1,1),.45*(-1)**i,.35)
    for i in range(4):
        q=t+i*beat
        if q>=end-.3:break
        if t>=4 and not(B['ask']<=q<B['allow']):
            put(music,kick(),q,-13)
            put(music,noise(.06,6000,15000,.001,.016),q+.25,-29,.2)
        if full and i in(1,3) and not(B['ask']<=q<B['allow']):put(music,noise(.16,1100,6500,.001,.045),q,-25,-.1,.3)
        if full and i in(0,1,2) :put(music,bass(r,.36 if i%2 else .46),q+(.25 if i==1 else 0),-17)
    t+=2;bar+=1
put(music,pad([48,60,64,67,74],T-end-.2,1900),end+.2,-17,0,.6);put(music,bass(36,2.2)*np.exp(-tt(2.2)/.9),end+.6,-15)
for i,m in enumerate([72,76,79,84]):put(music,pluck(m,1.4),28.35+i*.125,-15-i,.2*(-1)**i,.6)
put(music,pluck(91,1.6,.4),28.85,-22,0,.8)
# --- effects
for i in range(5):put(fx,click()*.8,2.25+i*.449,-25+(i%2)*2,.25*(-1)**i,.1) # needles
for q,f in[(B['talk'],420),(B['talk']+.08,630),(B['answer'],640),(B['answer']+.09,860),(B['nap']+.1,560),(B['nap']+.55,375)]:put(fx,popp(f),q,-17 if q<27 else -22,0,.35)
put(fx,click(),B['found']+.04,-18,-.2,.15)
put(fx,noise(1.4,30,110,.004,.4),R,-8);put(fx,whoosh(1.3,180,3200),B['pull']-.1,-25)
for q,d,db in[(B['talk']-.2,.7,-30),(B['x'],.9,-27),(B['gmail'],.7,-27),(B['drag'],1.25,-30),(B['wa'],.7,-27),(B['game'],.7,-27),(B['more'],1.1,-26),(B['faces'],1.0,-27),(B['end'],.9,-26)]:put(fx,whoosh(d,250,3600),q-.05,db,0,.2)
for q,f in[(B['grab'],560),(B['say2'],470),(B['say3'],470),(B['ask'],380),(B['ask']+.09,570),(B['game']+.25,500)]:put(fx,popp(f),q+.03,-17,0,.3)
for q in(B['click'],B['allow']):put(fx,click(),q+.04,-14,0,.15);put(fx,click()*.6,q+.12,-19)
put(fx,popp(640,.16),B['sent']+.2,-15,.25,.3);put(fx,popp(860,.16),B['sent']+.29,-18,.25,.3)
SC=[60,62,64,67,69,72,74,76,79,81,84]
for e in ev:
    if e['name']=='move':k=e['i']/(e['n']-1);put(fx,pluck(SC[int(k*10)]+(0 if e['i']%2 else 0),.3,.5),e['t']+.08,-19 if .2<k<.82 else -15,.3*(-1)**e['i'],.2)
    if e['name']=='request':put(fx,popp(380+45*e['i']),e['t'],-20,.5*(-1)**e['i'],.25)
    if e['name']=='flip' and e['i']!=4:put(fx,pluck(SC[e['i']]+12,.4,.4),e['t']+.1,-20,(e['i']%3-1)*.4,.35)
for i in range(4):put(fx,click(),B['pick']+i*.28,-23+i*2)
put(fx,noise(1.2,30,90,.005,.35),B['end']+.55,-11)
# room
L=int(1.6*SR);d=np.exp(-np.arange(L)/SR/.38);n=1<<int(np.ceil(np.log2(N+L)))
rev=np.stack([np.fft.irfft(np.fft.rfft(wet[:,i],n)*np.fft.rfft(filt(rng.standard_normal(L)*d,250,5500),n),n)[:N] for i in(0,1)],1);rev*=.35*np.sqrt((wet**2).mean()/(rev**2).mean())
x=music*.8+fx+rev;f=np.minimum(1,(T-np.arange(N)/SR)/1.1)[:,None];x*=f**1.5
x=np.tanh(x/np.percentile(np.abs(x),99.9)*.85);x*=.84/np.abs(x).max()
w=wave.open(sys.argv[2],'wb');w.setnchannels(2);w.setsampwidth(2);w.setframerate(SR);w.writeframes((x*32767).astype('<i2').tobytes());w.close()
for a in range(0,int(T),2):s=x[a*SR:(a+2)*SR];print(a,'s  rms %.1f dB  peak %.2f'%(20*np.log10(np.sqrt((s**2).mean())+1e-9),np.abs(s).max()))
