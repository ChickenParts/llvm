# ChickenDOS LLVM Runtime Corruption Report

Date: 2026-04-11
Source project: `/home/blanham/projects/ChickenDOS/.worktrees/llvm-primary-toolchain`
LLVM toolchain: `/home/blanham/projects/llvm-scalar_storage_order/build_gemini/bin/clang`
Primary linker: `/home/blanham/projects/llvm-scalar_storage_order/build_gemini/bin/ld.lld`
Relevant ChickenDOS commits:
- `7eeeca7` `fix(xms): stabilize bridge stack and backend moves`
- `c6d034e` `debug(llvm): trace kernel handoff to command load`
- `3d6e485` `debug(llvm): checkpoint loader and mcb corruption tracing`
- `1258228` `debug(llvm): sample mcb tail around command lookup`

## Summary

ChickenDOS now reaches a mixed LLVM-linked 16-bit kernel image and boots far enough to execute `MSDOS.SYS`, but the runtime is still not trustworthy. The current blocker is not a compile-time crash. It is a runtime corruption / misexecution issue that appears after the LLVM-linked `MSDOS.SYS` image grows and starts exercising the shell-load path.

There are two distinct findings:

1. A real architectural integration issue on the ChickenDOS side:
   the DOS kernel previously sized its resident MCB block from the on-disk `MSDOS.SYS` file size. That is invalid for the LLVM-linked image because the live runtime footprint includes `.bss`. I fixed this locally by exporting `__kernel_runtime_end` from the linker script and using that to size the resident MCB block. This explains one class of corruption but does not eliminate the remaining runtime failure.

2. A remaining runtime corruption / misexecution issue that still looks LLVM-sensitive:
   even after accounting for runtime image size, the LLVM-linked kernel intermittently corrupts state during or around the `COMMAND.COM` lookup / load path. In the most useful trace, the initial MCB tail is correct after `initialize_mcb`, remains correct after `process_config_sys`, and is wrong by the time `load_command_com` tries to reserve the shell block.

The remaining issue is suitable for LLVM investigation because:
- the same code path is stable under the Watcom build,
- the LLVM-linked image is the only one showing this behavior,
- the failure point moves as the linked image shape changes,
- and some runs also show early loader-state corruption with no source-side change except image growth.

## Current Status

### What works

- The IA-16 toolchain now compiles the kernel C tranche used by ChickenDOS:
  - `memory_core.c`
  - `memory_kernel_bridge.c`
  - `memory_mcb_backend_kernel.c`
  - `memory_ext.c`
  - `xms_core.c`
  - `xms_api_bridge.c`
- `TOOLCHAIN=llvm make -j1 image` completes and produces a bootable floppy image.
- `ld.lld` now links the mixed IA-16 kernel path closely enough for runtime probing.
- Under `TOOLCHAIN=watcom`, the same XMS probe path passes and the DOS-visible XMS bridge works.

### What still fails

- `source .venv/bin/activate && TOOLCHAIN=llvm python3 tools/xms_probe.py --system chickendos ...`
  still times out without reaching a stable DOS shell / probe execution.
- The failure is runtime, not build-time.

## Primary Repro

From the ChickenDOS LLVM worktree:

```sh
TOOLCHAIN=llvm make -j1 image
source .venv/bin/activate
TOOLCHAIN=llvm python3 tools/xms_probe.py --system chickendos \
  --json-out /tmp/chickendos_xms_probe_llvm.json
```

Expected:
- ChickenDOS boots fully
- `COMMAND.COM` launches
- the probe runs and emits XMS markers

Actual:
- QEMU boots from floppy
- `IO.SYS` and often part of `MSDOS.SYS` execute
- no final DOS-visible probe markers appear
- the run times out with `TIMEOUT_LOGS`

Typical JSON result shape:

```json
{
  "systems": {
    "chickendos": {
      "status": "TIMEOUT_LOGS",
      "result": "TIMEOUT",
      "failure_reason": "NO_MARKERS"
    }
  }
}
```

## Instrumented Runtime Evidence

I added debugcon breadcrumbs to isolate the failure boundary.

### Boot loader / handoff breadcrumbs

`IO.SYS` emits markers like:
- `B` after BPB load
- `K` after kernel load
- `Cxxxx` for kernel start cluster
- `Sxxxx` for kernel size low word as seen by `IO.SYS`
- `Lxxxx` for data-start sector
- `Ixxxx....` for the first bytes of `IO.SYS` itself
- `H........` for the first four bytes actually loaded at `0x1200:0000`
- `P` / `F` for match / mismatch against expected kernel header bytes
- `J` before handoff to `MSDOS.SYS`

