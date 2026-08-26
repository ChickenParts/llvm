#!/usr/bin/env python3
"""Apply the IA-16 far-call and baseline intrinsic dogfood unblock slice."""
from __future__ import annotations

from pathlib import Path


def read(path: str) -> str:
    return Path(path).read_text(encoding="utf-8")


def write(path: str, text: str) -> None:
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text(text, encoding="utf-8")


def replace_once(text: str, old: str, new: str, path: str) -> str:
    count = text.count(old)
    if count != 1:
        raise SystemExit(f"{path}: expected exactly one replacement site, found {count}")
    return text.replace(old, new, 1)


def create_new(path: str, text: str) -> None:
    target = Path(path)
    if target.exists():
        raise SystemExit(f"{path}: refusing to replace an existing file")
    write(path, text)


# Wire the existing address-space classifier into call lowering. Full-width
# indirect code pointers are copied to a volatile four-byte near temporary and
# selected through the existing FARCALL16m m16:16 pattern. The volatile bridge
# is intentional: forwarding the i32 store into the i16 carrier load would lose
# the segment half before instruction selection.
path = "llvm/lib/Target/X86/X86ISelLoweringCall.cpp"
text = read(path)
text = replace_once(
    text,
    '#include "X86ISelLowering.h"\n',
    '#include "X86ISelLowering.h"\n#include "X86IA16CallUtils.h"\n',
    path,
)
text = replace_once(
    text,
    "  const auto *CB                        = CLI.CB;\n\n"
    "  MachineFunction &MF = DAG.getMachineFunction();\n",
    "  const auto *CB                        = CLI.CB;\n\n"
    "  MachineFunction &MF = DAG.getMachineFunction();\n"
    "  const bool IsIA16FarCall =\n"
    "      Subtarget.is16Bit() &&\n"
    "      ((CB && isIA16FarCall(*CB)) ||\n"
    "       CallConv == CallingConv::X86_Far16);\n"
    "  const bool IsDirectIA16FarCall =\n"
    "      IsIA16FarCall &&\n"
    "      (Callee->getOpcode() == ISD::GlobalAddress ||\n"
    "       Callee->getOpcode() == ISD::ExternalSymbol);\n",
    path,
)
text = replace_once(
    text,
    "  // Build a sequence of copy-to-reg nodes chained together with token chain\n"
    "  // and glue operands which copy the outgoing args into registers.\n"
    "  SDValue InGlue;\n",
    "  // A full IA-16 far function pointer is a 16:16 value, while the generic\n"
    "  // X86farcall memory pattern carries only the address of its m16:16\n"
    "  // operand. Preserve both words in a near stack temporary, then use a\n"
    "  // volatile i16 load solely as the pattern carrier. FARCALL16m reads all\n"
    "  // four bytes; volatility prevents DAG forwarding from replacing the\n"
    "  // carrier with the low offset word and silently dropping the segment.\n"
    "  if (IsIA16FarCall && !IsDirectIA16FarCall &&\n"
    "      Callee.getValueType() == MVT::i32) {\n"
    "    SDValue FarCalleeSlot = DAG.CreateStackTemporary(MVT::i32, Align(2));\n"
    "    MachinePointerInfo PtrInfo = MachinePointerInfo::getUnknownStack(MF);\n"
    "    Chain = DAG.getStore(Chain, dl, Callee, FarCalleeSlot, PtrInfo,\n"
    "                         Align(2), MachineMemOperand::MOVolatile);\n"
    "    Callee = DAG.getLoad(MVT::i16, dl, Chain, FarCalleeSlot, PtrInfo,\n"
    "                         Align(2), MachineMemOperand::MOVolatile);\n"
    "    Chain = Callee.getValue(1);\n"
    "  }\n\n"
    "  // Build a sequence of copy-to-reg nodes chained together with token chain\n"
    "  // and glue operands which copy the outgoing args into registers.\n"
    "  SDValue InGlue;\n",
    path,
)
text = replace_once(
    text,
    "  } else if (CallConv == CallingConv::X86_Far16) {\n"
    "    Chain = DAG.getNode(X86ISD::FARCALL, dl, NodeTys, Ops);\n",
    "  } else if (IsIA16FarCall) {\n"
    "    Chain = DAG.getNode(X86ISD::FARCALL, dl, NodeTys, Ops);\n",
    path,
)
write(path, text)


