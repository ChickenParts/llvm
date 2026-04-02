# ChickenDOS IA-16 Bring-Up Report

Date: 2026-03-30
Source project: `/home/blanham/projects/ChickenDOS/.worktrees/llvm-primary-toolchain`
LLVM toolchain: `/home/blanham/projects/llvm-scalar_storage_order/build_gemini/bin/clang`

## Context

I repaired the pre-existing ChickenDOS baseline first so the LLVM bring-up was not mixed with unrelated regressions:

- baseline fix commit: `2781cd7` `fix(xms): make core freestanding for raw kernel link`
- baseline image build now passes: `make -j1 image`
- toolchain selector commit: `4179876` `build: add kernel toolchain selection`
- both smoke checks pass:
  - `make TOOLCHAIN=llvm toolchain-smoke`
  - `make TOOLCHAIN=watcom toolchain-smoke`

The LLVM bring-up is currently blocked in Task 2 while compiling the existing kernel C object tranche.

## Primary compile invocation

Most probes used this command shape:

```sh
/home/blanham/projects/llvm-scalar_storage_order/build_gemini/bin/clang \
  --target=ia16-pc-msdos \
  -mmemory-model=small \
  -ffreestanding \
  -fno-builtin \
  -march=8086 \
  -Oz \
  -c -o /tmp/<file>.obj <source>.c
```

I also tested `--target=ia16` and `--target=ia16-pc-none-elf`; the key backend failures below reproduced across all three triples.

## Scope Summary

### Confirmed LLVM backend bugs

1. `FrameIndex` selection is not working for normal stack-frame code.
2. `TC_RETURN` lowering is not working for trivial wrapper/tail-call cases.
3. `__builtin_ia16_mkfp` / far-pointer construction is not lowering correctly in at least one real kernel use site.

### Confirmed ChickenDOS-side portability issues

1. Two kernel files still depend on Watcom's `<i86.h>` only for `MK_FP`.
2. `xms_api_bridge.c` has a modern-C-visible prototype/type bug around far pointers.
3. `xms_api_bridge.c` is missing a declaration for `xms_core_revision` in the public header path used by Clang.

## File-by-file Results

| File | Current result | Category | First observed failing function / error |
|---|---|---|---|
| `src/kernel/memory/memory_core.c` | backend crash | LLVM bug | `mem_init` -> `Cannot select: i16 = FrameIndex<0>` |
| `src/kernel/memory/xms_core.c` | backend crash | LLVM bug | `refresh_backend_state` -> `Cannot select: i16 = FrameIndex<0>` |
| `src/kernel/memory/memory_kernel_bridge.c` | backend crash | LLVM bug | default `-Oz`: `mem_kernel_alloc` -> `X86ISD::TC_RETURN`; with `-fno-optimize-sibling-calls`: `mem_kernel_export_block` -> `FrameIndex<3>` |
| `src/kernel/memory/memory_ext.c` | compiles only with workaround | LLVM bug | default `-Oz`: `mem_ext_get_hma_present` -> `X86ISD::TC_RETURN`; passes with `-fno-optimize-sibling-calls` |
| `src/kernel/memory/memory_mcb_backend_kernel.c` | source issue first; backend issue behind it | mixed | initially missing `<i86.h>`; after temporary `MK_FP` replacement, backend crashes in `mem_mcb_backend_read` |
| `src/kernel/memory/xms_api_bridge.c` | source issues first | ChickenDOS source portability | missing `<i86.h>`, wrong far-pointer return type, missing `xms_core_revision` declaration |

## Detailed Findings

### 1. Stack-frame lowering bug (`FrameIndex`)

This is the biggest blocker. Any nontrivial kernel C file with locals or address-taken stack objects currently falls over in IA-16 codegen.

Representative failures:

```sh
clang --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -fno-builtin -march=8086 -Oz \
  -c -o /tmp/chickendos-llvm-probe/memory_core.obj src/kernel/memory/memory_core.c
```

Crash:

- function: `mem_init`
- error: `fatal error: error in backend: Cannot select: ... i16 = FrameIndex<0>`

And:

```sh
clang --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -fno-builtin -march=8086 -Oz \
  -c -o /tmp/chickendos-llvm-probe/xms_core.obj src/kernel/memory/xms_core.c
```

