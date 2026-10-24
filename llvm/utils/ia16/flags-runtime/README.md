# IA16 FLAGS runtime qualification fixture

This authored runtime fixture qualifies the candidate `<ia16intrin.h>` without
changing compiler headers or consumer sources. It builds the same C23 caller as
both an 8086-baseline floppy payload and a DOS COM program. The C caller uses
`__ia16_read_flags()` / `__ia16_write_flags(unsigned short)` before the CPU
guard. It calls `__ia16_read_eflags()` / `__ia16_write_eflags(__ia16_u32)` only
from a `noinline target("arch=i386")` helper after the guard succeeds. The
CPUID query uses `__ia16_cpuid(0, ...)` in a `noinline target("arch=i486")`
helper and is called only after readback shows that the EFLAGS ID bit is
writable.

The 386 guard is test code, not a consumer CPU policy: it toggles FLAGS mask
`0x7000` (IOPL and NT) with 16-bit instructions, keeps IF clear during the
challenge, checks the readback, and restores the exact saved FLAGS word before
returning. It never sets IF, DF, or TF. This probe is qualified only in real
mode; it is not a V86-safe or general privilege-mode detector. The separate
restricted-mode fixture owns the CPL3/V86 behavior.

## Build

Requires Ruby, Ninja, NASM, GNU `ld` with `elf_i386` support, an LLVM build with
IA16 Clang and `llvm-objcopy`, and a candidate header directory containing
`ia16intrin.h`.

```sh
ruby llvm/utils/ia16/flags-runtime/run.rb \
  --llvm-build /path/to/llvm-build \
  --header-root /path/to/candidate/clang/lib/Headers \
  --output /mnt/build/llvm/issue242-flags-runtime-20261024
```

The helper writes one `build.ninja` and builds the `flags-o0`, `flags-o2`, and
`flags-oz` targets. Each target emits both `O*/floppy.img` and `O*/flags.com`,
plus ELF files, generated C assembly, and maps. The floppy loader reads at most
eight sectors beginning at sector 2, so its read stays within a 9-sector track.
The COM link address is `0x100`; its startup preserves the incoming DOS stack,
uses a canaried private stack for C, checks segments and TF/IF/DF on return,
then restores the DOS stack before printing its marker and terminating through
INT 21h. The runner saves `build.ninja`, `build.log`, image SHA256 values,
input SHA256 values, and the `flags_runtime_receipt` symbol VMA/size for each
linked image in `receipt.json`. It does not launch an emulator.

Root-owned headless runs can use the COM images in DOSBox-X across the 8086,
80186, 286, 386, 486, and Pentium CPU models. The floppy images are for the
root-owned QEMU 486 and Pentium lanes. Expected observed result classes are
listed in `receipt.json`; the guest runner should retain its command, status,
marker/log, and captured `flags_runtime_receipt` alongside the build receipt.
The generated `guest-receipt.json` begins with an empty run list for those
root-owned results and is not an execution claim.

## Statuses

For the floppy image, startup writes the result byte to port `0xf4`; with the
QEMU `isa-debug-exit` device, the expected process status is `2 * AL + 1`. For
the COM image, DOS errorlevel and the printed marker identify the same result:

| Result byte | Floppy status | COM errorlevel | Meaning |
|---|---:|---:|---|
| `0x00` | 1 | 0 | Full FLAGS, EFLAGS, and CPUID leaf-0 pass |
| `0x11` | 35 | 1 | Limited: 386 FLAGS challenge did not pass |
| `0x12` | 37 | 2 | Limited: AC bit did not toggle |
| `0x13` | 39 | 3 | Limited: ID bit did not toggle; CPUID was not called |
| `0x14` | 41 | — | Floppy boot read failed |
| `0x20` | 65 | 32 | 16-bit FLAGS test failed |
| `0x21` | 67 | 33 | EFLAGS write/read restoration check failed |
| `0x22` | 69 | 34 | CPUID leaf-0 result failed after ID-bit support |
| `0x24` | 73 | 36 | Segment preservation failed |
| `0x25` | 75 | 37 | Stack or stack canary check failed |
| `0x27` | 79 | 39 | TF/IF/DF preservation or DOS entry check failed |

`flags_runtime_receipt` is a 48-word volatile record, with 16-bit words at
two-byte offsets. Its symbol VMA and size are recorded separately for each
floppy and COM ELF in `receipt.json`; use that VMA to capture the record from a
guest's memory. Fields:

| Byte offset | Field |
|---:|---|
| 0, 2, 4, 6 | magic, version, result, 386 FLAGS readback difference |
| 8–18 | 16-bit FLAGS before, target, observed, restored, control-before, control-after |
| 20–40 | EFLAGS before, AC attempt/restoration, ID attempt/restoration, probe bits |
| 42–58 | CPUID-called marker, maximum leaf, vendor EBX/ECX/EDX (low word then high word) |
| 60–66 | harness-check bits, boot flags, C-entry flags, C-return flags |
| 68–78 | boot SS:SP, C-entry SS:SP, C-return SS:SP |
| 80–94 | boot DS:ES, C-entry DS:ES, C-return DS:ES, boot CS, C-return CS |

`eflags_probe_bits` uses bit 0 for AC readback change, bit 1 for ID readback
change, and bit 2 for a preservation/restoration failure. `harness_checks` uses
bits 0/1/2 for TF/IF/DF, segment, and stack/canary failures. Status `0x00` is a
full pass; `0x11`–`0x13` are capability-limited results. A 486 is not assumed
to support CPUID. This fixture does not claim actual 8086/286/386 execution
until the corresponding DOSBox-X runs pass, and it does not claim qualification
in restricted mode.
