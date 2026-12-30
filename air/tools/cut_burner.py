# Builds the afterburner loop from two CC0 Freesound recordings, see ASSET_MANIFEST.md: a deep roar, a
# tearing one over it, the roar again an octave down for weight, and the sharp crackle of a supersonic jet.
#   blender -b --factory-startup --python cut_burner.py -- <folder with <freesound id>.mp3> <air/assets/boom>
import aud,numpy as np,sys,os
src,out=sys.argv[sys.argv.index('--')+1:][:2]
R=44100
def load(i): return np.array(aud.Sound(os.path.join(src,'%d.mp3'%i)).rechannel(1).resample(R,False).data()[:,0],dtype=np.float32)
def rms(x): return float(np.sqrt(np.mean(x**2))+1e-9)
def speed(x,f): return np.interp(np.arange(0,len(x)-1,f),np.arange(len(x)),x).astype(np.float32)
# A loop whose end fades into what came before its start.
def loop(x,a,b,over=.8):
    n=int(over*R);y=x[int(a*R):int(b*R)].copy();t=np.linspace(0,1,n,dtype=np.float32)
    y[-n:]=y[-n:]*np.cos(t*np.pi/2)+x[int(a*R)-n:int(a*R)]*np.sin(t*np.pi/2)
    return y
# Filtering round the whole loop, so that there is still no seam.
def band(x,low,high):
    f=np.fft.rfftfreq(len(x),1./R);s=np.fft.rfft(x)
    s*=1./(1.+(low/np.maximum(f,1.))**4)/(1.+(f/high)**4)
    return np.fft.irfft(s,len(x)).astype(np.float32)
def shares(x):
    p=np.abs(np.fft.rfft(x))**2;f=np.fft.rfftfreq(len(x),1./R)
    return ' '.join('%d-%dHz %.0f%%'%(a,b,100*p[(f>=a)&(f<b)].sum()/p.sum()) for a,b in [(0,150),(150,600),(600,2500),(2500,22050)])
rng=np.random.default_rng(11)
deep=loop(load(413312),1.,5.4);tear=loop(load(829068),1.9,4.8)
n=len(deep)*2
body=np.tile(deep,2);rip=np.resize(tear,n)
weight=np.resize(speed(np.tile(deep,2),.5),n)
# Crackle: short sharp bursts at uneven times, a few much stronger than the rest.
pops=np.zeros(n,np.float32)
for at in rng.integers(0,n,int(n/R*55)):
    k=int(rng.uniform(.002,.009)*R)
    pop=rng.standard_normal(k).astype(np.float32)*np.exp(-np.linspace(0,5,k,dtype=np.float32))*min(3.,rng.lognormal(0,.7))
    pops[(at+np.arange(k))%n]+=pop
pops=band(pops,700.,5200.)
# The roar is not steady: it surges a little.
surge=1.+.16*band(rng.standard_normal(n).astype(np.float32),2.,9.)/.1
surge=1.+.16*(surge-surge.mean())/surge.std()
def unit(x): return x/rms(x)
mix=(unit(body)*.85+unit(rip)*.45+unit(band(weight,28.,170.))*.9+unit(pops)*.38)*surge
mix=unit(band(mix,28.,9000.))*.31
mix=(np.tanh(mix*1.5)/np.tanh(1.5)*.89).astype(np.float32) # Room for what the compression adds
old=os.path.join(out,'burner_loop.ogg')
if os.path.exists(old): print('old',shares(np.array(aud.Sound(old).rechannel(1).data()[:,0])))
print('new',shares(mix),'%.2f s rms %.3f peak %.2f'%(n/R,rms(mix),np.abs(mix).max()))
aud.Sound.buffer(np.ascontiguousarray(mix.reshape(-1,1)),R).write(old,R,1,aud.FORMAT_S16,aud.CONTAINER_OGG,aud.CODEC_VORBIS,128000)
