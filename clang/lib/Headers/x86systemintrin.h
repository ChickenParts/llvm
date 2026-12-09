/*===---- x86systemintrin.h - X86 system intrinsics -----------------------===
 *
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 *
 *===-----------------------------------------------------------------------===
 */

#ifndef __X86SYSTEMINTRIN_H
#define __X86SYSTEMINTRIN_H

#if !defined(__i386__) && !defined(__x86_64__)
#error "This header is only supported when targeting X86"
#endif

#define __X86_SYSTEM_FN_ATTRS __attribute__((__always_inline__, __nodebug__))

/// Clears the interrupt flag with a CLI instruction.
static __inline__ void __X86_SYSTEM_FN_ATTRS x86_cli(void) {
  __builtin_x86_cli();
}

/// Sets the interrupt flag with an STI instruction.
static __inline__ void __X86_SYSTEM_FN_ATTRS x86_sti(void) {
  __builtin_x86_sti();
}

/// Reads an unsigned byte from an X86 I/O port.
///
/// The port argument is 16 bits. Constant ports in the range 0 through 255
/// use the immediate-port instruction; other ports are read through DX.
static __inline__ unsigned char __X86_SYSTEM_FN_ATTRS
x86_inb(unsigned short __port) {
  return __builtin_x86_inb(__port);
}

/// Reads an unsigned word from an X86 I/O port.
static __inline__ unsigned short __X86_SYSTEM_FN_ATTRS
x86_inw(unsigned short __port) {
  return __builtin_x86_inw(__port);
}

/// Reads an unsigned doubleword from an X86 I/O port.
static __inline__ unsigned int __X86_SYSTEM_FN_ATTRS
x86_inl(unsigned short __port) {
  return __builtin_x86_inl(__port);
}

/// Writes an unsigned byte to an X86 I/O port.
static __inline__ void __X86_SYSTEM_FN_ATTRS x86_outb(unsigned short __port,
                                                      unsigned char __value) {
  __builtin_x86_outb(__port, __value);
}

/// Writes an unsigned word to an X86 I/O port.
static __inline__ void __X86_SYSTEM_FN_ATTRS x86_outw(unsigned short __port,
                                                      unsigned short __value) {
  __builtin_x86_outw(__port, __value);
}

/// Writes an unsigned doubleword to an X86 I/O port.
static __inline__ void __X86_SYSTEM_FN_ATTRS x86_outl(unsigned short __port,
                                                      unsigned int __value) {
  __builtin_x86_outl(__port, __value);
}

#if defined(__i386__) && !defined(__ia16__)
/// Reads the visible DS selector.
static __inline__ unsigned short __X86_SYSTEM_FN_ATTRS x86_read_ds(void) {
  return __builtin_x86_read_ds();
}

/// Reads the visible ES selector.
static __inline__ unsigned short __X86_SYSTEM_FN_ATTRS x86_read_es(void) {
  return __builtin_x86_read_es();
}

/// Reads the visible SS selector.
static __inline__ unsigned short __X86_SYSTEM_FN_ATTRS x86_read_ss(void) {
  return __builtin_x86_read_ss();
}

#if !__STDC_HOSTED__
/// Stores a byte through selector:offset, restoring ES before returning.
static __inline__ void __X86_SYSTEM_FN_ATTRS
x86_store_es8(unsigned short __selector, unsigned int __offset,
              unsigned char __value) {
  __builtin_x86_store_es8(__selector, __offset, __value);
}

/// Stores a word through selector:offset, restoring ES before returning.
static __inline__ void __X86_SYSTEM_FN_ATTRS
x86_store_es16(unsigned short __selector, unsigned int __offset,
               unsigned short __value) {
  __builtin_x86_store_es16(__selector, __offset, __value);
}

/// Stores a doubleword through selector:offset, restoring ES before returning.
static __inline__ void __X86_SYSTEM_FN_ATTRS
x86_store_es32(unsigned short __selector, unsigned int __offset,
               unsigned int __value) {
  __builtin_x86_store_es32(__selector, __offset, __value);
}
#endif
#endif

#undef __X86_SYSTEM_FN_ATTRS

#endif /* __X86SYSTEMINTRIN_H */
