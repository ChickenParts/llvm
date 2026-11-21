# IA-16 Calling Conventions

The IA-16 backend supports stack-based C calls, stack-based Pascal and
stdcall calls, and the Open Watcom register convention. Internal LLVM
`fastcc` functions use the same IA-16 register argument assignment as
`__watcall`, which lets Clang reduce the cost of calls between internal
functions without changing the C calling convention at external boundaries.

## Register arguments

Both `__watcall` and IA-16 `fastcc` assign scalar 16-bit words to the first
available register in this order: AX, DX, BX, CX. A 32-bit integer or far data
pointer uses a complete AX:DX or BX:CX pair when one is available. A 64-bit
integer uses the Watcom four-register layout when all four registers are free.
Multiword arguments are kept together. If the required register group is not
available, that argument and the remaining argument suffix are passed on the
stack. Floating-point arguments remain stack-passed.

The callee removes the stack-passed suffix on return. When every argument is
in registers, the callee uses a plain near or far return. A far function call
uses the far call instruction and retains the far return address while applying
the same stack-suffix cleanup rule.

## Selecting a translation-unit default

Use `-fdefault-calling-conv=watcall` to select the Watcom register convention
for nonvariadic function declarations, definitions, and calls in a translation
unit's free functions:

```sh
clang --target=ia16-pc-msdos -mmemory-model=small \
  -fdefault-calling-conv=watcall -c source.c
```

Variadic functions continue to use the target's C convention so their
arguments remain available to `va_start` and `va_arg`. Use the same default
for translation units that exchange declarations using this convention, or
write `__watcall` on shared declarations to make the ABI visible in the source.
Mark functions that cross into a C-convention runtime with `__cdecl`; for
example, a DOS program using this option must keep `main` on the startup C ABI.

`-mrtd` and `-fdefault-calling-conv=stdcall` select the IA-16 stdcall
convention. It remains stack-based and the callee removes the stack arguments;
it does not select register arguments.

The x86-32 `-mregparm=N` option is not defined for IA-16 and is diagnosed as
unsupported. Use `-fdefault-calling-conv=watcall` or the explicit `__watcall`
attribute when the Watcom register ABI is intended.

## Internal `fastcc`

On IA-16, LLVM `fastcc` uses the same argument register order, multiword
allocation, spills, and stack-suffix cleanup as `__watcall`. The backend also
models the argument and result registers as call clobbers and preserves unused
argument registers across a call. FastISel routes IA-16 `fastcc` calls through
SelectionDAG so calls use that dynamic register mask. FastCC remains an LLVM
internal convention; use the explicit WatCall convention for interfaces that
must match Watcom code or other translation units.
