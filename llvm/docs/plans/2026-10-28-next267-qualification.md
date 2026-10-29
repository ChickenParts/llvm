# NeXT aggregate-return qualification

Compiler changes `62f82574c4a0` and `cb8dfe475b5f`, plus the independent
interoperability fixture, were rebased into metachicken through `eec9c52a8974`.
Independent review found pragma-packed and bitfield layout hazards; both are
conservatively excluded recursively, with failing-before/passing-after tests.
Trivial C++ target ABI cases are included; nontrivial return classification is
preserved. Broader record layout and memory-mode A1 returns remain #268.

Private and shared Clang M68k lit suites each passed 8/8. The shared source was
coordinated, cleanly rebased and incrementally built with `ninja -j4 clang`:
16 jobs, no new LLVM build directory or configuration change. Compiler revision
is `eec9c52a89748a82b7c234c82c418c33aeb964ab`; SHA256 is
`48f1802965f73910716bcbd376147a9b940ac9b9e330177ca5d469646f391cc3`.
The shared compiler is `/mnt/build/llvm/metachicken-llvm/bin/clang`.
NeXT consumers must rebuild objects affected by aggregate-return signatures;
do not mix old hidden-sret and new register-result objects across those calls.
Other OS targets and argument classification are unchanged.

Independent original C/assembly fixture in a headless source-kernel guest:
old compiler exits 11 with shifted arguments; feature compiler exits zero and
prints `ABI_REGISTER_AGGREGATE_PASS union32 half16 pair64 float32`. The runtime
startup/archive hashes and receipts were checked against the qualified native
runtime link plan. Shared-compiler fixture output is compared separately with
the guest-tested feature executable. No SDK runtime substitution or alias was
needed for this fixture.

A fresh original WindowServer build produced all 18 groups (215 DEVELOP C
files, nine assembly inputs) and linked successfully, retaining only the
previously approved cacheimpl/fontshow source-repair profiles. It did not
change archived originals or mutate the prior accepted archive build. New
server SHA256:
`db57d3b611cf62d00869bfe0cab43fba87ac648b903a51a95ce314301d23cf5a`.

The maintained native-vm bundle generated a fresh PS.VM and restored arithmetic
with status zero. The stopped-image raw result archive SHA256 is
`dbf7005a5f4d6da0a6cd505a46d688b2bf982557aa6942314cda7f764561943b`;
the maintained import target accepted VM SHA256
`ee04e67eb8887eb221d6e732d7a9c3b4660c49e4c6b6a7931aaf4042a0d53c95`.
Original optional NeXTdimension warnings remain visible (#266).

Normal startup now replaces the console with a gray framebuffer and visible
cursor. The exported server log is empty; the former BitPiece assertion was
not observed. Keyboard ownership changed before the shell's PID-file probe
executed, so this run does not establish a lasting process, listener, events,
client drawing or full desktop. Those remain #267/#98 acceptance work; do not
infer them from a gray framebuffer or interpreter restore.

Artifacts, exact commands, hashes, full-resolution screenshots and read-only
stopped-image export receipt are under
`/mnt/build/llvm/next267-bitpiece-trace-20261028/`. QEMU/kernel were pinned;
all owned guests and exporters were stopped and host-visible cleanup verified.