`MSDOS.SYS` emits markers like:
- `s`, `S`, `D`, `M`, `C`, `L` for successive init stages
- `Q...q..` for the initial MCB tail snapshot after `initialize_mcb`
- `R...r..` for the post-`CONFIG.SYS` MCB tail snapshot
- `1`, `2`, `3`, ... around `load_command_com`
- `a...m....t..o....z....` inside `allocate_command_block`
- `F` on fatal halt

### Most useful stable trace

One of the best traces was:

```text
BKC0004SF978L0021IFAB80090H5052BA02PJsSDMQ21E6q5AR21E6r5AC123am216Dt53TF
```

Interpretation:

- `C0004`: `IO.SYS` sees `MSDOS.SYS` starting at cluster `0x0004`
- `SF978`: `IO.SYS` sees the low 16 bits of `MSDOS.SYS` size as `0xF978`
- `L0021`: data area starts at LBA `0x0021`
- `IFAB80090`: `IO.SYS` header bytes are still its own expected bytes
- `H5052BA02`: bytes loaded at `0x1200:0000` match the expected `MSDOS.SYS` header prefix
- `P`: kernel header match succeeded
- `J`: handoff to `MSDOS.SYS`
- `sSDM`: kernel got through early init and `initialize_mcb`
- `Q21E6q5A`: immediately after `initialize_mcb`, `mcb_last_seg=0x21E6` and the tail block type byte is `0x5A` (`'Z'`), which is correct for a last MCB
- `R21E6r5A`: after `process_config_sys`, `mcb_last_seg` is still `0x21E6` and the tail type is still `'Z'`
- `C123`: `load_command_com` has progressed into the root lookup path
- `a m216D t53`: by the time `allocate_command_block` runs, `mcb_last_seg` has become `0x216D` and the type byte at that segment is `0x53`, not `'Z'`
- `T F`: tail-type check fails and the kernel halts fatally

The key fact is that the tail MCB is valid immediately after memory initialization and still valid after `CONFIG.SYS`, but it is wrong by the time shell loading reaches allocation.

## Observed Non-Determinism / Image-Shape Sensitivity

The failure is not perfectly stable.

As the LLVM-linked `MSDOS.SYS` image changes size, the trace can regress earlier. For example, another run showed:

```text
BKC0004S352CL0021IFAB80090H2EA39300FJ
```

Interpretation:
- `IO.SYS` still sees the correct start cluster `0x0004`
- but it sees the kernel size low word as `0x352C` instead of the expected `0xF9xx`
- and the first bytes loaded at `0x1200:0000` are `2E A3 93 00`, not the expected `50 52 BA 02`

That means some builds do not merely reach the shell-load corruption. They instead show earlier loader-state corruption where the low-memory metadata or actual loaded bytes are wrong, even though the on-disk root entry and on-disk first sector are correct.

This sensitivity to linked image shape is a major reason I suspect an LLVM / linker / relocation / codegen issue rather than a purely deterministic source bug.

## Verified Facts About The On-Disk Image

These were checked directly from the generated floppy image:

- `MSDOS.SYS` root entry is correct:
  - start cluster `0x0004`
  - file size `0xF95C` / `0xF978` / `0xF994` depending on the exact debug build
- first sector of on-disk `MSDOS.SYS` is correct:

```text
50 52 BA 02 04 B0 73 EE 5A 58 52 0E 1F 0E 07 5A
```

- first sector of on-disk `IO.SYS` is also correct

So the bad bytes seen at `0x1200:0000` are not coming from a malformed floppy image.

## Architectural Issue Confirmed On ChickenDOS Side

The LLVM-linked kernel has a live runtime size larger than the raw on-disk binary because of `.bss`.

Temporary ELF link analysis showed:
- `.text = 0xAEDC`
- `.data = 0x4A50`
- `.bss = 0x04DC`
- `__kernel_runtime_end ≈ 0xFDFC`

ChickenDOS had been sizing the resident DOS MCB block from the on-disk `MSDOS.SYS` file size only. That is wrong for the LLVM-linked image and definitely can place the tail MCB inside live kernel state.

I corrected this locally by exporting:

```ld
__kernel_runtime_end = .;
```

