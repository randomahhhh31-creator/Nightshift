# Builds the gun loops, afterburner and sonic boom sounds from CC0 Freesound recordings.
# Sources and names are in ASSET_MANIFEST.md. Run with Blender, which brings numpy and an audio reader:
#   blender -b --factory-startup --python cut_jet.py -- <folder with <freesound id>.mp3> <air/assets/boom>
import aud,numpy as np,sys,os
src,out=sys.argv[sys.argv.index('--')+1:][:2]
R=44100
def load(i): return np.array(aud.Sound(os.path.join(src,'%d.mp3'%i)).rechannel(1).resample(R,False).data()[:,0],dtype=np.float32)
def cut(x,a,b): return x[int(a*R):int(b*R)].copy()
def rms(x): return float(np.sqrt(np.mean(x**2))+1e-9)
def fade(x,head=.002,tail=.05):
    k=max(1,int(head*R));n=max(1,min(len(x),int(tail*R)))
    x[:k]*=np.linspace(0,1,k,dtype=np.float32);x[-n:]*=np.linspace(1,0,n,dtype=np.float32)**1.6
    return x
def speed(x,f): return np.interp(np.arange(0,len(x)-1,f),np.arange(len(x)),x).astype(np.float32)
def level(x,want,drive=1.3):
    x=x*(want/rms(x))
    return np.tanh(x*drive)/np.tanh(drive)*.95
def save(name,x):
    path=os.path.join(out,name+'.ogg')
    aud.Sound.buffer(np.ascontiguousarray(x.reshape(-1,1),dtype=np.float32),R).write(path,R,1,aud.FORMAT_S16,aud.CONTAINER_OGG,aud.CODEC_VORBIS,128000)
    print(name,'%.2f s rms %.3f peak %.2f'%(len(x)/R,rms(x),np.abs(x).max()))
# Where a recorded shot starts: the first sample that reaches a third of the peak.
def onset(x): return max(0,int(np.argmax(np.abs(x)>np.abs(x).max()*.33))-int(.001*R))
rng=np.random.default_rng(7)
# Shots laid on a circle, so the end runs into the start and the loop has no seam.
def volley(shot,rate,count,jitter=.05):
    n=int(round(count/rate*R));y=np.zeros(n,np.float32)
    for k in range(count):
        s=speed(shot,rng.uniform(.96,1.04))*rng.uniform(.86,1.)
        at=int((k+rng.uniform(-jitter,jitter))/rate*R)
        for i in range(0,len(s),n): y[(at+i+np.arange(min(n,len(s)-i)))%n]+=s[i:i+n]
    return y
# The same fire heard once from outside, and the last shot ringing out.
def burst(shot,rate,seconds=.42):
    y=np.zeros(int(seconds*R)+len(shot)*2,np.float32)
    for k in range(int(seconds*rate)):
        s=speed(shot,rng.uniform(.96,1.04));at=int(k/rate*R);y[at:at+len(s)]+=s
    return fade(y,.002,.2)
cannon=load(162258);cannon=fade(cannon[onset(cannon):],.001,.25)
heavy=load(165394);heavy=fade(cut(heavy[onset(heavy):],0,.2),.001,.08)
# name, shot, shots per second, shots in the loop, loudness, how much of the shot's ring each one keeps
for name,shot,rate,count,loud,keep in [
        ('gun_23',speed(cannon,1.18),15.,15,.30,.30),
        ('gun_mg',speed(heavy,1.08),42.,42,.30,.13),   # Six .50 calibre guns out of step
        ('gun_light',speed(heavy,1.55),34.,34,.24,.09)]:
    part=fade(shot[:int(keep*R)].copy(),.001,keep*.6)
    save(name+'_loop',level(volley(part,rate,count),loud,1.7))
    save(name+'_burst',level(burst(part,rate),loud,1.7))
    save(name+'_end',level(fade(shot[:int(.9*R)].copy(),.001,.6),loud*.5,1.2))
big=speed(cannon,.78);save('gun_37',level(big,.2,1.5))
# A loop whose end fades into what came before its start.
def loop(x,a,b,over=.8):
    n=int(over*R);y=cut(x,a,b);t=np.linspace(0,1,n,dtype=np.float32)
    y[-n:]=y[-n:]*np.cos(t*np.pi/2)+x[int(a*R)-n:int(a*R)]*np.sin(t*np.pi/2)
    return y
# The afterburner loop is made by cut_burner.py.
light=load(162242);light=cut(light,8.55,11.2);save('burner_light',level(fade(light,.02,1.4),.22,1.3))
boom=load(437881);boom=fade(cut(boom,.42,3.4),.003,1.6);boom*=.98/np.abs(boom).max();save('sonic_boom',boom)
# The fast 30 mm gun is one unbroken rip, not a row of single shots: a real close-in gun's burst, played
# slower so that it lands near thirty rounds a second and much deeper.
ciws=speed(load(163119),.5)
k=int(.05*R);env=np.array([rms(ciws[i:i+k]) for i in range(0,len(ciws)-k,k)])
loud=env>env.max()*.45
best=(0,0);i=0
while i<len(loud):
    j=i
    while j<len(loud) and loud[j]: j+=1
    if j-i>best[1]-best[0]: best=(i,j)
    i=j+1
a,b=best[0]*k,best[1]*k
body=ciws[a:b].copy();over=int(.12*R);span=min(len(body)-over,int(1.6*R))
y=body[over:over+span].copy();t=np.linspace(0,1,over,dtype=np.float32)
y[-over:]=y[-over:]*np.cos(t*np.pi/2)+body[:over]*np.sin(t*np.pi/2)
save('gun_30_loop',level(y,.33,1.5))
save('gun_30_burst',level(fade(body[:int(.5*R)].copy(),.004,.18),.33,1.5))
save('gun_30_end',level(fade(ciws[max(0,b-int(.05*R)):b+int(.9*R)].copy(),.004,.5),.16,1.2))
print('steady part %.2f s'%((b-a)/R))
