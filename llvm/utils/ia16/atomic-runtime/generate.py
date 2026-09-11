"""Generate separately compiled atomic operations and serial ABI test helpers."""
from pathlib import Path
import random
from atomic_oracle import atomic_result

OPS = ['add', 'sub', 'and', 'or', 'xor', 'nand', 'xchg',
       'min', 'max', 'umin', 'umax']
TYPES = {8: 'unsigned char', 16: 'unsigned int',
         32: 'unsigned long', 64: 'unsigned long long'}
IR = ['target triple = "ia16-none-elf"']
HEADER = ['extern int abi_error;', '#ifndef NEGATIVE', '#define NEGATIVE 0', '#endif']
HELPERS = ['/* Serial test helpers only: these are NOT an atomic runtime. */',
           'int abi_error;', 'volatile int calls;']
MAIN = []
for width, ctype in TYPES.items():
    size = width // 8
    ty = f'i{width}'
    mask = (1 << width) - 1
    suffix = str(size)
    HEADER += [f'typedef {ctype} u{width};',
               f'static u{width} cell{width} __attribute__((aligned(8)));']
    rng = random.Random(width)
    pairs = [(0, 1), (mask, 1), (1 << (width - 1), mask),
             ((1 << (width - 1)) - 1, 1 << (width - 1)), (mask, 0)]
    pairs += [(rng.getrandbits(width), rng.getrandbits(width)) for _ in range(3)]
    for op in OPS:
        name = f'{op}{width}'
        IR.append(f'''define {ty} @{name}(ptr %p, {ty} %v) {{
  %r = atomicrmw {op} ptr %p, {ty} %v seq_cst, align {size}
  ret {ty} %r
}}''')
        HEADER.append(f'extern u{width} {name}(u{width} *, u{width});')
        vectors = [(a, b, atomic_result(width, op, a, b)[1]) for a, b in pairs]
        rows = ','.join('{' + ','.join(str(v) + 'ULL' for v in row) + '}'
                        for row in vectors)
        HEADER.append(f'static const u{width} v_{name}[][3] = {{{rows}}};')
        MAIN.append(f'''for (i=0; i<8; ++i) {{
  cell{width}=v_{name}[i][0];
  if ({name}(&cell{width},v_{name}[i][1]) != v_{name}[i][0]) return 33;
  if (cell{width} != (u{width})(v_{name}[i][2] ^
      (NEGATIVE && i==0 && {width}==8 && {int(op == 'add')}))) return 33;
}}''')
        if op in OPS[:7]:
            libop = 'exchange' if op == 'xchg' else 'fetch_' + op
            expr = {'add': '*p + v', 'sub': '*p - v', 'and': '*p & v',
                    'or': '*p | v', 'xor': '*p ^ v', 'nand': '~(*p & v)',
                    'xchg': 'v'}[op]
            HELPERS.append(f'''{ctype} rt_{name}({ctype} *p, {ctype} v, int order)
  __asm__("__atomic_{libop}_{suffix}");
{ctype} rt_{name}({ctype} *p, {ctype} v, int order) {{
  {ctype} old=*p;
  if (order != 5) abi_error=1;
  ++calls; *p=({ctype})({expr}); return old;
}}''')
    # CAS-loop calls use seq_cst/seq_cst; explicit probes use acq_rel/acquire.
    HELPERS.append(f'''_Bool rt_cas{width}({ctype} *p, {ctype} *expected,
    {ctype} desired, int success, int failure)
  __asm__("__atomic_compare_exchange_{suffix}");
_Bool rt_cas{width}({ctype} *p, {ctype} *expected,
    {ctype} desired, int success, int failure) {{
  if (!((success==5 && failure==5) || (success==4 && failure==2))) abi_error=1;
  ++calls;
  if (*p==*expected) {{ *p=desired; return 1; }}
  *expected=*p; return 0;
}}''')
    for what, resultty, extract in [('old', ty, 0), ('ok', 'i1', 1)]:
        IR.append(f'''define {resultty} @cas_{what}{width}(ptr %p, {ty} %e, {ty} %v) {{
  %pair = cmpxchg ptr %p, {ty} %e, {ty} %v acq_rel acquire, align {size}
  %r = extractvalue {{ {ty}, i1 }} %pair, {extract}
  ret {resultty} %r
}}''')
        ret = f'u{width}' if what == 'old' else '_Bool'
        HEADER.append(f'extern {ret} cas_{what}{width}(u{width} *, u{width}, u{width});')
    MAIN.append(f'''cell{width}=7;
if (cas_old{width}(&cell{width},7,9)!=7 || cell{width}!=9) return 33;
if (cas_old{width}(&cell{width},7,11)!=9 || cell{width}!=9) return 33;
if (!cas_ok{width}(&cell{width},9,13) || cell{width}!=13) return 33;
if (cas_ok{width}(&cell{width},9,15) || cell{width}!=13) return 33;''')

# Exercise generic calls when alignment is insufficient for sized helpers.
for width in (32, 64):
    size = width // 8
    IR.append(f"""define i{width} @unaligned_add{width}(ptr %p, i{width} %v) {{
  %r = atomicrmw add ptr %p, i{width} %v seq_cst, align 2
  ret i{width} %r
}}""")
    HEADER.append(f'extern u{width} unaligned_add{width}(u{width} *, u{width});')
    MAIN.append(f'cell{width}=7; if (unaligned_add{width}(&cell{width},9)!=7 || cell{width}!=16) return 33;')

HELPERS.append(r"""
void rt_load(unsigned size, void *p, void *out, int order) __asm__("__atomic_load");
void rt_load(unsigned size, void *p, void *out, int order) {
  unsigned i;
  if (order!=0 && order!=2 && order!=5) abi_error=1;
  ++calls;
  for (i=0;i<size;++i) ((unsigned char *)out)[i]=((unsigned char *)p)[i];
}
_Bool rt_cas(unsigned size, void *p, void *expected, void *desired,
             int success, int failure) __asm__("__atomic_compare_exchange");
_Bool rt_cas(unsigned size, void *p, void *expected, void *desired,
             int success, int failure) {
  unsigned i; _Bool equal=1;
  if (success!=5 || failure!=5) abi_error=1;
  ++calls;
  for (i=0;i<size;++i)
    if (((unsigned char *)p)[i]!=((unsigned char *)expected)[i]) equal=0;
  for (i=0;i<size;++i) {
    if (equal) ((unsigned char *)p)[i]=((unsigned char *)desired)[i];
    else ((unsigned char *)expected)[i]=((unsigned char *)p)[i];
  }
  return equal;
}
""")

Path('operations.ll').write_text('\n'.join(IR) + '\n')
Path('helpers.c').write_text('\n'.join(HELPERS) + '\n')
Path('check.c').write_text('\n'.join(HEADER) + '\nint test_main(void) { int i;\n' +
                          '\n'.join(MAIN) + '\nreturn abi_error ? 33 : 16; }\n')
