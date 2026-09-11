# IA-16 bit-count runtime acceptance

Run `python3 run.py --build /path/to/llvm-build --out /new/output/directory`.
Requires NASM, QEMU, and the maintained IA-16 compiler, linker, objcopy and
builtins archive. The output directory must not already exist.

The fixture compiles the maintained IR count functions separately from a C
caller. It checks 8/16/32/64-bit leading zeros, trailing zeros, population count,
and nonzero poison variants over zero, all-ones, every one-hot value, and seeded
random values. CPU lanes are 8086 and 80386; caller optimizations are O0/O2/Oz
(the count IR uses llc O2 in the Oz lane). QEMU executes the arithmetic; object
emission independently enforces the historical CPU instruction floor. QEMU is
not an 8086 microarchitecture/timing oracle.

Exit 33 is success. A deliberate wrong leading-zero expectation must exit 67.
Results include image hashes and sizes. Boot failure exits 41; timeouts fail.
The fixed loader reads 120 sectors and the linker keeps the payload below the
private stack. No asynchronous interrupt or platform DOS acceptance is claimed.

The pure Python expected-value helper was supplied by Patty/Muse and checked
independently against string-based bit counts over all 8- and 16-bit values,
plus 32-/64-bit cases and invalid inputs (66,504 checks) before use here.
