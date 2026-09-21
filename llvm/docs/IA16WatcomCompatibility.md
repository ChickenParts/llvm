# Experimental Watcom compatibility slice

The opt-in IA-16 `-fwatcom-compat` profile implements a bounded subset of
`#pragma aux` for direct C calls. This is not full Open Watcom parity. The
broader source, ABI, memory-model and runtime work remains tracked in
https://github.com/ChickenParts/llvm/issues/46.

## Supported and validated scope

The acceptance slice uses small-model, near C functions with 16-bit integer
arguments and results. It covers:

- Caller-pop and routine-pop stack arguments.
- One argument in `parm [bx]`, or two in `parm [bx] [cx]`.
- The ordinary AX result and explicit `value [dx]`.
- `modify [si]`, symbol-name strings, underscored clause spellings, and
  pragmas before or after declarations.
- Definitions as well as declarations, with the Watcom preservation contract:
  registers other than argument registers, result registers and the explicit
  modify list are preserved. The nominal result register may change even for
  a void call.

Language-standard selection remains separate. The profile does not define
Watcom compiler-identity macros.

## Rejected forms and semantic safeguards

Custom BX/BX-CX parameters and DX results require prototypes and exactly
16-bit integer types. Narrower/wider integers, pointers, floating and aggregate
values in those explicit registers are rejected. Multi-register argument groups
such as `[ax dx]` and `[ax dx bx cx]` are rejected; they cannot be interpreted as
independent scalar argument slots. Empty and `exact` modify sets, other modify
registers and pragma assembly bodies are outside this slice and diagnosed.

A custom-register, custom-result or custom-clobber function cannot escape
through a function pointer: these declaration attributes are not represented
in a pointer's function type. Direct calls remain supported. Ordinary stack
function pointers remain valid; they may conservatively assume fewer preserved
registers than the pragma guarantees.

Repeating an identical pragma is accepted. Conflicting pending or applied
pragmas are diagnosed, including register/result/clobber changes and alias
changes or removal. Applying a different effective contract after a call or a
definition is rejected rather than retroactively changing previously emitted
code.

## Acceptance evidence

The mixed-runtime fixture under `llvm/utils/ia16/watcom-compat/mixed-runtime/`
links actual Open Watcom OMF callers/callees with LLVM IA-16 ELF code. Its 28
runs cover LLVM O0/O1/O2 against Watcom `-od`/`-ox`, both call directions, stack
balance, SI/DI/BP sentinels, DX/CX preservation across multiplication, AX
preservation across DX-return calls, and a live SI value across a real Watcom
SI clobber. Deliberate value, register and stack corruption must fail. Removing
the SI-clobber annotation or the preservation attribute must also fail.

Earlier 26-run acceptance did not exercise DX/CX preservation and was
insufficient: a real Watcom caller expects DX to survive a BX-argument multiply.
The strengthened positive fixture failed before the preservation fix, and the
new assembly regression likewise detected missing DX/AX saves.

The focused driver, Sema, CodeGen and PCH tests cover diagnostics, actual
register transfers, cleanup and persistence of aliases and custom attributes
through serialization and redeclaration. An independent machine-register-mask
probe checks SI aliases, composition with `no_callee_saved_registers`, and
unchanged neighboring calls. The compiler allocates modified masks in the
owning MachineFunction rather than a shared thread-local buffer.

On 2026-09-20, the source-equivalent LLVM-main candidate passed 540 focused lit
tests, all seven independent late/address/repetition/nonprototype guard checks,
and all 28 strengthened runtime runs with its freshly rebuilt Clang and LLD.
Open Watcom WCC was 2.0 beta, built January 7, 2025. Local campaign logs and
identity hashes retain the exact binaries used; these results establish only
the scope described above.

## Remaining limits

Printed AST source currently exposes internal pragma attributes; reparsing
`-ast-print` output is not a supported source round trip. PCH serialization is
tested separately and preserves the effective attributes.

These checks do not establish arbitrary scalar widths, aggregates, variadics,
all memory models, far-model runtime behavior, Watcom C++ binary ABI,
DOS startup or runtime-library parity, debugger/tooling parity, DOS32/DJGPP,
physical 8086 execution, or native-on-DOS LLVM. Unsupported extensions require
complete lowering and differential acceptance before support claims expand.