Crash:

- function: `refresh_backend_state`
- error: `fatal error: error in backend: Cannot select: ... i16 = FrameIndex<0>`

Additional evidence:

- The crash reproduces at `-O0`, `-O1`, `-O2`, and `-Oz`.
- The crash reproduces for `ia16`, `ia16-pc-msdos`, and `ia16-pc-none-elf`.
- Making `mem_init` less stack-heavy only moved the crash to the next stack-using function (`mem_alloc`), which strongly suggests this is target-wide stack-frame lowering, not one bad source construct.

Impact:

- This currently blocks `memory_core.c`, `xms_core.c`, and part of `memory_kernel_bridge.c`.
- Until this is fixed, LLVM cannot compile the core ChickenDOS memory/XMS tranche that is meant to replace assembly.

### 2. Tail-call return lowering bug (`TC_RETURN`)

Trivial wrappers that directly return the result of another function trigger a second independent backend failure.

Representative failure:

```sh
clang --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -fno-builtin -march=8086 -Oz \
  -c -o /tmp/chickendos-llvm-probe/memory_ext.obj src/kernel/memory/memory_ext.c
```

Crash:

- function: `mem_ext_get_hma_present`
- error: `fatal error: error in backend: Cannot select: ... X86ISD::TC_RETURN ...`

Workaround that helps:

```sh
clang --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -fno-builtin \
  -fno-optimize-sibling-calls -march=8086 -Oz \
  -c -o /tmp/chickendos-llvm-probe/memory_ext.obj src/kernel/memory/memory_ext.c
```

Result:

- `memory_ext.c` compiles successfully.

However, this only clears the tail-call part of the problem. `memory_kernel_bridge.c` then advances from a `TC_RETURN` crash to a `FrameIndex` crash, which confirms the two failures are separate.

Impact:

- Disabling sibling-call optimization is a viable temporary workaround for the wrapper case.
- It is not sufficient to unblock the full kernel C tranche because the stack-frame bug remains.

### 3. `__builtin_ia16_mkfp` / far-pointer construction issue

I temporarily replaced Watcom `MK_FP` use in `memory_mcb_backend_kernel.c` with `__builtin_ia16_mkfp(seg, off)` just to see what sits behind the missing-header issue.

That exposed another LLVM-side problem.

Temporary probe result:

- warning: cast to `__far *` from smaller integer type
- backend crash in `mem_mcb_backend_read`
- fatal error: `Do not know how to expand this operator's operand!`

This suggests that far-pointer construction and/or legalizing the builtin result is not yet complete enough for this real kernel pattern.

Impact:

- Even after ChickenDOS stops using `<i86.h>`, this path still needs LLVM work.

### 4. Watcom header dependency (`<i86.h>`) in ChickenDOS

These files currently include `<i86.h>` only to get `MK_FP`:

- `src/kernel/memory/memory_mcb_backend_kernel.c`
- `src/kernel/memory/xms_api_bridge.c`

This is a ChickenDOS source portability issue, not an LLVM bug.

We should replace that dependency with a project-owned far-pointer helper so the kernel C sources do not rely on Watcom headers when compiled by LLVM.

### 5. `xms_api_bridge.c` source portability issues surfaced by Clang

After temporarily bypassing `<i86.h>`, Clang reported source issues in `xms_api_bridge.c`:

1. `xms_api_move_request_ptr()` currently returns `struct xms_move_request *`, but the actual pointer is `__far`.
   - This should be a far-pointer return type, not a near-pointer return type.
2. `xms_core_revision(core)` is called without a visible declaration.
   - Clang rejects the implicit function declaration in modern C modes.

These are real ChickenDOS source issues that should be fixed regardless of the backend.

## What Is Not an LLVM Problem

These items should be fixed on the ChickenDOS side even if the backend is corrected:

- remove `<i86.h>` dependency from kernel C code
- make far-pointer helper usage explicit and project-owned
- fix `xms_api_move_request_ptr()` return type to `__far`
- declare `xms_core_revision()` in the public header path if it is meant to be callable here

## What Looks Like Core LLVM Bring-Up Work

Priority order from the ChickenDOS side:

1. **Fix IA-16 stack-frame lowering**
   - `FrameIndex` crashes currently block `memory_core.c` and `xms_core.c`
   - this is the main blocker to compiling the kernel C tranche