from [`msdos_sys_llvm.ld`] and then using `__kernel_runtime_end` in `initialize_mcb` instead of the on-disk file size.

This is a real ChickenDOS integration fix, not an LLVM bug.

However, after making this correction, the remaining runtime corruption still persists. So this is not the whole problem.

## Why This Still Looks LLVM-Side

After removing the known runtime-size bug, the remaining failure still has these properties:

1. The Watcom build does not show this corruption.
2. The LLVM-linked image does.
3. The failure boundary moves when the LLVM-linked image shape changes.
4. Some runs show a good `IO.SYS` view of the same on-disk image and later corruption in `MSDOS.SYS` state.
5. Other runs regress earlier and show incorrect loader metadata or wrong bytes loaded at `0x1200:0000` even though the image on disk is correct.

That combination suggests one of:
- bad relocation application in the raw binary link path
- a codegen issue around 16-bit data accesses / segment-relative addressing in the linked kernel
- miscompiled global data accesses whose failure becomes visible only after image growth
- or a memory clobber caused by misgenerated code in the root-directory / shell-load path

## Most Suspicious Runtime Boundary

The strongest current boundary is:

- `initialize_mcb` creates a valid tail MCB
- post-`CONFIG.SYS` state still shows the same valid tail MCB
- the corruption is visible by the time `load_command_com` reaches `allocate_command_block`

The source-level suspects in that window are:
- `find_root_entry`
- `find_directory_entry`
- `read_lba_esbx` in the kernel proper
- global accesses used by the root-directory scan path

Important observation:
- The synthetic `mem_sync_mcb_chain` path does **not** appear to run in the trace where the MCB tail is corrupted, so the corruption is not currently pinned on the C memory-export replay loop.

## Useful Repro Focus For LLVM Investigation

If I were reducing this on the LLVM side, I would focus on:

1. 16-bit global-data access correctness in a medium-sized mixed asm/C raw kernel binary
   - especially global words in the low `.data` region
   - especially segment-relative references in code that is not at the start of the image

2. Whether link/layout growth changes generated addressing assumptions
   - the failure boundary moves as `MSDOS.SYS` size changes

3. Any IA-16 relocation or codegen issue that could explain:
   - correct on-disk image
   - but wrong bytes or wrong metadata seen at runtime after boot

4. The kernel path around root-directory scanning and shell load
   - equivalent source path is stable under Watcom
   - corruption becomes visible there under LLVM

## Suggested LLVM Debug Questions

- Are all 16-bit absolute / section-relative data relocations in the `--oformat binary` IA-16 path being resolved the same way as in the temporary ELF form?
- Is there any truncation, wrap, or section-layout bug once the linked image approaches but does not exceed 64 KiB?
- Are mixed NASM OMF-derived objects and LLVM-generated IA-16 objects producing any relocation pattern that is applied differently in the final raw binary path?
- Is there a miscompile in code using many globals in the same translation unit, where image growth changes the chosen addressing mode or relocation form?

## Files Most Relevant To This Report

ChickenDOS side:
- `/home/blanham/projects/ChickenDOS/.worktrees/llvm-primary-toolchain/src/kernel/io_sys.asm`
- `/home/blanham/projects/ChickenDOS/.worktrees/llvm-primary-toolchain/src/kernel/msdos_sys.asm`
- `/home/blanham/projects/ChickenDOS/.worktrees/llvm-primary-toolchain/src/kernel/msdos_sys_llvm.ld`
- `/home/blanham/projects/ChickenDOS/.worktrees/llvm-primary-toolchain/src/kernel/int21/dir/dir.asm`
- `/home/blanham/projects/ChickenDOS/.worktrees/llvm-primary-toolchain/src/kernel/int21/memory/memory.asm`

Generated runtime logs:
- `/home/blanham/projects/ChickenDOS/.worktrees/llvm-primary-toolchain/build/logs/chickendos/debugcon.log`
- `/tmp/chickendos_xms_probe_llvm.json` and similar per-run JSON outputs

## Bottom Line

There was one real ChickenDOS bug: using file size instead of runtime end to size the resident kernel MCB block for the LLVM-linked image.

After correcting that, there is still a remaining runtime corruption / misexecution issue that:
- only appears on the LLVM-linked kernel,
- is sensitive to linked image shape,
- and currently manifests in or just before the `COMMAND.COM` lookup / allocation path.

That remaining problem is the one I want investigated on the LLVM side.
