# RELEASE040 ROM size audit

**Audit date:** 2026-10-07
**Scope:** explain the maintained RELEASE040 O1 image size and choose safe next measurements. This audit does not change the compiler, CMake profile, original source, SDK, release configuration, or 65,536-byte allocation gate.

The actual O1 monitor fails the unchanged historical allocation gate. Its loadable Mach-O segments occupy **128,688 bytes**, which is 63,152 bytes over the 65,536-byte limit. The O1 image has not been packaged as a PROM or executed in a guest; the gate receipt says both were skipped after the size failure.

## Measured image and provenance

The O1 monitor is `/mnt/build/llvm/nextstep-bringup/next82-firmware-o1-20261007/build/rom/RELEASE040/bin/mon`, SHA-256 `9afbafad79a1e4ceb4cf0ee6e4082ba3699e058ccb3e566a698c872e9720896c`. Its size receipt is `/mnt/build/llvm/nextstep-bringup/next82-firmware-o1-20261007/evidence/o1-rom-allocation-gate.json`. That receipt identifies the ROM source worktree as dirty at source revision `ced0554b2ce5f549182add7057102d7be7795396`; the linked toolchain compiler revision is `1d5e90a8ed2e`. The ROM object files and output were built before later compiler changes, and are treated here as a frozen 1d/a7 profile. The receipt and source manifest, rather than the current shared toolchain, are the authority for these figures.

The corrected gate measures loadable segment virtual sizes and excludes `__LINKEDIT`, which is not loaded by the PROM. The O1 file is 144,176 bytes on disk, including 14,772 bytes of link-edit metadata. Its loadable allocation is:

| Image component | O1 bytes | Evidence |
| --- | ---: | --- |
| `__TEXT` segment virtual size | 99,744 | `llvm-readobj --sections` on `mon` |
| `__DATA` segment virtual size | 28,944 | includes zero-fill and segment padding |
| **PROM-loadable allocation** | **128,688** | unchanged 65,536-byte gate fails by 63,152 |
| File-backed `__TEXT` + `__DATA` | 128,656 | gate receipt |
| `__LINKEDIT` metadata | 14,772 | excluded from loaded allocation |
| Raw Mach-O file | 144,176 | not the size-gate measurement |

The `__DATA` segment has 28,912 file-backed bytes and 32 bytes of zero-fill/padding. Its `__data` section is 28,901 bytes; `__common` is 28 bytes and `__bss` is 3 bytes. This separates initialized data from the zero-fill tail and alignment instead of counting raw file bytes as ROM allocation.

The historical NeXTROM README gives a sample `size` result of text 38,840, data 26,588, BSS 12, DEC 65,440, hex `ffa0`. This is 96 bytes below the 65,536-byte requirement. The README places that example under its Release 0.8.30 build instructions, beneath a Release 0.8.31 changelog heading, so it is a historical comparison point rather than a freshly rebuilt binary proven to use the exact current RELEASE040 inputs. The archived reference README hash in the gate receipt is `2dbbe0464110050f8d1a0b499715dcad18eac70baf20f8238959c57e15411b48`.

The O0 root acceptance log at `/mnt/build/llvm/nextstep-bringup/next82-kernel-contract-20261007/rom-allocation-root-monitor.log` records 150,176 loadable bytes: `__TEXT` 120,912 and `__DATA` 29,264. O1 therefore reduces allocation by 21,488 bytes (14.3% of O0), including 21,168 bytes from `__TEXT` and 320 bytes from `__DATA`. That is a useful measured gain, but leaves O1 63,152 bytes over the fixed gate.

## Historical and maintained compiler recipes

The original `NeXTROM/conf/Makefile.next` says `CFLAGS=-O ${COPTS}`. `COPTS` supplies `-I. -I..`, the generated configuration identity, `-DMONITOR`, and `GDBOPTS`; the original RELEASE040 configuration sets MC68040/GENERIC, the release identifiers, NETBOOT/SCSIBOOT/ODBOOT/FDBOOT/SUN_NFS, and relocation `01000000`. Its `CC` and `AS` makeoptions select `cc` and `as`; the historical linker recipe is `/bin/ld -preload -segalign 0x10`.

The maintained O1 C compile uses `--target=m68k-next-nextstep -mcpu=M68040 -std=gnu89 -O1 -ffreestanding -fcommon -fwritable-strings -fno-builtin -fno-stack-protector -fno-pic -fno-unwind-tables -fno-asynchronous-unwind-tables -msoft-float`, the same RELEASE040 defines, and the generated/original include roots. Some original units use pinned output-only adapters in the build tree. The monitor link includes every one of the 34 manifest sources, the maintained standalone `memcpy.o`, and the toolchain `libclang_rt.builtins.a`; it does not use `-dead_strip` or a changed release manifest. The current maintained optimization profile accepts only 0 and 1 in `llvm/utils/nextstep/firmware/cmake/OptimizationProfile.cmake`.

The spelling `-O` in the historical Makefile and `-O1` in the Clang profile does not establish equivalent optimization passes or generated code. The original compiler binary and an original RELEASE040 object/image are not part of the archived source tree, so the profile cannot make an instruction-for-instruction comparison or assign the size delta to a specific LLVM defect. Keep this distinction explicit when comparing future candidates.

## Object-size profile

`llvm-size --format=sysv` was run on the 34 O1 RELEASE040 objects and the additional maintained `memcpy.o` from the frozen build directory. These 35 objects contribute 97,330 bytes of `__text`, 1,896 bytes of `__const`, 17 bytes of `__cstring`, 28,897 bytes of initialized `__data`, and 3 bytes of `__bss`. The link then pulls helper members from the builtins archive and aligns segments. The resulting `__TEXT` file-backed segment is 99,744 bytes; the direct object `__data` sum becomes 28,912 file-backed bytes in `__DATA` after 15 bytes of section padding.