2. **Fix or suppress IA-16 tail-call lowering**
   - `TC_RETURN` crashes on simple wrappers
   - temporary fallback can be `-fno-optimize-sibling-calls`, but target support is still needed

3. **Fix far-pointer builtin lowering / legalizing**
   - `__builtin_ia16_mkfp` path still trips backend legalization in a real kernel access pattern

4. **Review far-pointer type diagnostics**
   - Clang correctly caught a near/far mismatch in `xms_api_bridge.c`
   - once ChickenDOS fixes the signature, this area still needs to be robust enough for real segmented code

## Useful Repro Artifacts

Clang emitted repro files in `/tmp` during the crashes. These existed at the time of this report:

- `/tmp/memory_core-d8c25c.c`
- `/tmp/memory_core-d8c25c.sh`
- `/tmp/memory_core_probe-cc1254.c`
- `/tmp/memory_core_probe-cc1254.sh`
- `/tmp/memory_mcb_backend_kernel_probe-363f37.c`
- `/tmp/memory_mcb_backend_kernel_probe-363f37.sh`

There are also temporary output logs under `/tmp/chickendos-llvm-probe/` from the scoped compile runs.

## Current Recommendation

From the ChickenDOS side, I recommend:

- keep the LLVM path as the primary target direction
- carry `-fno-optimize-sibling-calls` on the temporary LLVM kernel C build while bring-up continues
- do the small ChickenDOS portability cleanups (`i86.h`, far-pointer return type, missing declaration)
- wait on deeper LLVM adoption for `memory_core.c` / `xms_core.c` until the `FrameIndex` target bug is fixed

That keeps the source migration moving without burying the fact that the main blocker is currently in IA-16 backend lowering.

---

## 2026-03-31 Recheck Against Updated LLVM Build

I reran the same scoped compile probes after the reported backend fixes.

### What improved

- `src/kernel/memory/memory_ext.c` now compiles cleanly at the original default probe flags:

```sh
clang --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -fno-builtin -march=8086 -Oz \
  -c -o /tmp/chickendos-verify-memory_ext.obj src/kernel/memory/memory_ext.c
```

Result: `rc=0`

This means the previous `TC_RETURN` blocker on that file appears fixed.

### What changed but is still blocked

#### `memory_core.c`

Command:

```sh
clang --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -fno-builtin -march=8086 -Oz \
  -c -o /tmp/chickendos-verify-memory_core.obj src/kernel/memory/memory_core.c
```

Result: `rc=139`

Current failure moved from a clean `FrameIndex` selection error to a later crash during instruction emission:

- function: `mem_alloc`
- stack shows `llvm::X86RegisterInfo::getSubClassWithSubReg`
- stack shows `llvm::InstrEmitter::EmitSubregNode`

So this improved in the sense that it gets further than before, but it is still a hard backend crash.

#### `xms_core.c`

Command:

```sh
clang --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -fno-builtin -march=8086 -Oz \
  -c -o /tmp/chickendos-verify-xms_core.obj src/kernel/memory/xms_core.c
```

Result: `rc=139`

Current failure also moved deeper into instruction emission:

- function: `xms_allocate_emb`
- same backend area: `getSubClassWithSubReg` / `EmitSubregNode`

So `xms_core.c` is still blocked, just by a later codegen failure than the previous `FrameIndex` crash.

#### `memory_kernel_bridge.c`

Command:

```sh
clang --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -fno-builtin -march=8086 -Oz \
  -c -o /tmp/chickendos-verify-memory_kernel_bridge.obj src/kernel/memory/memory_kernel_bridge.c
```

Result: `rc=1`

Current error:

- `error: unsupported relocation type for IA-16`

Important detail: assembly generation now succeeds:

```sh
clang --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -fno-builtin -march=8086 -Oz \
  -S -o /tmp/chickendos-verify-memory_kernel_bridge.s src/kernel/memory/memory_kernel_bridge.c
```

Result: `rc=0`

That means this is no longer blocked in SelectionDAG on this file. It now looks like an object emission / relocation support gap rather than a front-end or instruction-selection crash.

### What is still clearly ChickenDOS-side

