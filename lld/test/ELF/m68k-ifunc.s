# REQUIRES: m68k
# RUN: split-file %s %t
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %t/defs.s -o %t/defs.o
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %t/plt.s -o %t/plt.o
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %t/got.s -o %t/got.o
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %t/direct.s -o %t/direct.o
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %t/local.s -o %t/local.o
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %t/preempt.s -o %t/preempt.o
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %t/bounds.s -o %t/bounds.o
# RUN: llvm-mc -triple=m68k -mcpu=M68020 -filetype=obj %t/eh.s -o %t/eh.o
# RUN: not ld.lld -shared %t/defs.o %t/plt.o -o /dev/null 2>&1 | FileCheck %s
# RUN: not ld.lld -pie %t/defs.o %t/got.o -o /dev/null 2>&1 | FileCheck %s
# RUN: not ld.lld %t/defs.o %t/direct.o -o /dev/null 2>&1 | FileCheck %s
# RUN: not ld.lld %t/local.o -o /dev/null 2>&1 | FileCheck %s
# RUN: ld.lld -m m68kchickenos -shared %t/defs.o %t/plt.o -o %t.so
# RUN: llvm-readelf -x .rela.dyn %t.so | FileCheck %s --check-prefix=PRIVATE
# RUN: llvm-readelf -x .iplt %t.so | FileCheck %s --check-prefix=IPLT
# RUN: ld.lld -m m68kchickenos -pie --no-dynamic-linker -e 0 %t/local.o -o %t.pie
# RUN: llvm-readelf -d -x .rela.dyn %t.pie | FileCheck %s --check-prefix=PIE
# RUN: ld.lld -m m68kchickenos -static -e 0 %t/local.o -o %t.static
# RUN: llvm-readelf -x .rela.dyn %t.static | FileCheck %s --check-prefix=PRIVATE
# RUN: ld.lld -m m68kchickenos -static -e 0 %t/local.o %t/bounds.o -o %t.bounds
# RUN: llvm-readelf -s %t.bounds | FileCheck %s --check-prefix=BOUNDS
# RUN: ld.lld -m m68kchickenos -shared %t/defs.o %t/got.o %t/direct.o -o %t.refs.so
# RUN: llvm-readelf -r -s %t.refs.so | FileCheck %s --check-prefix=REFS
# RUN: not ld.lld -m m68kelf -shared %t/preempt.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=GENERIC
# RUN: ld.lld -m m68kchickenos -shared %t/preempt.o -o %t.preempt.so
# RUN: llvm-readelf -r %t.preempt.so | FileCheck %s --check-prefix=PREEMPT
# RUN: not ld.lld -m m68kchickenos -z notext -z ifunc-noplt -shared %t/defs.o %t/direct.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=NOPLT
# RUN: not ld.lld -m m68kchickenos --pack-dyn-relocs=android -shared %t/defs.o %t/plt.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=ANDROID
# RUN: not ld.lld -m m68kelf -shared %t/eh.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=CHECK
# RUN: not ld.lld -m m68kchickenos -z notext -z ifunc-noplt -shared %t/eh.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=NOPLT
# RUN: not ld.lld -m m68kchickenos --pack-dyn-relocs=android -shared %t/eh.o -o /dev/null 2>&1 | FileCheck %s --check-prefix=ANDROID
# RUN: ld.lld -m m68kchickenos -shared %t/eh.o -o %t.eh.so
# RUN: llvm-readelf -x .rela.dyn %t.eh.so | FileCheck %s --check-prefix=PRIVATE
# PRIVATE: {{0x[0-9a-f]+}} {{[0-9a-f]+}} 0000002b
# IPLT: {{0x[0-9a-f]+}} 4efb0171
# PIE: (RELA)
# PIE: {{0x[0-9a-f]+}} {{[0-9a-f]+}} 0000002b
# PREEMPT: R_68K_GLOB_DAT {{.*}} exported
# PREEMPT: R_68K_32 {{.*}} exported
# PREEMPT: R_68K_JMP_SLOT {{.*}} exported
# GENERIC: M68k does not support GNU IFUNC symbol exported
# NOPLT: M68k does not support -z ifunc-noplt
# ANDROID: M68k IFUNC does not support Android packed relocations
# BOUNDS: {{[0-9a-f]+}} 0 NOTYPE LOCAL HIDDEN {{[0-9]+}} __rela_iplt_start
# BOUNDS: {{[0-9a-f]+}} 0 NOTYPE LOCAL HIDDEN {{[0-9]+}} __rela_iplt_end
# REFS-COUNT-2: R_68K_RELATIVE
# REFS: FUNC LOCAL HIDDEN {{[0-9]+}} resolver
# CHECK: M68k does not support GNU IFUNC symbol resolver
#--- defs.s
.text
.hidden resolver
.globl resolver
.type resolver,@gnu_indirect_function
resolver: rts
#--- local.s
.text
.type resolver,@gnu_indirect_function
resolver: rts
 bsr.l resolver@PLT
#--- plt.s
.text
 bsr.l resolver@PLT
#--- preempt.s
.text
.globl exported
.type exported,@gnu_indirect_function
exported: rts
 bsr.l exported@PLT
 move.l (exported@GOTOFF,%a5),%d0
.data
.long exported
#--- got.s
.text
 move.l (resolver@GOTOFF,%a5),%d0
#--- direct.s
.data
.long resolver
#--- bounds.s
.data
.long __rela_iplt_start
.long __rela_iplt_end
#--- eh.s
.text
.globl resolver
.hidden resolver
.type resolver,@gnu_indirect_function
resolver: rts
.globl func
.type func,@function
func:
.cfi_startproc
.cfi_personality 0x1b, resolver
 rts
.cfi_endproc
