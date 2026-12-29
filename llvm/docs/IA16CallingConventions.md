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

By default, a local `fastcc` function and all its direct callers use the
private 386 fast convention when every function has both `+16bit-mode` and
`+isa-386`, the signature contains only integer values up to 64 bits, and all
calls match the function type and ABI attributes. This uses native 32-bit
register arguments and results internally while retaining 16-bit code and
near calls. The pass leaves the ordinary calling convention in place if the
function's address escapes or any caller has a different CPU floor. It can be
disabled with `-mllvm -x86-ia16-internal-fast386-call-conv=false`. Public and
external functions keep the IA-16 boundary convention, including DX:AX
results and word-pair arguments. This promotion is independent of the private
call-clobber option below.

The private 386 convention preserves BX, SI, DI and BP as 16-bit registers.
Their upper halves are caller-clobbered, including across calls to other
private 386 functions that themselves call ordinary IA-16 functions.

## Opt-in private call clobbers

`-mllvm -x86-ia16-internal-call-conv` enables a late IA-16 proof pass that can
mark a narrower set of local calls as clobbering AX, BX, CX, and DX. It does not
change the function or call-site calling convention. FastCC and WatCall keep
their existing register argument allocation, multiword and far-pointer
placement, return-value mapping, and callee cleanup of stack-passed suffixes.
The option is off by default.

The pass marks a definition only when it has local linkage, has at least one
use, is nonvariadic, and every use is a direct call with the exact function
type, calling convention, and matching return and parameter attributes. It
rejects definitions and calls with Watcom auxiliary or IA-16 ABI attributes,
`interrupt`, `naked`, or `returns_twice`; definitions containing an outgoing
`musttail` or inline assembly; calls that are themselves `musttail`; and
definitions referenced from inline assembly or module assembly. It also
rejects address-taken functions and any function reachable
from an interrupt entry. Interrupt reachability follows direct calls and
aliases. If a reachable function has an indirect or inline-assembly call, the
pass conservatively treats local address-taken functions and local symbols
named in assembly as reachable, then follows their direct calls.

These checks run after ordinary optimization and LTO internalization, so an
LTO-internalized definition can qualify at code generation. This remains a
compiler-owned local contract: hand-written IR must not attach the
`x86-ia16-internal-call` marker itself. Use `-mllvm -enable-ipra` separately to
let IPRA refine call preservation from a function's actual clobbers. When IPRA
is enabled, IA-16 reports the BP word saved by the ordinary frame-pointer
prologue and epilogue even though those instructions are emitted outside the
finalized callee-saved list. For unmarked FastCC and WatCall functions, IPRA
uses the per-function ABI save list, including return-register exclusions;
interrupt-reachable functions therefore keep their established contract.

The call-clobber option and IPRA remain opt-in and should be measured on the
target program. In one unchanged ChickenDOS acceptance build, baseline CORE/MZ sizes were 46,064 and
104,907 bytes; IPRA alone produced 46,030 and 104,839 bytes; enabling both
produced 46,134 and 104,814 bytes. The combined mode reduced the MZ image while
increasing the CORE image, so this result does not justify enabling either
option by default.
