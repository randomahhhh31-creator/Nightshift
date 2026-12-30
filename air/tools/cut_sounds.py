# Cuts the downloaded CC0 recordings into game loops and shots. Sources and names are in ASSET_MANIFEST.md.
# python cut_sounds.py <folder with <freesound id>.mp3> <air/assets>   needs numpy, miniaudio, soundfile
import sys,os
import numpy as np,miniaudio,soundfile
src,out=sys.argv[1:3]
R=44100
def load(path,stereo=False):
    d=miniaudio.decode_file(path,nchannels=2 if stereo else 1,sample_rate=R)
    return (np.array(d.samples,dtype=np.float32)/32768).reshape(-1,2 if stereo else 1)
def rms(x):return float(np.sqrt(np.mean(x**2))+1e-9)
def save(name,x):
    os.makedirs(os.path.dirname(out+'/'+name),exist_ok=True)
    with soundfile.SoundFile(out+'/'+name,'w',R,x.shape[1],format='OGG',subtype='VORBIS') as f:
        for i in range(0,len(x),8192):f.write(x[i:i+8192])
    print(name,'%.2f s'%(len(x)/R),'rms %.3f'%rms(x),'peak %.2f'%np.abs(x).max(),os.path.getsize(out+'/'+name))
# The end fades into what came before the start, so the loop has no seam.
def loop(name,i,a,b,level,fade=1.,stereo=False):
    x=load('%s/%d.mp3'%(src,i),stereo);n=int(fade*R);a=int(a*R);b=int(b*R)
    y=x[a:b].copy();t=np.linspace(0,1,n,dtype=np.float32)[:,None]
    y[-n:]=y[-n:]*np.cos(t*np.pi/2)+x[a-n:a]*np.sin(t*np.pi/2)
    y*=level/rms(y);save(name,np.tanh(y*1.06)/1.06)
def shot(name,i,a,b,peak=.9,tail=.15):
    x=load('%s/%d.mp3'%(src,i))[int(a*R):int(b*R)].copy();n=min(len(x)//2,int(tail*R));k=int(.002*R)
    x[:k]*=np.linspace(0,1,k)[:,None];x[-n:]*=np.linspace(1,0,n)[:,None]**1.5
    x*=peak/np.abs(x).max();save(name,x)
# A whole number of beeps, so the rhythm never stumbles. The period is measured from the recording.
def beeps(name,i,a,count,guess,peak=.6):
    x=load('%s/%d.mp3'%(src,i))[int(a*R):];e=np.abs(x[:,0]);k=44;e=np.convolve(e,np.ones(k)/k,'same')[::k];e=e-e.mean()
    lo=int(guess*.8*R/k);hi=int(guess*1.2*R/k);m=min(len(e)//2,int(1.2*R/k))
    best=max(range(lo,hi),key=lambda q:float((e[:m]*e[q:q+m]).sum()));n=int(best*k*count)
    y=x[:n].copy();f=int(.003*R);y[:f]*=np.linspace(0,1,f)[:,None];y[-f:]*=np.linspace(1,0,f)[:,None]
    print('period %.3f'%(best*k/R));y*=peak/np.abs(y).max();save(name,y)
def join(name,i,parts,gap,peak=.9):
    x=load('%s/%d.mp3'%(src,i));f=int(.008*R);w=[]
    for a,b in parts:
        y=x[int(a*R):int(b*R)].copy();y[:f]*=np.linspace(0,1,f)[:,None];y[-f:]*=np.linspace(1,0,f)[:,None];w+=[y,np.zeros((int(gap*R),1),np.float32)]
    y=np.concatenate(w[:-1]);save(name,y*peak/np.abs(y).max())
# First set. Skipped when its sources are not in the folder.
if os.path.exists(src+'/276597.mp3'):
    base=rms(load(out+'/engine.mp3'));print('engine level %.3f'%base)
    loop('engines/prop.ogg',276597,17,26,base)
    loop('engines/turbojet.ogg',104883,27.5,35.5,base)
    loop('music_hangar.ogg',401588,3,89,rms(load(out+'/music_patrol.ogg'))*.8,2.,True)
    for k,a in enumerate([4.,9.,15.,22.]):shot('boom/rotary_%d.ogg'%(k+1),165042,a,a+.3,.8,.2)
    shot('boom/launch_1.ogg',521377,0,1.2,.9,.5)
    shot('boom/launch_2.ogg',840511,0,2.,.9,.6)
    shot('boom/launch_big.ogg',854476,0,4.6,.9,1.5)
    shot('boom/rocket.ogg',458669,0,.57,.9,.2)
    for k,(a,b) in enumerate([(.5,3.4),(4.4,7.),(7.,9.6)]):shot('boom/stress_%d.ogg'%(k+1),878048,a,b,.8,.6)
# Second set: lock and warning tones, guns and shell hits.
if os.path.exists(src+'/569666.mp3'):
    loop('warn/growl.ogg',569666,2.,5.,.22,.5)
    join('warn/pull_up.ogg',203541,[(0,1.24),(.625,1.24)],.12)
    beeps('warn/radar_on_you.ogg',189327,0.,8,.125)
    beeps('warn/radar_launch.ogg',882940,1.551,8,.076)
    beeps('warn/heat_on_you.ogg',467881,.02,2,.53)
    shot('warn/radar_ping.ogg',883518,.99,1.3,.5,.15)
    shot('warn/radar_lock.ogg',883522,.05,1.3,.5,.03)
    shot('warn/radar_hold.ogg',883522,.39,.62,.5,.05)
    for k,(a,b) in enumerate([(.454,.95),(1.737,2.3),(3.231,3.68)]):shot('boom/mg_%d.ogg'%(k+1),239138,a,b,.9,.35)
    for k,(a,b) in enumerate([(.02,.272),(.274,.545),(.547,1.15)]):shot('boom/cannon_%d.ogg'%(k+1),854186,a,b,.9,.12)
    loop('boom/rotary_loop.ogg',611449,1.1,2.9,.3,.1)
    shot('boom/rotary_end.ogg',611449,2.9,4.3,.6,1.2)
    for k in range(4):shot('boom/rotary_%d.ogg'%(k+1),611449,.95+k*.45,1.3+k*.45,.8,.2)
    for k,(a,b) in enumerate([(.018,.48),(.487,1.25),(1.28,1.75)]):shot('boom/shell_%d.ogg'%(k+1),587180,a,b,.9,.2)
