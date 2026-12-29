"""One private pipe per game. Send mono PCM to Godot without writing audio files."""
import base64
import json
import sys
from pathlib import Path

import numpy as np
import onnxruntime as rt
from kokoro_onnx import Kokoro

folder = Path("Builds/voices")
options = rt.SessionOptions()
options.intra_op_num_threads = 3
options.inter_op_num_threads = 1
options.add_session_config_entry("session.intra_op.allow_spinning", "0")
session = rt.InferenceSession(str(folder / "kokoro-v1.0.int8.onnx"), options, providers=["CPUExecutionProvider"])
engine = Kokoro.from_session(session, str(folder / "voices-v1.0.bin"))
import wave
out=Path(__file__).parent
v=np.load(folder/'voices-v1.0.bin')
def save(name,x):
 with wave.open(str(out/(name+'.wav')),'wb') as w:
  w.setparams((1,2,24000,0,'NONE','NONE'));w.writeframes((np.clip(x,-1,1)*32767).astype('<i2').tobytes())
allclips=[]
for name,a,b,m,p,s,d,f in [('C','af_sky','am_puck',.25,1.17,.96,.38,99)]:
 pieces=[]
 def chirp(start,end,dur):
  t=np.arange(int(24000*dur))/24000
  phase=2*np.pi*(start*t+(end-start)*t*t/(2*dur))
  return .054*np.sin(np.pi*t/dur)**2*(np.sin(phase)+.15*np.sin(2*phase))
 for start,end,dur in {'A':[(820,1180,.09),(1220,1640,.12)],'B':[(610,820,.14)],'C':[(920,1420,.07),(1580,1050,.07),(1150,1850,.11)],'D':[(530,760,.18)]}[name]:
  pieces.extend([chirp(start,end,dur),np.zeros(530)])
 pieces.append(np.zeros(2400))
 for i,line in enumerate(["Ah! There you are!", "I've been looking for you.", "Um... could you come and look at this?"]):
  x,r=engine.create(line,voice=v[a]*(1-m)+v[b]*m,speed=s*(1.035 if i==0 else .97 if i==2 else 1),lang='en-gb' if name=='B' else 'en-us')
  assert r==24000
  x=np.interp(np.arange(0,len(x)-1,p*[1.025,1,.99][i]),np.arange(len(x)),x)
  t=np.arange(len(x))/r
  x=x*(1+d*np.sin(2*np.pi*f*t))
  for delay,g in [(83,d*.67),(299,d*.36),(700,d*.23)]:
   x[delay:]+=g*x[:-delay].copy()
  x=np.tanh(x*2.2)
  x*=.135/max(.01,np.mean(x*x)**.5)
  pieces.extend([x,np.zeros(8000 if i==1 else 4400)])
  if i==1 and name=='C':pieces.extend([chirp(1380,840,.11),np.zeros(2200)])
 y=np.concatenate(pieces)
 y*=min(1,.94/max(abs(y)))
 save('Pip-AC',y);allclips.extend([y,np.zeros(24000)])
 print(name,len(y)/r,max(abs(y)),flush=True)
def fx(a,b,ms,rough=0):
 t=np.arange(ms*24)/24000
 return 3*chirp(a,b,ms*.001)*(1+rough*np.sin(2*np.pi*99*t))
z=lambda ms:np.zeros(ms*24)
hit=np.r_[fx(1800,740,95,.75),z(25),fx(950,330,235,.85),fx(440,290,80,.45)]
free=np.r_[fx(760,1140,130),z(26),fx(980,1770,340,.12),z(65),fx(1530,1800,105)]
fall=np.r_[fx(1050,1700,115,.25),fx(1720,310,490,.45),z(42),fx(370,145,140,.9),z(110),fx(535,310,166,.3)]
save('Pip-reactions',np.r_[z(300),hit,z(2100)-0 if False else z(2100-len(hit)//24),free,z(2200-len(free)//24),fall,z(500)])
for k,x in zip(['hit','float','fall'],[hit,free,fall]):save('Pip-'+k,x)
