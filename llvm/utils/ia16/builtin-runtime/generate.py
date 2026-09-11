from pathlib import Path
from reference_counts import reference_counts
import random
s='''#ifndef NEGATIVE
#define NEGATIVE 0
#endif
'''
for bits,ty in [(8,'unsigned char'),(16,'unsigned short'),(32,'unsigned long'),(64,'unsigned long long')]:
 for op in ['ctlz','cttz','ctpop']:
  s+=f'extern {ty} {op}{bits}({ty});\n'
  if op!='ctpop':s+=f'extern {ty} {op}{bits}_poison({ty});\n'
 rng=random.Random(bits)
 values=list(dict.fromkeys([0,1,(1<<bits)-1]+[1<<n for n in range(bits)]+[rng.getrandbits(bits) for n in range(32)]))
 s+=f'static const struct {{ {ty} x; unsigned char l,t,p; }} cases{bits}[] = {{\n'
 for v in values:
  l,t,p=reference_counts(bits,v);s+=f'{{0x{v:x}ULL,{l},{t},{p}}},\n'
 s+='};\n'
s+='unsigned short test_main(void) {\n'
for bits in [8,16,32,64]:
 s+=f'''for (unsigned i=0;i<sizeof(cases{bits})/sizeof(cases{bits}[0]);++i) {{
 if (ctlz{bits}(cases{bits}[i].x) != cases{bits}[i].l + (NEGATIVE && i==0)) return 33;
 if (cttz{bits}(cases{bits}[i].x) != cases{bits}[i].t) return 34;
 if (ctpop{bits}(cases{bits}[i].x) != cases{bits}[i].p) return 35;
 if (cases{bits}[i].x && (ctlz{bits}_poison(cases{bits}[i].x) != cases{bits}[i].l || cttz{bits}_poison(cases{bits}[i].x) != cases{bits}[i].t)) return 36;
 }}\n'''
s+='return 16;\n}\n';Path('check.c').write_text(s)