These two files still fail immediately on the Watcom header dependency because the ChickenDOS source has not changed yet:

- `src/kernel/memory/memory_mcb_backend_kernel.c`
- `src/kernel/memory/xms_api_bridge.c`

Current error in both cases is still:

- `fatal error: 'i86.h' file not found`

### What the temporary `MK_FP` replacement shows now

I reran local probes with `<i86.h>` temporarily removed and `MK_FP` replaced by `__builtin_ia16_mkfp(...)`.

Current outcome is no longer the previous legalization crash. Instead Clang now diagnoses the builtin as producing an integer rather than a typed far pointer in these real use sites.

Representative error:

- `incompatible integer to pointer conversion returning 'unsigned int' from a function with result type '__attribute__((address_space(3))) ... *'`

This happened in both temporary probes:

- `memory_mcb_backend_kernel_probe.c`
- `xms_api_bridge_probe.c`

So the `mkfp` situation appears to have changed as well, but it is still not usable yet as a first-class far-pointer constructor in these kernel sources.

### Updated scope after recheck

#### LLVM-side remaining blockers

1. `memory_core.c` still crashes in backend codegen, now in subregister/instruction emission.
2. `xms_core.c` still crashes in backend codegen, same area.
3. `memory_kernel_bridge.c` now reaches assembly but fails object emission with an IA-16 relocation support error.
4. `__builtin_ia16_mkfp` still does not present as a usable typed far pointer in the tested real-kernel patterns.

#### LLVM-side issue that appears fixed

1. The previous `TC_RETURN` failure on `memory_ext.c` is gone; the file now compiles cleanly at default flags.

#### ChickenDOS-side remaining portability items

1. remove `<i86.h>` dependency from `memory_mcb_backend_kernel.c` and `xms_api_bridge.c`
2. fix `xms_api_move_request_ptr()` to return a `__far` pointer type
3. expose `xms_core_revision()` through the relevant header path for modern C compilation

---

## 2026-04-01 Recheck Against Updated LLVM Build

I reran the scoped kernel-object probes again after the latest reported IA-16 fixes.

### Current high-level state

- `src/kernel/memory/xms_core.c` now compiles successfully.
- `src/kernel/memory/memory_ext.c` still compiles successfully.
- `src/kernel/memory/memory_core.c` no longer crashes in SelectionDAG; it now fails during object emission with unsupported IA-16 relocations.
- `src/kernel/memory/memory_kernel_bridge.c` has the same relocation-class failure.
- `src/kernel/memory/memory_mcb_backend_kernel.c` and `src/kernel/memory/xms_api_bridge.c` still fail immediately on the ChickenDOS-side `<i86.h>` dependency, and temporary probes behind that dependency still hit LLVM backend failures for far-memory address construction/use.

### Fresh probe results

#### `memory_core.c`

Command:

```sh
clang --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -fno-builtin -march=8086 -Oz \
  -c -o /tmp/chickendos-verify2-memory_core.obj src/kernel/memory/memory_core.c
```

Result: `rc=1`

Current failure:

- repeated `error: unsupported relocation type for IA-16`

Important detail: assembly generation succeeds:

```sh
clang --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -fno-builtin -march=8086 -Oz \
  -S -o /tmp/chickendos-verify2-memory_core.s src/kernel/memory/memory_core.c
```

Result: `rc=0`

The generated assembly contains many direct accesses to the static state object `g_state`, for example `movb g_state, %al`, `movw g_state+2, %di`, and a final `.comm g_state,30,2`.

This strongly suggests the current blocker is in IA-16 object emission / relocation support for direct symbol and symbol-plus-offset references, not in the front end or instruction selector.

Additional checks:

- reproduces with `--target=ia16-pc-none-elf`
- reproduces with `--target=ia16`
- reproduces with `-fno-addrsig`

#### `memory_kernel_bridge.c`

Command:

```sh
clang --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -fno-builtin -march=8086 -Oz \
  -c -o /tmp/chickendos-verify2-memory_kernel_bridge.obj src/kernel/memory/memory_kernel_bridge.c
```

Result: `rc=1`

Current failure:

- `error: unsupported relocation type for IA-16`

Important detail: assembly generation succeeds here as well:

