# IA-16 MUL64 Mis-Selection Fix — Design

Date: 2026-04-17
Branch: `ia16`
Target: LLVM/Clang IA-16 backend (`ia16-pc-msdos`, `ia16`, `ia16-pc-none-elf`)

## Problem

The IA-16 backend crashes when compiling plain C patterns that need a 16×16 → 32-bit multiply. Two concrete patterns are confirmed at head (clang `23.0.0git`, commit `e777352c1a1f`):

1. A `uint32_t` countdown loop whose body uses a 32-bit accumulator, for example:

   ```c
   u32 sum_to(u32 n) {
       u32 total = 0;
       for (u32 i = n; i > 0; i--) total += i;
       return total;
   }
   ```

   Optimization rewrites this as `n*(n+1)/2`; the backend tries to select a 32-bit multiply.

2. Far-pointer array indexing when the element is larger than ~32 bytes:

   ```c
   struct big { u8 bytes[40]; u16 tag; };
   u16 pick_tag(struct big __far *arr, u16 i) { return arr[i].tag; }
   ```

   `i * sizeof(struct big)` (= 42) is needed as a 32-bit offset.

Both patterns fail identically:

```
fatal error: error in backend: Cannot emit physreg copy instruction
Running pass 'Post-RA pseudo instruction expansion pass' on function '@sum_to'
X86InstrInfo::copyPhysReg
```

### Root cause

Pre-ExpandPostRAPseudos MIR for both functions contains x86-64 64-bit multiplies. For `pick_tag`:

```
$rax = COPY killed renamable $ax
MUL64m $bp, 1, $noreg, 8, $noreg, implicit-def $rax, implicit-def $rdx, ...
renamable $cx = COPY $rdx
renamable $bx = COPY $rax
```

`$rax`/`$rdx` are 64-bit x86-64 registers. They do not exist in 16-bit mode. Post-RA pseudo expansion fails when it tries to lower the `COPY $rax → $ax` (64-bit → 16-bit) truncation because `X86InstrInfo::copyPhysReg` has no case for that class pair.

The real bug is upstream of `copyPhysReg`: the instruction selector chose a 64-bit multiply at all. The correct IA-16 lowering is 8086's `MUL r/m16` instruction, which produces `DX:AX = AX × r/m16` — exactly the 16×16 → 32 result the IR needs. The selector has IA-16 patterns for `MUL16r`/`MUL16m` but the wide-multiply pathway (`UMUL_LOHI` / `MULHU`) promotes to the widest legal integer type regardless of subtarget, landing on `i64` / `MUL64r` on IA-16 because i32 is not a legal register-backed type there.

### Impact

ChickenPXE's migration notes (`~/projects/ChickenPXE/.worktrees/toolchain-migration/docs/llvm-migration.md`) instruct future contributors to "use 16-bit countdown patterns" and "use pointer increment with far pointers" instead of natural C idioms. Both rules exist because of this crash. Fixing the backend removes those two rules.

Fixing this does **not** remove ChickenPXE's `div10()` inline-asm workaround in `src/freestanding/printf.c` — that exists for a different reason: u32/u32 division emits `callw __udivsi3`, which is unresolved in freestanding builds that don't link compiler-rt. See the stale-gotchas table below for separation.

## Non-goals / stale gotchas

During triage, the five IA-16 gotchas recorded in memory and in `llvm-migration.md` were reviewed against head. Status:

