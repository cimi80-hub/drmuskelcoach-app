import numpy as np,wave,sys
sr=44100;T=float(sys.argv[1]) if len(sys.argv)>1 else 29.5;n=int(sr*T);o=np.zeros(n);rng=np.random.default_rng(1)
def add(t,s,g):
    i=int(t*sr);k=min(len(s),n-i)
    if k>0:o[i:i+k]+=s[:k]*g
def env(d,a):return np.exp(-np.arange(int(sr*d))/sr*a)
tk=np.arange(int(sr*.35))/sr;kick=np.sin(2*np.pi*(48*tk+22*(1-np.exp(-tk*28))/2.8))*np.exp(-tk*9)
hat=np.diff(rng.standard_normal(int(sr*.05)+1))*env(.05,90)
clap=np.diff(rng.standard_normal(int(sr*.2)+1))*env(.2,22)
notes=[55,55,65.41,49]
def bass(f,d):
    t=np.arange(int(sr*d))/sr;return np.tanh(2*(np.sin(2*np.pi*f*t)+.4*np.sin(4*np.pi*f*t)))*np.exp(-t*5)
def pluck(f):
    t=np.arange(int(sr*.4))/sr;return (np.sin(2*np.pi*f*t)+.5*np.sin(4*np.pi*f*t+.3))*np.exp(-t*9)
for b in np.arange(0,T,.5):
    bar=int(b//2);f=notes[bar%4]
    if b>=2 and b<T-.5: add(b,kick,.8);add(b+.25,hat,.12);add(b+.125,bass(f,.12),.18);add(b+.25,bass(f,.2),.3)
    if b>=2 and b%1==.5: add(b,clap,.13)
    if b<2 or b>=T-4.5: add(b,kick,.55)
    for j,m in enumerate((4,6)): add(b+j*.25,pluck(f*m),.12)
r=np.arange(int(sr*1))/sr;add(1,np.diff(rng.standard_normal(len(r)+1))*r**2,.12);add(T-.5,kick,.9)
o*=np.minimum(1,(T-np.arange(n)/sr)/.6);o=o/np.abs(o).max()*.75;st=(np.repeat(o,2)*32767).astype('<i2')
w=wave.open(sys.argv[2] if len(sys.argv)>2 else 'beat.wav','wb');w.setnchannels(2);w.setsampwidth(2);w.setframerate(sr);w.writeframes(st.tobytes())