```sh
clang --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -fno-builtin -march=8086 -Oz \
  -S -o /tmp/chickendos-verify2-memory_kernel_bridge.s src/kernel/memory/memory_kernel_bridge.c
```

Result: `rc=0`

The generated assembly contains direct accesses to `g_mem_kernel_region`, including `movw %cx, g_mem_kernel_region`, `movw %ax, g_mem_kernel_region+2`, and `movw $g_mem_kernel_region, (%bx)`, plus `.comm g_mem_kernel_region,8,2`.

I also tested a temporary source probe that replaced direct use of `g_mem_kernel_region` with a noinline helper returning `&g_mem_kernel_region`; the file still failed with the same relocation error. So the issue is not limited to one syntactic form of static-data access.

Additional checks:

- reproduces with `--target=ia16-pc-none-elf`
- reproduces with `--target=ia16`
- reproduces with `-fno-addrsig`

#### `xms_core.c`

Command:

```sh
clang --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -fno-builtin -march=8086 -Oz \
  -c -o /tmp/chickendos-verify2-xms_core.obj src/kernel/memory/xms_core.c
```

Result: `rc=0`

This is a real improvement relative to the previous crashes in `refresh_backend_state` / `xms_allocate_emb`.

#### `memory_ext.c`

Command:

```sh
clang --target=ia16-pc-msdos -mmemory-model=small -ffreestanding -fno-builtin -march=8086 -Oz \
  -c -o /tmp/chickendos-verify2-memory_ext.obj src/kernel/memory/memory_ext.c
```

Result: `rc=0`

This remains green.

### ChickenDOS portability blockers still in front of LLVM

These two files still fail immediately because ChickenDOS still depends on Watcom's `<i86.h>` for `MK_FP`:

- `src/kernel/memory/memory_mcb_backend_kernel.c`
- `src/kernel/memory/xms_api_bridge.c`

Current front-door error in both cases:

- `fatal error: 'i86.h' file not found`

### What the temporary probes show behind the `<i86.h>` dependency

I ran temporary local probes that removed `<i86.h>` and replaced `MK_FP(...)` with explicit far-address construction.

I tested two variants:

1. `__builtin_ia16_mkfp(seg, off)`
2. manual packing via `((((uint32_t)seg) << 16) | (uint32_t)off)` cast to `__far *`

Current result in both files is still an LLVM backend failure, not just a front-end typing problem.

#### `memory_mcb_backend_kernel.c` probe

Temporary probe result:

- backend crash in `mem_mcb_backend_read`
- fatal error: `Do not know how to expand this operator's operand!`

#### `xms_api_bridge.c` probe

Temporary probe also included two obvious source fixes so the backend was the only variable:

- declare `xms_core_revision(const struct xms_core *core)`
- make `xms_api_move_request_ptr()` return a `struct xms_move_request __far *`

Even with those fixes in place, the current result is still:

- backend crash in `xms_api_bridge_dispatch`
- fatal error: `Do not know how to expand this operator's operand!`

So after the ChickenDOS header dependency is removed, LLVM still has a real backend/legalization problem around far-memory address materialization/use in these kernel patterns.

### Updated blocker set as of 2026-04-01

#### LLVM-side blockers

1. IA-16 object emission / relocation support is still incomplete for at least some direct static-data references, blocking `memory_core.c` and `memory_kernel_bridge.c`.
2. IA-16 far-memory address construction/use is still not lowering/legalizing correctly in real kernel code, blocking the probed forms of `memory_mcb_backend_kernel.c` and `xms_api_bridge.c` once ChickenDOS moves off `MK_FP`.

#### LLVM-side issues that now appear fixed

1. `xms_core.c` now compiles successfully.
2. `memory_ext.c` still compiles successfully.

#### ChickenDOS-side items that still need doing separately

1. remove `<i86.h>` dependency from `memory_mcb_backend_kernel.c` and `xms_api_bridge.c`
2. keep `xms_api_move_request_ptr()` as a `__far` pointer-returning function
3. expose `xms_core_revision()` through the visible declaration path used by Clang

### Recommended compiler work from this point

If you want the next LLVM agent to focus on the highest-value remaining issues, I would point it at these in order:

1. unsupported relocation type for direct static-data symbol references in IA-16 object emission
2. far-pointer / far-memory address legalization for real segmented kernel access patterns
