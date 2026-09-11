# IA-16 atomic fallback ABI execution tests

Run `python3 run.py --build /path/to/llvm-build --out /new/output/directory`.
Requires NASM, QEMU, and the built IA-16 clang, llc, linker, objcopy, and
compiler-rt builtins archive. The output directory must not already exist.

The fixture compiles LLVM atomic operations separately from C callers and
serial C library substitutes. It checks old/new values for 11 integer RMW
operations at 8/16/32/64 bits, including signed min/max boundaries, plus
compare-exchange success/failure and generic CAS calls for under-aligned
wide values. The C substitutes inspect memory-order arguments, including
different success/failure orders, to check the 16-bit C int calling ABI.
CPU lanes are 8086/80386/80486 at O0/O2. Native 486 word atomics and library
fallbacks must produce the same expected results. A deliberately incorrect
expectation must fail. Exit 33 indicates success; exit 67 indicates failure.

The Python oracle was written by Patty/Muse Contributor and independently
checked on 23,100 cases before integration. Results include binary hashes.

**The C substitutes are serial ABI probes, not a usable atomic runtime.**
This test does not establish concurrency, bus locking, interrupt safety, or
memory ordering under contention. Programs using the fallback must link a
platform-provided implementation of the standard `__atomic_*` functions.
No generic IA-16 libatomic or segmented atomic ABI is supplied here. The
fixture uses near data with DS=SS; existing segmented-pointer diagnostics
remain in force. QEMU is not a physical 8086 timing oracle.
