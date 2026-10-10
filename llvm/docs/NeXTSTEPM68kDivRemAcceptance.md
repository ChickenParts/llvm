# NeXTSTEP M68k signed div/rem acceptance

Issue #113's compiler implementation is `fb56cc0c5613`, integrated into
`metachicken`. The canonical consumer compiler at
`/mnt/build/llvm/metachicken-llvm` was rebuilt incrementally with Ninja after
private feature validation. Acceptance was recorded on 2026-10-10.

## Implemented behavior and boundaries

M68020+ signed i32 remainder and div/rem use native `DIVSL.L`: Dq contains the
32-bit dividend and quotient, and distinct Dr contains the remainder. The
instruction ties the input dividend to Dq and early-clobbers Dr to prevent
register allocation from discarding the remainder through register aliasing.
Quotient-only code retains the prior Dr == Dq encoding from #92. Earlier CPUs
retain their compiler-rt fallback. Narrow signed division behavior is retained.

MC supports signed/unsigned 32- and 64-bit-dividend pair encodings for data
registers, indirect, postincrement, predecrement, displacement, brief indexed
and immediate sources. Legal absolute and PC-relative source modes remain
unsupported and are tracked in #115; those forms currently report an error.
M68060's native i32 path uses the 32-bit form; no native execution claim is made
for its software-emulated 64-bit forms.

Arithmetic acceptance excludes zero divisors and signed INT_MIN / -1, which
are undefined LLVM inputs. The older exploratory 64-bit preparation sequence
in NeXTSTEPODRemainderCodegenProbe.md was never guest accepted and is not used
by this implementation.

## Independent checks

The private backend build passed all 157 M68k CodeGen and MC tests. Root repeated
that run and compared eight pair encodings byte for byte against GNU binutils
2.45: signed/unsigned, 32-/64-bit dividend, immediate, stack displacement and
address indirect forms. Both signedness and the dividend-size extension bit
were checked independently.

After updating the shared compiler, 552 maintained tests passed across
M68k CodeGen/MC, Mach-O MC, NeXTSTEP driver tests and IA16 CodeGen. The firmware
`helper-tests` Ninja target passed 91 Ruby tests / 476 assertions plus its
optimization-profile checks. These are the executed suites, not a claim that
all LLVM tests passed.

The maintained `nextstep-original-m68k-divrem` Ninja target compiles four
noinline operator functions at O1: remainder, quotient, both results, and
remainder under live D0-D7 register pressure. Ten independently fixed vectors
cover both operand signs, non-power-of-two divisors, INT_MIN with valid divisors
and INT_MAX. Each result is checked against fixed answers and explicit
compiler-rt __divsi3 / __modsi3 calls, including a live-register checksum.

The link checker establishes compiler-rt archive ownership through the link
map. With `NEXT_M68K_DIVREM_REQUIRE_NATIVE=ON`, all four candidate functions
contain zero helper calls and zero unresolved transfers. The old compiler
fails that native gate for the three remainder-using functions, demonstrating
the gate detects the original behavior. The checker uses independently probed
branch-PC semantics and rejects indirect transfers that it cannot resolve.

## Guest acceptance

An unchanged original NeXT Mach 2.2 mk108.28 guest on QEMU next-cube / M68040
executed each of these binaries successfully:

| Compilation | Vectors | Checks | Exit status |
| --- | ---: | ---: | ---: |
| Shared baseline 9a56f351eb9d | 10 | 110 | 0 |
| Baseline frontend IR + private fb56cc0c5613 backend | 10 | 110 | 0 |
| Updated shared fb56cc0c5613 normal Clang driver | 10 | 110 | 0 |

Private-backend and normal-driver candidate binaries have identical SHA-256
`a06049971bd5ebe66fbf6a424865446f03a406574a14998f06ceadaa1be2cf08`.
The guest was stopped and the original ROM/base-disk hashes rechecked unchanged.
This is arithmetic acceptance on the original guest, not acceptance of a
source-built kernel or newly built ROM.

Guest launch, hashes, packet capture, screenshots and result receipt are under
`/mnt/build/llvm/nextstep-bringup/guest-runs/issue113-divrem-20261010`.
The independent assembler oracle, frozen baseline/candidate ROMs, and Patty
review receipt are under `/mnt/build/llvm/issue113-results-20261010`.

## Original ROM measurement

The original RELEASE040 monitor was rebuilt through its maintained O1 recipe
and normal Clang driver, with the same source inputs and unchanged size gate.
The matched baseline uses compiler 9a56f351eb9d and overlay 86dace746500;
the candidate uses fb56cc0c5613. Archived inputs were preserved.

| Loadable allocation | Baseline | Candidate | Reduction |
| --- | ---: | ---: | ---: |
| __TEXT | 99,728 bytes | 99,424 bytes | 304 bytes |
| __DATA, including BSS | 28,944 bytes | 28,944 bytes | 0 bytes |
| Total | 128,672 bytes | 128,368 bytes | 304 bytes |

Raw Mach-O file size changed from 144,160 to 143,812 bytes; __LINKEDIT is not
part of the PROM loadable allocation. All 21 __modsi3 relocations in the frozen
baseline optical-driver object are absent from the candidate object.

The monitor still fails the unchanged 65,536-byte allocation limit by 62,832
bytes. It is not packaged or boot accepted. The bounded #113 implementation
does not finish #82's ROM monitor work.

## Reproduction

The existing canonical shared build was updated using:

```sh
ninja -C /mnt/build/llvm/metachicken-llvm -j 8 clang llc llvm-mc llvm-objdump
ninja -C /mnt/build/llvm/issue113-acceptance-20261010 nextstep-original-m68k-divrem
ninja -C /mnt/build/llvm/next82-o1-fixed-root-20261007 helper-tests
ninja -C /mnt/build/llvm/next82-o1-fixed-root-20261007 rom
```

The acceptance fixture's CMake cache enables
`NEXT_M68K_DIVREM_REQUIRE_NATIVE=ON`; the original-source overlay README documents
its maintained configuration. The final ROM command intentionally fails the
unchanged allocation gate after completing compilation and linking.

Patty 0.120.7 reviewed an earlier frozen implementation snapshot for $0.090484
within a separate $0.25 allowance. Its two encoding findings were already
corrected in the tested implementation. Runner-state and structured-output
routing problems were reported on existing Patty #513 and #524; a plain-text
review succeeded. Remaining allowance is $0.159516.
