# IA16 FLAGS primitives and qualification (#242)

The issue explicitly permits typed primitives or a compiler-owned capability
probe. Implement the primitives alternative, preserving CPU identification and
presentation policy in ChickenDOS. Bryce requested #242, followed by #241.

## Interface

Expose four static inline functions in the maintained `ia16intrin.h`:

```c
unsigned short __ia16_read_flags(void);
void __ia16_write_flags(unsigned short);
__ia16_u32 __ia16_read_eflags(void);
void __ia16_write_eflags(__ia16_u32);
```

The first pair uses 8086 instructions. The second requires an i386-or-later
function target and explicitly 32-bit `unsigned long` values. Follow the
existing system intrinsic header's memory bridge for full EAX operations;
avoid asking the IA16 allocator for GR32 operands. Inline assembly must be
volatile, expose memory ordering and flag effects, balance the stack, and
avoid SP-relative operands across temporary pushes. Do not normalize the
supplied flag image or substitute the invalid generic i32-signature builtins.

These are instruction primitives, not a permission oracle. Writes obey CPU
privilege restrictions; callers must establish that the instructions are legal
in the current execution environment. In particular, POPF in restricted V86
mode can fault, so a portable application must retain an explicit unknown or
unavailable path when it cannot establish a legal probing environment. Do not
promise that failed privilege changes trap safely or that a CPU target
attribute establishes runtime availability. A caller setting DF must restore
the C ABI's required clear-DF state before resuming ordinary generated C.
Arithmetic flags can change during surrounding C evaluation; instruction
snapshots and control-bit preservation are the contract.

An 8086-baseline caller reaches a separate non-inlined i386-target function
only after a qualified runtime guard. CPUID retains its existing i486-target
boundary and independently requires proven runtime CPUID support, including on
486-class machines. No implicit CPUID execution or brand database is added.

## Validation and integration

- Header tests first fail for missing functions. Verify public widths, actual
  O0/O2/Oz code, optimizer-visible effects, repeated operations and function
  target boundaries. Calls to 32-bit primitives from 8086/286 code must fail.
- Maintained Ninja/Ruby fixtures test baseline flag snapshots, controlled
  changes/restoration, segments and stack, plus guarded 32-bit EFLAGS and
  CPUID lanes. Assembly harnesses isolate DF and arithmetic-flag seeding from
  generated C. Keep commands, binaries and machine-readable receipts.
- Qualify available genuine 8086/8088, 286, 386, early-486/no-CPUID, Pentium
  and constrained environments separately. QEMU's 486/Pentium models alone
  do not establish an 8086 or 386 pass. Report missing lanes explicitly rather
  than converting configuration or static opcode inspection into runtime
  acceptance. Run guests headless and stop owned processes after each run.
- Review and test feature code separately, integrate through rebasing, push
  every commit, then incrementally update the canonical shared compiler and
  publish an immutable consumer handoff. Never mutate an old handoff.
- Only after #242 qualification, repair the retained runtime classifier in
  #241 and validate source/object correspondence and memory/state preservation
  on the affected real 8086/186 execution path.

The work is split between an isolated header/test unit and an isolated runtime
fixture unit. Root coordinates integration, shared toolchain and emulator
ownership. The old libgloss classifier is not a fallback for this interface.
