# IA16 FLAGS access

Include `<ia16intrin.h>` for the maintained instruction primitives:

| Function | C type | Required function target |
|---|---|---|
| `__ia16_read_flags()` | returns `unsigned short` | 8086 or later |
| `__ia16_write_flags(value)` | takes `unsigned short` | 8086 or later |
| `__ia16_read_eflags()` | returns `__ia16_u32` (`unsigned long`) | i386 or later |
| `__ia16_write_eflags(value)` | takes `__ia16_u32` | i386 or later |

The reads use PUSHF/PUSHFD snapshots; writes have POPF/POPFD semantics. They
are volatile compiler operations with memory and condition-code effects.
They balance their temporary stack storage and do not synthesize bit masks,
privilege checks or CPU detection. The 32-bit values cross the assembly
boundary through memory, without requiring an IA16 GR32 allocator operand.

An 8086 translation unit can define a separate, non-inlined function with
`__attribute__((noinline, target("arch=i386")))` for its 32-bit operations.
The runtime caller must prove the CPU and execution-mode preconditions before
reaching that function. The actual `isa-386` floor is checked independently
of x87: enabling an 8087/80387 does not permit 32-bit flag access on an
8086, 186, 286, V20 or V30 caller. Deliberately overriding low-level target
features remains a caller-supplied instruction-set contract.

## Execution and preservation

Writes may ignore restricted bits or fault according to CPU mode and
privilege. In particular, these functions are not a portable V86-mode probe.
An application that cannot establish a legal probing environment must retain
an explicit unknown/unavailable result. A target attribute and
`__has_builtin` do not establish runtime instruction availability.

PUSHFD reports RF and VM as clear in the saved image, so that image cannot
prove that execution is outside V86 mode. This is the architectural snapshot
behavior, not software filtering. See Intel's
[Software Developer's Manual, Volume 1](https://cdrdv2-public.intel.com/843827/253665-sdm-vol-1-dec-24.pdf),
the EFLAGS flag-control instructions discussion.

Callers must restore modified control bits on all paths and leave DF clear
before resuming ordinary C. Surrounding generated C may change arithmetic
flags; a saved snapshot is not a promise that later C evaluation preserves
every arithmetic bit. Do not expose TF, IF, DF, AC or IOPL changes to code
that cannot safely execute with those changes.

The existing `__ia16_cpuid`/`__ia16_cpuid_count` functions retain their explicit
i486-target boundary. Independently prove that CPUID is available before
calling them; a 486 processor classification alone is insufficient. CPU
identification policy and vendor/model/brand decoding remain consumer code.

## Toolchain and qualification records

The implementation is on `metachicken` at `7c0a6c568bd6`; the shared compiler
and resource headers are updated at `/mnt/build/llvm/metachicken-llvm`.
An immutable packaged toolchain is available at:

```text
/mnt/build/llvm/handoffs/ia16-7c0a6c568bd6-flags-20261024
```

Set `LLVM_IA16_ROOT` to that prefix, use its `bin/clang` and `bin/ld.lld`, and
let Clang discover its own installed resource headers. No private header or
application assembly substitute is required. Query compiler-rt using the
supported driver interface described in [SharedBuild.md](SharedBuild.md).
The `IA16-HANDOFF.json` SHA-256 is
`800a5d058b5953d34d3c3a8427bf4197e057ea8bac015785f689159d810f6ab5`.

Evidence lives under `/mnt/build/llvm/issue242-flags-20261024/`:

- 82 selected IA16 compiler tests pass on the feature and shared builds.
- Eighteen QEMU runs pass at O0/O2/Oz on 486 and Pentium models: six real-mode,
  six protected-CPL3, and six targeted DF/IF control-write runs. CPL3 checks
  show writable arithmetic flags and restricted IF/IOPL changes, not
  permission escalation or V86 safety. The control tests capture DF and clear
  it before ordinary C resumes, briefly test IF with both PICs masked, and
  restore control state and PIC masks. NMI is outside that fixture's scope.
- The independent 86Box PC1512/8086 run has an extracted 96-byte receipt with
  `LIMITED-NO-386`, no harness failures, and unchanged stack/segment state.
- All twelve handoff-built runtime images are byte-identical to the tested
  images; seven installed-header CPU cases also pass with ambient include
  paths cleared, including x87-enabled old CPU rejection.
- `dosbox-matrix.json` records all eighteen completed old-CPU cases. Each row
  below passed at O0, O2 and Oz using the normal interpreter core.

| DOSBox-X CPU model | Expected result |
|---|---|
| 8086, 80186, 286 | `LIMITED-NO-386` |
| 386 | `LIMITED-NO-AC` |
| 486old | `LIMITED-NO-CPUID` |
| Pentium | `PASS` |

`QUALIFIED.json` independently verifies matrix coverage, exact guest markers,
exit statuses, signal absence, image/config/receipt hashes, the 8086 RAM
receipt, and handoff image equivalence. These are emulator results, not
physical-processor certification. All owned test emulators were stopped and
host-visible process inspection confirmed cleanup.

The maintained fixtures are in `llvm/utils/ia16/flags-runtime/`,
`flags-restricted-runtime/` and `flags-control-runtime/`. Their Ruby
helpers generate Ninja builds and do not launch guests. Source preservation,
ownership and remaining qualification gates are tracked in
[LLVM #242](https://github.com/ChickenParts/llvm/issues/242).