# Make Clang's portable <intrin.h> dispatcher select the IA-16 implementation
# before the Windows-only compatibility path.
path = "clang/lib/Headers/intrin.h"
text = read(path)
text = replace_once(
    text,
    "/* Only include this if compiling for windows */\n"
    "#ifndef _MSC_VER\n"
    "#include_next <intrin.h>\n"
    "#else\n",
    "/* IA-16 uses Clang's native retro-x86 intrinsic surface on every host. */\n"
    "#if defined(__ia16__) || defined(__IA16__)\n"
    "#include <ia16intrin.h>\n"
    "#elif !defined(_MSC_VER)\n"
    "#include_next <intrin.h>\n"
    "#else\n",
    path,
)
write(path, text)


# Expose the already-lowered baseline builtins through normal public headers,
# and add the small set of architectural helpers that system projects otherwise
# have to duplicate in inline assembly.
path = "clang/lib/Headers/ia16intrin.h"
text = read(path)
old_attrs = """#define __IA16_I486_FN_ATTRS \\
  __attribute__((__always_inline__, __nodebug__, __target__(\"arch=i486\")))
#define __IA16_PENTIUM_FN_ATTRS \\
  __attribute__((__always_inline__, __nodebug__, __target__(\"arch=pentium\")))
"""
new_attrs = """#define __IA16_BASE_FN_ATTRS \\
  __attribute__((__always_inline__, __nodebug__))
#define __IA16_I386_FN_ATTRS \\
  __attribute__((__always_inline__, __nodebug__, __target__(\"arch=i386\")))
#define __IA16_I486_FN_ATTRS \\
  __attribute__((__always_inline__, __nodebug__, __target__(\"arch=i486\")))
#define __IA16_PENTIUM_FN_ATTRS \\
  __attribute__((__always_inline__, __nodebug__, __target__(\"arch=pentium\")))

/* Immediate software interrupts must remain macros so Clang can enforce the
 * architectural imm8 requirement at the call site. */
#ifndef __ia16_int
#define __ia16_int(__vector) \\
  __builtin_ia16_int((unsigned char)(__vector))
#endif

static __inline__ void __IA16_BASE_FN_ATTRS __ia16_cli(void) {
  __builtin_ia16_cli();
}
static __inline__ void __IA16_BASE_FN_ATTRS __ia16_sti(void) {
  __builtin_ia16_sti();
}
static __inline__ void __IA16_BASE_FN_ATTRS __ia16_hlt(void) {
  __builtin_ia16_hlt();
}
static __inline__ unsigned char __IA16_BASE_FN_ATTRS
__ia16_inb(unsigned short __port) {
  return __builtin_ia16_inb(__port);
}
static __inline__ unsigned short __IA16_BASE_FN_ATTRS
__ia16_inw(unsigned short __port) {
  return __builtin_ia16_inw(__port);
}
static __inline__ void __IA16_BASE_FN_ATTRS
__ia16_outb(unsigned short __port, unsigned char __value) {
  __builtin_ia16_outb(__port, __value);
}
static __inline__ void __IA16_BASE_FN_ATTRS
__ia16_outw(unsigned short __port, unsigned short __value) {
  __builtin_ia16_outw(__port, __value);
}

static __inline__ void __IA16_BASE_FN_ATTRS __ia16_nop(void) {
  __asm__ volatile(\"nop\");
}
static __inline__ void __IA16_BASE_FN_ATTRS __ia16_cld(void) {
  __asm__ volatile(\"cld\" : : : \"cc\");
}
static __inline__ void __IA16_BASE_FN_ATTRS __ia16_std(void) {
  __asm__ volatile(\"std\" : : : \"cc\");
}
static __inline__ void __IA16_BASE_FN_ATTRS __ia16_compiler_barrier(void) {
  __asm__ volatile(\"\" : : : \"memory\");
}

static __inline__ unsigned short __IA16_BASE_FN_ATTRS
__ia16_read_flags(void) {
  unsigned short __value;
  __asm__ volatile(\"pushfw\\n\\tpopw %0\" : \"=r\"(__value) : : \"memory\");
  return __value;
}
static __inline__ void __IA16_BASE_FN_ATTRS
__ia16_write_flags(unsigned short __value) {
  __asm__ volatile(\"pushw %0\\n\\tpopfw\" : : \"r\"(__value) : \"cc\", \"memory\");
}
static __inline__ unsigned short __IA16_BASE_FN_ATTRS __ia16_irq_save(void) {
  unsigned short __flags = __ia16_read_flags();
  __ia16_cli();
  return __flags;
}
static __inline__ void __IA16_BASE_FN_ATTRS
__ia16_irq_restore(unsigned short __flags) {
  __ia16_write_flags(__flags);
}

#define __IA16_READ_SEGMENT(__name, __segment)                               \\
  static __inline__ unsigned short __IA16_BASE_FN_ATTRS __name(void) {       \\
    unsigned short __value;                                                  \\
    __asm__ volatile(\"movw %%\" __segment \", %0\" : \"=r\"(__value));       \\
    return __value;                                                          \\
  }
#define __IA16_WRITE_SEGMENT(__name, __segment)                              \\
  static __inline__ void __IA16_BASE_FN_ATTRS __name(unsigned short __value) { \\
    __asm__ volatile(\"movw %0, %%\" __segment : : \"r\"(__value) : \"memory\"); \\
  }

__IA16_READ_SEGMENT(__ia16_read_cs, \"cs\")
__IA16_READ_SEGMENT(__ia16_read_ds, \"ds\")
__IA16_READ_SEGMENT(__ia16_read_es, \"es\")
__IA16_READ_SEGMENT(__ia16_read_ss, \"ss\")
__IA16_WRITE_SEGMENT(__ia16_write_ds, \"ds\")
__IA16_WRITE_SEGMENT(__ia16_write_es, \"es\")

#undef __IA16_WRITE_SEGMENT
#undef __IA16_READ_SEGMENT

/* Far-pointer construction and decomposition are target builtins rather than
 * integer casts so that the segment:offset representation stays explicit. */
#ifndef __ia16_mkfp
#define __ia16_mkfp(__segment, __offset) \\
  __builtin_ia16_mkfp((unsigned short)(__segment), (unsigned short)(__offset))
#endif
#ifndef __ia16_segment
#define __ia16_segment(__pointer) __builtin_ia16_segment(__pointer)
#endif
#ifndef __ia16_offset
#define __ia16_offset(__pointer) __builtin_ia16_offset(__pointer)
#endif

/* 80386 operations bridge architectural 32-bit registers through memory. IA-16
 * intentionally does not make GR32 a general C register class. */
static __inline__ __ia16_u32 __IA16_I386_FN_ATTRS
__ia16_inl(unsigned short __port) {
  __ia16_u32 __value;
  __asm__ volatile(\"movw %1, %%dx\\n\\tinl %%dx, %%eax\\n\\tmovl %%eax, %0\"
                   : \"=m\"(__value)
                   : \"rm\"(__port)
                   : \"eax\", \"dx\", \"memory\");
  return __value;
}
static __inline__ void __IA16_I386_FN_ATTRS
__ia16_outl(unsigned short __port, __ia16_u32 __value) {
  __asm__ volatile(\"movw %0, %%dx\\n\\tmovl %1, %%eax\\n\\toutl %%eax, %%dx\"
                   :
                   : \"rm\"(__port), \"m\"(__value)
                   : \"eax\", \"dx\", \"memory\");
}

#define __IA16_READ_CONTROL(__name, __register)                              \\
  static __inline__ __ia16_u32 __IA16_I386_FN_ATTRS __name(void) {          \\
    __ia16_u32 __value;                                                      \\
    __asm__ volatile(\"movl %%\" __register \", %%eax\\n\\tmovl %%eax, %0\"   \\
                     : \"=m\"(__value) : : \"eax\");                         \\
    return __value;                                                          \\
  }
#define __IA16_WRITE_CONTROL(__name, __register)                             \\
  static __inline__ void __IA16_I386_FN_ATTRS __name(__ia16_u32 __value) {  \\
    __asm__ volatile(\"movl %0, %%eax\\n\\tmovl %%eax, %%\" __register         \\
                     : : \"m\"(__value) : \"eax\", \"memory\");             \\
  }

__IA16_READ_CONTROL(__ia16_read_cr0, \"cr0\")
__IA16_READ_CONTROL(__ia16_read_cr2, \"cr2\")
__IA16_READ_CONTROL(__ia16_read_cr3, \"cr3\")
__IA16_WRITE_CONTROL(__ia16_write_cr0, \"cr0\")
__IA16_WRITE_CONTROL(__ia16_write_cr2, \"cr2\")
__IA16_WRITE_CONTROL(__ia16_write_cr3, \"cr3\")

#undef __IA16_WRITE_CONTROL
#undef __IA16_READ_CONTROL

static __inline__ void __IA16_I386_FN_ATTRS __ia16_clts(void) {
  __asm__ volatile(\"clts\" : : : \"memory\");
}

#define __IA16_READ_386_SEGMENT(__name, __segment)                           \\
  static __inline__ unsigned short __IA16_I386_FN_ATTRS __name(void) {       \\
    unsigned short __value;                                                  \\
    __asm__ volatile(\"movw %%\" __segment \", %0\" : \"=r\"(__value));       \\
    return __value;                                                          \\
  }
#define __IA16_WRITE_386_SEGMENT(__name, __segment)                          \\
  static __inline__ void __IA16_I386_FN_ATTRS __name(unsigned short __value) { \\
    __asm__ volatile(\"movw %0, %%\" __segment : : \"r\"(__value) : \"memory\"); \\
  }

__IA16_READ_386_SEGMENT(__ia16_read_fs, \"fs\")
__IA16_READ_386_SEGMENT(__ia16_read_gs, \"gs\")
__IA16_WRITE_386_SEGMENT(__ia16_write_fs, \"fs\")
__IA16_WRITE_386_SEGMENT(__ia16_write_gs, \"gs\")

#undef __IA16_WRITE_386_SEGMENT
#undef __IA16_READ_386_SEGMENT

static __inline__ void __IA16_I486_FN_ATTRS __ia16_invd(void) {
  __asm__ volatile(\"invd\" : : : \"memory\");
}
static __inline__ void __IA16_I486_FN_ATTRS __ia16_wbinvd(void) {
  __asm__ volatile(\"wbinvd\" : : : \"memory\");
}
static __inline__ void __IA16_I486_FN_ATTRS
__ia16_invlpg(const void *__address) {
  __asm__ volatile(\"invlpg %0\"
                   :
                   : \"m\"(*(const volatile unsigned char *)__address)
                   : \"memory\");
}
"""
text = replace_once(text, old_attrs, new_attrs, path)

