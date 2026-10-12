# REQUIRES: m68k
# RUN: yaml2obj %S/Inputs/m68k-scattered-relocations.yaml -o %t.o
# RUN: ld64.lld -arch m68k -static -e _main -o %t %t.o
# RUN: llvm-nm -n %t > %t.nm
# RUN: llvm-objdump --macho --section=__text --full-contents %t > %t.dump
# RUN: cat %t.nm %t.dump | FileCheck %s
# RUN: yaml2obj %S/Inputs/m68k-scattered-highbit.yaml -o %t.highbit.o
# RUN: ld64.lld -arch m68k -static -e _main -o %t.highbit %t.highbit.o
# RUN: llvm-nm -n %t.highbit > %t.highbit.nm
# RUN: llvm-objdump --macho --section=__text --full-contents %t.highbit > %t.highbit.dump
# RUN: cat %t.highbit.nm %t.highbit.dump | FileCheck %s --check-prefix=HIGH
# RUN: yaml2obj %S/Inputs/m68k-scattered-width16.yaml -o %t.width16.o
# RUN: ld64.lld -arch m68k -static -e _main -o %t.width16.low %t.width16.o
# RUN: llvm-nm -n %t.width16.low > %t.width16.low.nm
# RUN: llvm-objdump --macho --section=__text --full-contents %t.width16.low > %t.width16.low.dump
# RUN: cat %t.width16.low.nm %t.width16.low.dump | FileCheck %s --check-prefix=LOW16
# RUN: not ld64.lld -arch m68k -static -preload -segalign 0x10 -segaddr __TEXT 0x80000000 -e _main -o %t.width16.high %t.width16.o 2>&1 | FileCheck %s --check-prefix=HIGH16
# RUN: sed 's/^ *value: 0x1008$/            value: 0x9999/' %S/Inputs/m68k-scattered-relocations.yaml > %t.bad.yaml
# RUN: yaml2obj %t.bad.yaml -o %t.bad.o
# RUN: not ld64.lld -arch m68k -static -e _main -o %t.bad %t.bad.o 2>&1 | FileCheck %s --check-prefix=RANGE
# RUN: sed 's/address: 4/address: 6/' %S/Inputs/m68k-scattered-relocations.yaml > %t.bad-field.yaml
# RUN: yaml2obj %t.bad-field.yaml -o %t.bad-field.o
# RUN: not ld64.lld -arch m68k -static -e _main -o %t.bad-field %t.bad-field.o 2>&1 | FileCheck %s --check-prefix=FIELD
# RUN: yaml2obj %S/Inputs/m68k-scattered-filtered.yaml -o %t.filtered.o
# RUN: not ld64.lld -arch m68k -static -e _main -o %t.filtered %t.filtered.o 2>&1 | FileCheck %s --check-prefix=FILTERED
# RUN: yaml2obj %S/Inputs/m68k-scattered-zerofill.yaml -o %t.zerofill.o
# RUN: not ld64.lld -arch m68k -static -e _main -o %t.zerofill %t.zerofill.o 2>&1 | FileCheck %s --check-prefix=ZEROFILL

# The long PC-relative field contains (r_value + 3) - input P; the absolute
# field contains r_value + 3. Both scattered records name the __const address
# directly, and the linker must preserve the trailing addend after moving it.
# CHECK-DAG: [[#%x, MAIN:]] T _main
# CHECK-DAG: [[#%x, TARGET:]] S _target
# CHECK: Contents of section __TEXT,__text:
# CHECK-NEXT: {{ *}}{{[0-9a-f]+}} [[#%.8x, TARGET + 3 - MAIN]] [[#%.8x, TARGET + 3]]

# The HIGH fixture names the byte at target+2; its +3 addend resolves to +5.
# HIGH-DAG: [[#%x, HIGH_MAIN:]] T _main
# HIGH-DAG: [[#%x, HIGH_TARGET:]] S _target
# HIGH: Contents of section __TEXT,__text:
# HIGH-NEXT: {{ *}}{{[0-9a-f]+}} [[#%.8x, HIGH_TARGET + 5 - HIGH_MAIN]] [[#%.8x, HIGH_TARGET + 5]]

# LOW16-DAG: [[#%x, LOW16_TARGET:]] S _target
# LOW16: Contents of section __TEXT,__text:
# LOW16-NEXT: {{ *}}{{[0-9a-f]+}} [[#%.8x, LOW16_TARGET + 5]]
# HIGH16: error: {{.*}}relocation VANILLA is out of range: {{[0-9]+}} is not in [0, 65535]

# RANGE: error: {{.*}}M68k scattered relocation r_value 0x9999 is outside every input section
# FIELD: error: {{.*}}M68k scattered relocation address 0x6 is outside __TEXT,__text
# FILTERED: error: {{.*}}M68k scattered relocation r_value 0x2000 refers to an unsupported input section
# ZEROFILL: error: {{.*}}M68k scattered relocation source field is in virtual section __DATA,__bss