| Gotcha | Status at head | Evidence |
|---|---|---|
| `u32/u16` needs inline asm, no compiler-rt | **Mixed.** `u32 / u16` returning `u16` lowers inline to `divw`. But `u32 / u32` (as in ChickenPXE's `v / 10u` returning u32) still emits `callw __udivsi3` — a libcall that is unresolved in freestanding builds without compiler-rt. The div10 inline-asm workaround is not obsolete; it exists for the libcall reason, not a codegen crash. Out of scope for this spec. | `/tmp/ia16-triage/a_div32.s` (inline), `/tmp/ia16-triage/z.s` (libcall) |
| `setc` emitted for 8086 flag checks | **Stale for C codegen.** Backend emits `jb` + conditional mov, not `setc`. The original note was about *inline-asm* authoring style in assembly stubs (extracting CF after INT 21h). Will be reworded to reflect that. | `/tmp/ia16-triage/b_setc.s` |
| Backend crashes on `uint32_t` loop comparisons | **Real — fixed by this spec.** | `/tmp/ia16-triage/c2_u32loop_real.c` crash |
| Far-pointer array indexing with large structs crashes | **Real — fixed by this spec.** Same root cause. | `/tmp/ia16-triage/d_far_idx.c` crash |
| `lcallw *mem` rejected by integrated assembler | **Stale.** Assembles to `FF 1E xx xx`. | `/tmp/ia16-triage/e_lcallw.o` disasm |

Doc updates to reflect this are part of this spec. Follow-up work to get `u32/u32` division to lower inline (using two chained `divw` instructions) or to make compiler-rt easier to link in freestanding IA-16 builds is a separate project.

## Approach

Two coordinated changes in the X86 backend, scoped strictly to 16-bit mode:

### Part A — Stop MUL64r/MUL64m from being selected in 16-bit mode (primary fix)

The wide-multiply instruction selection happens through TableGen patterns in `llvm/lib/Target/X86/X86InstrCompiler.td` and/or `X86InstrArithmetic.td`, or through custom lowering in `X86ISelLowering.cpp::LowerMUL_LOHI` (exact location determined during implementation — the MIR shows `MUL64r`/`MUL64m` being produced but not whether a pattern or custom lowering picked them).

Fix:

1. Gate the GR64-producing wide-multiply patterns with `Predicates = [Not16BitMode]` (or the equivalent Subtarget gate used elsewhere in the file — some patterns use `In64BitMode`, which is stricter than needed here).
2. Add an IA-16 path that lowers `UMUL_LOHI i16` and `MULHU i16` to the existing `MUL16r`/`MUL16m`, producing the `(AX, DX)` result pair directly via a glued `X86ISD::UMUL` node (or equivalent existing 16-bit pattern, if present).
3. Verify that i16 × i16 → (i16 lo, i16 hi) flows through the existing `MUL16r`/`MUL16m` patterns without promotion to i32.

If the widening turns out to be driven by `LegalizeTypes` promoting i16 to i32 because i32 is marked "promote-only" for mul operations, the fix may require either:

- marking `MULHU i16` / `UMUL_LOHI i16` as legal in 16-bit mode (they map directly to `MUL r/m16`), or
- providing a custom i16 lowering that returns `(i16 lo, i16 hi)` without promotion.

The exact mechanism is determined during implementation; the contract is: **no `MUL64r`/`MUL64m`/`MUL32r`/`MUL32m` in 16-bit mode output at any optimization level.**

### Part B — Safety net via the machine verifier

Add a check so that if a future change reintroduces a GR64 reference in 16-bit mode, it fails at a lint-style check point rather than in `copyPhysReg` at post-RA.

1. Extend `X86InstrInfo::verifyInstruction` to reject GR64- and GR32-class operands when `Is16BitMode()` is true, **except** for implicit operands of named IA-16 instructions that legitimately alias wide registers (notably `divw`'s implicit `%edx:%eax`, which is how `divw r/m16` is encoded in MC even though the effective operation is 32-bit-into-16-bit).
2. Optionally, override `X86RegisterInfo::getReservedRegs` (or similar allocation-filter hook) to remove GR64 from the allocatable set in 16-bit mode. This is belt-and-suspenders with Part A.

The verifier check is the primary safety net. The allocation filter is added only if the verifier check alone proves insufficient in implementation testing.

## Components & files

### Modified

- `llvm/lib/Target/X86/X86InstrArithmetic.td` — predicate-gate wide mul patterns, add IA-16 equivalents if missing.
- `llvm/lib/Target/X86/X86InstrCompiler.td` — same treatment if patterns live here.
- `llvm/lib/Target/X86/X86ISelLowering.cpp` — 16-bit branch in wide-mul custom lowering, if applicable.
- `llvm/lib/Target/X86/X86InstrInfo.cpp` — `verifyInstruction` extension.
- `llvm/lib/Target/X86/X86RegisterInfo.cpp` — (optional) allocation-filter override.
- `README-ia16.md` — remove or amend "codegen limitations" section if it lists any of the five gotchas.

### New tests

- `llvm/test/CodeGen/X86/ia16/mul-u32-closed-form.ll` — `sum_to` repro; FileCheck for `mulw`, negative check for `mulq`, `%rax`, `%rdx`.
- `llvm/test/CodeGen/X86/ia16/far-ptr-big-struct.ll` — `pick_tag` repro; same check pattern.
- `llvm/test/CodeGen/X86/ia16/no-mul64.ll` — broad negative test across `-O0`/`-O1`/`-O2`/`-Oz` on several u32 patterns.
- `llvm/test/CodeGen/X86/ia16/mul16-lohi.ll` — positive test: explicit `UMUL_LOHI i16` lowers to `MUL16r` with `DX:AX` result.
- `llvm/test/CodeGen/X86/ia16/verifier-rejects-gr64.mir` — hand-authored MIR containing a GR64 operand in 16-bit mode; FileCheck the verifier diagnostic.

### External-project docs (outside this repo, but in scope for this project)

- `~/projects/ChickenPXE/.worktrees/toolchain-migration/docs/llvm-migration.md` — update the "Known LLVM IA-16 constraints" list: drop (a)(b)(e), reword (c)(d) as "fixed as of LLVM commit `<hash>`".
- `~/.claude/projects/-home-blanham-projects-llvm-scalar-storage-order/memory/project_ia16_backend_gotchas.md` — same updates as above, keeping history of what was real.

## Testing & verification

### Unit / lit tests

Run `ninja -C build_gemini check-llvm-codegen-x86`:

1. All new lit tests pass.
2. No existing X86 codegen test regressed (32-bit and 64-bit patterns still select MUL64/MUL32 where appropriate — the gate is `Is16BitMode`, not a global disable).

### Integration tests

1. **ChickenDOS** — in `~/projects/ChickenDOS/.worktrees/llvm-primary-toolchain`:
   ```sh
   TOOLCHAIN=llvm make -j1 image
   TOOLCHAIN=llvm python3 test/run_tests.py --smoke
   ```
   Expected: build succeeds; smoke stays at 7/7. This is the baseline that current head achieves.

2. **ChickenPXE** — in `~/projects/ChickenPXE/.worktrees/toolchain-migration`:
   ```sh
   ./build-llvm.sh    # or equivalent script
   ```
   Expected: build succeeds. Then run the DOSBox DISCOVER smoke, expected to pass at the same level it does today.

3. **ChickenPXE 16-bit countdown / far-ptr idiom probe** — in a throwaway commit in the ChickenPXE worktree, rewrite one place that uses the "16-bit countdown" workaround back to the natural `uint32_t` idiom (e.g. in a receive loop), and one far-pointer pointer-increment into `arr[i]`-style indexing on a large element. Build; confirm it compiles and runs correctly against DOSBox. Revert the probe commit before finishing. This is a positive demonstration that the backend fix removes the need for those two source-level rules.

### Coverage matrix

For the two named repros, compile at all of `-O0`, `-O1`, `-O2`, `-Oz`, and verify:

- Exit code 0 (no backend crash).
- `llvm-objdump -d` shows only 8086 instructions (no `*q` 64-bit or `*l` 32-bit mnemonics except where 32-bit encoding is legitimately used for `divw`/`mulw`).
- No `%rax`, `%rdx`, `%rbx`, `%rcx`, `%rsi`, `%rdi`, `%rbp`, `%rsp` references in `-S` output.

### Verification checklist (before declaring done)

- [ ] `ninja -C build_gemini check-llvm-codegen-x86` clean.
- [ ] `ninja -C build_gemini check-llvm` (full suite) clean.
- [ ] Both named repros compile at `-O0`/`-O1`/`-O2`/`-Oz`.
- [ ] ChickenDOS `TOOLCHAIN=llvm` smoke = 7/7.
- [ ] ChickenPXE LLVM build succeeds end-to-end.
- [ ] ChickenPXE 16-bit-countdown / far-ptr-indexing probe compiles and runs correctly, then is reverted.
- [ ] `llvm-migration.md` updated.
- [ ] `project_ia16_backend_gotchas.md` updated.

## Risks

- **TableGen predicate misplacement.** Adding `Not16BitMode` to the wrong multi-class could affect x86-32 MUL selection. Mitigation: the existing x86-32 and x86-64 lit suite will fail-fast; treat any unrelated regression as a sign the predicate is too broad.
- **GR64 implicit operands on `divw`.** `divw r/m16` is encoded in MC with implicit `%edx:%eax` operands even though the operation is 32-into-16. The machine-verifier check in Part B must allow implicit GR64 on named IA-16 instructions or it will false-positive on every `div`. Mitigation: test the verifier extension against existing `divw` lit output before merging.
- **Legalizer behavior change cascade.** If the fix turns out to require marking `MULHU i16` as legal (rather than promote-only) on IA-16, that may expose secondary legalizer issues in adjacent code paths (e.g., `SDIV_HI`, `UMULO`). Mitigation: keep the change narrow to multiplication; if other operations surface, file them as follow-ups rather than expanding scope.

## Out of scope

- Refactoring ChickenPXE source to remove the 16-bit-countdown and pointer-increment rules. That's ChickenPXE-side cleanup; this spec only demonstrates they become unnecessary.
- Making `u32 / u32` lower inline to two chained `divw` instructions, or wiring compiler-rt into freestanding IA-16 builds. ChickenPXE's `div10()` inline asm is a workaround for *that* issue, not this one. Separate project.
- Any fix to `copyPhysReg` itself. Adding a GR64→GR16 truncation there would mask the real bug.
- Investigating the unrelated ChickenDOS runtime code-corruption bug documented in `CHICKENDOS_LLVM_RUNTIME_CORRUPTION_REPORT_2026-04-11.md` and the 2026-04-16 `AH=08h` bridge overwrite. Those are separate projects.

## Definition of done

1. The two named repros compile cleanly at `-O0`/`-O1`/`-O2`/`-Oz` for `--target=ia16-pc-msdos`, `ia16`, and `ia16-pc-none-elf`.
2. New lit tests pass; full `check-llvm` stays green.
3. ChickenDOS LLVM smoke = 7/7 (no regression).
4. ChickenPXE LLVM build succeeds; DOSBox DISCOVER test matches its current baseline.
5. ChickenPXE `uint32_t`-countdown / far-ptr-indexing probe compiles and runs correctly (then reverted).
6. `llvm-migration.md` and the IA-16 gotchas memory are updated to reflect current reality.