compat_anchor = """/* Familiar Clang/MSVC-style spellings. Because IA-16 int is 16 bits, CPUID
 * output arrays must contain four __ia16_u32 (unsigned long) lanes rather than
 * four unsigned-int lanes. The temporary pointer evaluates the array argument
 * once and deliberately leaves incompatible 16-bit arrays diagnosable. */
"""
compat = """/* Familiar low-level spellings used by Microsoft, Watcom, and retro
 * system code. Keep the canonical __ia16_* names available as well. */
#ifndef _disable
#define _disable() __ia16_cli()
#endif
#ifndef _enable
#define _enable() __ia16_sti()
#endif
#ifndef __halt
#define __halt() __ia16_hlt()
#endif
#ifndef __nop
#define __nop() __ia16_nop()
#endif
#ifndef _ReadWriteBarrier
#define _ReadWriteBarrier() __ia16_compiler_barrier()
#endif
#ifndef __inbyte
#define __inbyte(__port) __ia16_inb((unsigned short)(__port))
#endif
#ifndef __inword
#define __inword(__port) __ia16_inw((unsigned short)(__port))
#endif
#ifndef __indword
#define __indword(__port) __ia16_inl((unsigned short)(__port))
#endif
#ifndef __outbyte
#define __outbyte(__port, __value) \\
  __ia16_outb((unsigned short)(__port), (unsigned char)(__value))
#endif
#ifndef __outword
#define __outword(__port, __value) \\
  __ia16_outw((unsigned short)(__port), (unsigned short)(__value))
#endif
#ifndef __outdword
#define __outdword(__port, __value) \\
  __ia16_outl((unsigned short)(__port), (__ia16_u32)(__value))
#endif
#ifndef __readeflags
#define __readeflags() __ia16_read_flags()
#endif
#ifndef __writeeflags
#define __writeeflags(__value) __ia16_write_flags((unsigned short)(__value))
#endif
#ifndef __readcr0
#define __readcr0() __ia16_read_cr0()
#endif
#ifndef __readcr2
#define __readcr2() __ia16_read_cr2()
#endif
#ifndef __readcr3
#define __readcr3() __ia16_read_cr3()
#endif
#ifndef __writecr0
#define __writecr0(__value) __ia16_write_cr0((__ia16_u32)(__value))
#endif
#ifndef __writecr2
#define __writecr2(__value) __ia16_write_cr2((__ia16_u32)(__value))
#endif
#ifndef __writecr3
#define __writecr3(__value) __ia16_write_cr3((__ia16_u32)(__value))
#endif

""" + compat_anchor
text = replace_once(text, compat_anchor, compat, path)
text = replace_once(
    text,
    "#undef __IA16_PENTIUM_FN_ATTRS\n#undef __IA16_I486_FN_ATTRS\n",
    "#undef __IA16_PENTIUM_FN_ATTRS\n#undef __IA16_I486_FN_ATTRS\n"
    "#undef __IA16_I386_FN_ATTRS\n#undef __IA16_BASE_FN_ATTRS\n",
    path,
)
write(path, text)


