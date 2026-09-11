import json,importlib.util,random
from pathlib import Path
p=Path(__file__).parent/'atomic_oracle.py'
try:
 s=importlib.util.spec_from_file_location('candidate',p);m=importlib.util.module_from_spec(s);s.loader.exec_module(m)
 count=0
 for width in [8,16,32,64]:
  mask=(1<<width)-1
  rng=random.Random(width)
  pairs=[(a,b) for a in [0,1,mask,mask>>1,1<<(width-1)] for b in [0,1,mask,mask>>1,1<<(width-1)]]+[(rng.getrandbits(width),rng.getrandbits(width)) for _ in range(500)]
  for a,b in pairs:
   sa=int.from_bytes(a.to_bytes(width//8,'little'),'little',signed=True);sb=int.from_bytes(b.to_bytes(width//8,'little'),'little',signed=True)
   expect={'add':(a+b)&mask,'sub':(a-b)&mask,'and':a&b,'or':a|b,'xor':a^b,'nand':mask^(a&b),'xchg':b,'min':min(sa,sb)&mask,'max':max(sa,sb)&mask,'umin':min(a,b),'umax':max(a,b)}
   for op,new in expect.items():
    assert m.atomic_result(width,op,a,b)==(a,new),(width,op,a,b,new)
    count+=1
 print(json.dumps({'examined':count,'refused':0,'success':True}))
except Exception as e:
 print(json.dumps({'examined':0,'refused':0,'success':False,'error':str(e)}));raise SystemExit(1)