The largest compiled code objects are:

| Original source | O1 object `__text` | `__const` | `__data` | O1 object SHA-256 |
| --- | ---: | ---: | ---: | --- |
| `dev/km.c` | 19,936 | 516 | 1,945 | `12fb93bfabd1017d41eb3df7ec323a752a023d61019bf81b34391c8181d0980a` |
| `dev/od.c` | 12,090 | 72 | 737 | `147b9b3f5129878baa6a5cf6d359e6e8d7408a416352c6deefa5852a52cc7afd` |
| `pot/POT.c` | 8,688 | 48 | 567 | `fe4d66a6fccd9a5b4a4d679aa26eeed45da3deef16849901944e9e7f8f7f6aaf` |
| `sys/main.c` | 7,174 | 464 | 3,851 | `46d72ebd450807d2c4429b589cb9f9b4c1bf597da9c702b9afa6d2abb73e8510` |
| `subr/prf.c` | 4,776 | 400 | 640 | `da6ed492abde957735a7838f9c34748c4d9da45adbf0f175777364a42416b447` |
| `dev/nvram.c` | 4,484 | 0 | 0 | `781ccc8c56b86dfc40d4bf5c6a9e03fe02bbe69dce461d362e2cfb54e2b2c140` |
| `boot/tftp.c` | 4,234 | 0 | 166 | `2ccd63cf42e49b4d3718f61f024264e3df77632976254c733b4fe50124ac2cbf` |
| `dev/sc.c` | 4,092 | 60 | 391 | `0f7757f6eab965ac6a85841a24ed64279a2efe4dd94281f6072e3ae210b98ede` |
| `boot/boot.c` | 3,308 | 16 | 1,068 | `3f29eb2694d915e9bd0a26806b0dff43702bde7fce74e84a1e2bef3a1aa8f0d6` |
| `dev/fd_cmds.c` | 3,042 | 44 | 123 | `d59a6bc9621b1673ca62fa15a7bbff7ed8fdb107ffd66b1e9f5473985f8b0930` |

The four largest code objects account for 47,888 bytes, about 48% of the final 99,744-byte `__TEXT` segment before link helpers/alignment. These are substantial original drivers and monitor logic, not evidence that the data section or link-edit metadata caused the size failure.

The largest initialized-data object is different:

| Original source | Object section | Bytes | Object SHA-256 |
| --- | --- | ---: | --- |
| `pot/pics.c` | `__data` | 17,046 | `e78b7d7b3cd979d802e791ccaa83f389368e9e112d316ed7d7c7352631396957` |
| `sys/main.c` | `__data` | 3,851 | `46d72ebd450807d2c4429b589cb9f9b4c1bf597da9c702b9afa6d2abb73e8510` |
| `dev/km.c` | `__data` | 1,945 | `12fb93bfabd1017d41eb3df7ec323a752a023d61019bf81b34391c8181d0980a` |
| `boot/boot.c` | `__data` | 1,068 | `3f29eb2694d915e9bd0a26806b0dff43702bde7fce74e84a1e2bef3a1aa8f0d6` |

`pot_pics.o` contains 17,046 bytes of initialized image data and no `__text`. The image tables account for about 59% of the direct objects' initialized data; ordinary instruction optimization will not remove them. Packing or dropping those assets would change the original monitor's behavior and require a new runtime/data format, so it is not a safe first size measure.

## Root cause assessment and next measurements

The measured gap is primarily in the loaded code segment: O1 has 60,904 more `__TEXT` bytes than the README sample's 38,840-byte text, while its file-backed `__DATA` exceeds the sample's 26,588 bytes by 2,324 bytes. Current source and object evidence identifies the highest contributors, but cannot prove how much of the historical gap comes from Clang lowering, compiler defaults, adapter-generated C, configuration-era source differences, or the old linker. No one backend defect has been established as the cause of the 63,152-byte gate failure.

One bounded codegen probe is justified after the shared toolchain is stable. In `dev/od.c`, `od_fsm` contains dynamic signed `%` expressions for block/sector arithmetic. Its O1 object has several `___modsi3` call relocations (including the call at `__text+0x72c`) and also contains a native `divs.l` at `__text+0x8f6`. Compare a tiny signed 32-bit remainder reproducer against the frozen object with the exact M68040 flags. Determine whether a legal quotient/remainder instruction form is available and smaller before proposing any backend change; preserve signed overflow, divide-by-zero, ABI, and exact MC/assembler behavior. These calls are a measurable, narrow lead, not an explanation for tens of kilobytes.

The next profile experiment should first compare `-O1` with a size-oriented candidate such as `-Oz` on the four largest code objects (`dev/km.c`, `dev/od.c`, `pot/POT.c`, and `sys/main.c`) using identical source adapters, defines, ABI options, compiler/toolchain revision, and section-size reporting. This is an isolated measurement only: the maintained profile still accepts only O0/O1, and this audit does not add an O2/Os/Oz profile. The candidate must then be measured on all original RELEASE040 units and runtime helpers, linked without dropping sources, and checked against the unchanged 65,536-byte gate and actual monitor behavior before it can be accepted. O1 currently leaves only 36,592 bytes of the total budget for `__TEXT` if `__DATA` remains at its present 28,944 bytes, so a small local win alone cannot establish feasibility.

Do not remove manifest units, shorten the release configuration, substitute fake handlers, compress or omit original assets, enable unproven dead stripping, change the size limit, or claim a monitor boot. Preserve the failed receipts and all original archive/SDK inputs while this work proceeds.