create_new(
    "llvm/test/CodeGen/X86/ia16/far-call-address-spaces.ll",
    r'''; REQUIRES: x86-registered-target
; RUN: llc -mtriple=ia16-none-elf -mabi=small -O0 %s -o - | FileCheck %s --check-prefixes=COMMON,SMALL
; RUN: llc -mtriple=ia16-none-elf -mabi=medium -O0 %s -o - | FileCheck %s --check-prefixes=COMMON,MEDIUM
; RUN: llc -mtriple=ia16-none-elf -mabi=large -O2 %s -o - | FileCheck %s --check-prefixes=COMMON,LARGE
;
; Code distance belongs to the called operand's address space, not to its
; argument-placement convention. AS6 is always far; model-dependent program
; AS1 is near in small and far in medium/large.

target triple = "ia16-none-elf"

declare void @far_external(i16) addrspace(6)
declare void @program_external(i16) addrspace(1)

; COMMON-LABEL: call_far_direct:
; COMMON: lcallw $0, $far_external
; COMMON: retw
define void @call_far_direct(i16 %value) {
  call addrspace(6) void @far_external(i16 %value)
  ret void
}

; COMMON-LABEL: call_far_indirect:
; COMMON: lcallw *
; COMMON: retw
define void @call_far_indirect(ptr addrspace(6) %callee, i16 %value) {
  call addrspace(6) void %callee(i16 %value)
  ret void
}

; COMMON-LABEL: far_definition:
; COMMON: lretw
define void @far_definition() addrspace(6) {
  ret void
}

; SMALL-LABEL: call_program_direct:
; SMALL: callw program_external
; SMALL-NOT: lcallw
; MEDIUM-LABEL: call_program_direct:
; MEDIUM: lcallw $0, $program_external
; LARGE-LABEL: call_program_direct:
; LARGE: lcallw $0, $program_external
define void @call_program_direct(i16 %value) {
  call addrspace(1) void @program_external(i16 %value)
  ret void
}

; SMALL-LABEL: call_program_indirect:
; SMALL: callw *
; SMALL-NOT: lcallw
; MEDIUM-LABEL: call_program_indirect:
; MEDIUM: lcallw *
; LARGE-LABEL: call_program_indirect:
; LARGE: lcallw *
define void @call_program_indirect(ptr addrspace(1) %callee, i16 %value) {
  call addrspace(1) void %callee(i16 %value)
  ret void
}
''',
)

