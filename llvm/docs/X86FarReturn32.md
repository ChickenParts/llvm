# i386 far-return leaf

`[[clang::x86_far_return32]]` declares a freestanding i386 ELF function that
must be entered by a same-privilege 32-bit `LCALL`. The function has type
`void (void)` and must have an empty definition. Clang gives its function type
a foreign-only calling-convention identity, so neither direct calls nor casts
to an ordinary C function pointer can call it. Its address remains usable as
data for a caller that constructs a far call.

The compiler emits the function as a naked, non-inlined leaf containing only
`LRET32`. It does not create a stack frame or modify GPRs, segment registers,
or flags. The caller supplies the ordinary four-byte far return frame and
controls the stack descriptor width. The instruction consumes the 32-bit EIP
and CS frame and returns to that caller. Unwind tables are not supported for
this entry.

This interface is intended for a no-op procedure such as the save/restore
procedure returned to a 32-bit DPMI client. It cannot implement a procedure
whose body performs C work; such a function requires a separate far-call ABI.

Clang's CodeGen tests check the exact one-instruction body at `-O0` and `-Oz`,
and Sema tests cover the empty-body, signature, target, and foreign-call rules.