create_new(
    "clang/test/CodeGen/X86/ia16-basic-intrin.c",
    r'''// REQUIRES: x86-registered-target
// RUN: split-file %s %t
// RUN: %clang -target ia16-none-elf -mcpu=8086 -O2 -S %t/base.c -o - | FileCheck %s --check-prefix=BASE
// RUN: %clang -target ia16-none-elf -mcpu=80386 -O2 -S %t/i386.c -o - | FileCheck %s --check-prefix=I386
// RUN: %clang -target ia16-none-elf -mcpu=80486 -O2 -S %t/i486.c -o - | FileCheck %s --check-prefix=I486
// RUN: %clang -target ia16-none-elf -mcpu=8086 -fsyntax-only -Werror %t/dispatch.c
// RUN: not %clang -target ia16-none-elf -mcpu=8086 -fsyntax-only %t/nonconstant-int.c 2>&1 | FileCheck %s --check-prefix=IMM

// BASE-LABEL: interrupt_21:
// BASE: int $33
// BASE-LABEL: interrupt_control:
// BASE: cli
// BASE: sti
// BASE: hlt
// BASE-LABEL: port_bytes_words:
// BASE: inb
// BASE: inw
// BASE: outb
// BASE: outw
// BASE-LABEL: flags_round_trip:
// BASE: pushfw
// BASE: popw
// BASE: pushw
// BASE: popfw
// BASE-LABEL: segment_round_trip:
// BASE: movw %ds
// BASE: movw {{.*}}, %es
// BASE-LABEL: compatibility_names:
// BASE: cli
// BASE: sti
// BASE: hlt
// BASE: nop

// I386-LABEL: port_dword:
// I386: inl
// I386: outl
// I386-LABEL: control_registers:
// I386: movl %cr0, %eax
// I386: movl %eax, %cr3
// I386: clts
// I386-LABEL: extended_segments:
// I386: movw %fs
// I386: movw {{.*}}, %gs

// I486-LABEL: cache_and_tlb:
// I486: invd
// I486: wbinvd
// I486: invlpg

// IMM: error: argument to '__builtin_ia16_int' must be a constant integer

//--- base.c
#include <intrin.h>

void interrupt_21(void) { __ia16_int(0x21); }

void interrupt_control(void) {
  __ia16_cli();
  __ia16_sti();
  __ia16_hlt();
}

unsigned short port_bytes_words(unsigned short port, unsigned char byte,
                                unsigned short word) {
  unsigned short result = __ia16_inb(port);
  result ^= __ia16_inw(port);
  __ia16_outb(port, byte);
  __ia16_outw(port, word);
  return result;
}

unsigned short flags_round_trip(void) {
  unsigned short flags = __ia16_read_flags();
  __ia16_write_flags(flags);
  return flags;
}

unsigned short segment_round_trip(unsigned short value) {
  unsigned short old = __ia16_read_ds();
  __ia16_write_es(value);
  return old;
}

void compatibility_names(unsigned short port) {
  _disable();
  _enable();
  __halt();
  __nop();
  __outbyte(port, __inbyte(port));
}

//--- i386.c
#include <x86intrin.h>

__ia16_u32 port_dword(unsigned short port, __ia16_u32 value) {
  __ia16_u32 result = __ia16_inl(port);
  __ia16_outl(port, value);
  return result;
}

__ia16_u32 control_registers(__ia16_u32 value) {
  __ia16_u32 old = __ia16_read_cr0();
  __ia16_write_cr3(value);
  __ia16_clts();
  return old;
}

unsigned short extended_segments(unsigned short value) {
  unsigned short old = __ia16_read_fs();
  __ia16_write_gs(value);
  return old;
}

//--- i486.c
#include <ia16intrin.h>

void cache_and_tlb(const void *address) {
  __ia16_invd();
  __ia16_wbinvd();
  __ia16_invlpg(address);
}

//--- dispatch.c
#include <intrin.h>
#include <x86intrin.h>

void dispatch_probe(void) {
  __ia16_cli();
  __ia16_sti();
}

//--- nonconstant-int.c
#include <ia16intrin.h>
void bad_interrupt(unsigned char vector) { __ia16_int(vector); }
''',
)
