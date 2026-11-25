# IA-16 DOS startup contract

The Clang tiny, small, medium, compact and large DOS startup profiles share a
bounded preflight before block resizing, BSS clearing, environment copying or
argument/environment vector construction. The preflight rejects malformed
environment and PSP data, arithmetic overflow or insufficient stack with
status 255.

## Input and stack bounds

- Environment block: at most 4096 bytes through the terminating double NUL,
  with at most 128 nonempty entries.
- DOS 3+ program-path trailer: the word after the environment double NUL must
  report one trailing string. DOS appends the fully qualified child pathname;
  startup requires its NUL within 260 bytes, including the NUL.
- PSP command tail: at most 126 body bytes, an exact CR at the length byte's
  position and no embedded CR or NUL.
- Arguments: at most 64 pointers including `argv[0]`. The fixed MZ parse
  scratch buffer remains 128 bytes; a valid maximum tail uses at most 127.
- Entry stack: 128 bytes by default before the first DOS version interrupt.
- Startup reserve: 1024 bytes by default after accounting for copied strings,
  near and far pointer vectors, `main` arguments and its near or far return
  frame. The null-environment path also includes its four-byte padding.

The reserve is exported as `__ia16_startup_stack_reserve`; the first-interrupt
minimum is `__ia16_startup_entry_stack_reserve`. The MZ profiles use the
linker-provided near-data stack floor and encode the 64KB top as SP zero. Tiny
uses `__heap_end_minimum` as its stack floor and SP `0xfffe` as its top. A
linker script may provide stronger values for these symbols. The limit is a
startup policy with a 1024-byte reserve; it does not claim to bound arbitrary
constructor, interrupt or application stack use.

The Ruby reference in `startup_contract.rb` specifies the same parser,
per-model pointer and call-frame costs, and exact-fit decision. Its tests cover
all five profiles, exact fit and one-byte-short decisions, input maxima and
one-past cases, DOS 2 and null-environment behavior, segment wrap, and the
existing quote/backslash parser rules.

## DOS EXEC qualification

`exec-parent.asm` is a real DOS parent. It builds a maximum-size environment
with 128 entries and lets DOS append the real child pathname. The FreeDOS 1.4
guest path is 88 bytes including its NUL: `A:\D0000001\D0000002\D0000003\D0000004\D0000005\D0000006\D0000007\D0000008\STARTUPX.EXE`
(the tiny profile uses `.COM`). This exercises a long real argv[0] path while
the parent passes ordinary quoted and escaped arguments and the maximum
environment and command-tail case. Each child records a constructor stack
sample before `main`. The parent plants a BSS byte and a stack-floor word
before each EXEC, verifies successful startup clears BSS without touching the
floor, checks that a malformed leading-empty environment returns 255 with both
sentinels unchanged, and checks that a one-byte-larger reserve does the same.
All five profiles run through this same guest contract.

For each model, the runner also links a default-configuration artifact with no
stack-floor or reserve overrides. Linker assertions verify that tiny uses
`__heap_end_minimum`, MZ uses `__stack_start`, both retain the 1KB reserve, and
the stack top uses the model's expected encoding. The exact-fit and refusal
guests use a computed floor so they exercise the startup boundary.

The runtime parser accepts a DOS 3+ pathname of up to 260 bytes including its
NUL. A second headless FreeDOS guest per profile uses a test-only, stackless
entry shim to allocate a separate guarded environment block, copy the full
4096-byte environment, and replace the DOS-appended trailer with 259 `P`
bytes plus NUL (260 stored bytes) or 260 `P` bytes plus NUL (261 stored
bytes). This avoids writing past FreeDOS's allocation for the real EXEC path.
The exact-fit child must reach `main` at its computed stack floor with its
argv[0], arguments and environment intact. The one-past child must return
status 255 before startup writes its seeded BSS or stack-floor sentinels. The
parent also checks guards after the synthetic path buffer. The original EXEC
path is still an ordinary 88-byte path, checked separately by the unmodified
startup lane. The shim changes only the test environment trailer before
jumping to the real startup object; it does not change consumer or FreeDOS
sources.

DOS 2 path omission and null-environment behavior remain covered by the Ruby
reference, not by a DOS 2 guest. The tiny profile also boots a separate
low-memory parent and `LOW.COM` child. The parent limits the child's allocation
to less than 64KB, requires startup to return 255 with a 0xe000 stack floor,
and checks its 64KB sentinel region before reporting `LOW-MEMORY-PASS`. This
exercises the emergency refusal stack while detecting writes outside the
loaded image. A guest-observed arithmetic-wrap refusal remains outside these
lanes; the reference tests cover arithmetic overflow and segment-wrap
controls. The guest constructor samples stack space before `main`, while the
sentinels check that refusal does not clear BSS or reach the configured stack
floor.

The test target is `test-ia16-dos-startup`. From the repository root, supply a
read-only IA-16 toolchain, a writable build-output directory, the isolated
Newlib source worktree and a bootable FreeDOS image through environment values:

```sh
IA16_TOOLCHAIN=/path/to/ia16/toolchain IA16_OUTPUT=/path/to/build-output IA16_NEWLIB_SOURCE=/path/to/ia16-newlib-worktree FREEDOS_IMAGE=/path/to/freedos.img ninja -f llvm/utils/ia16/dos-startup-runtime/build.ninja test-ia16-dos-startup
```

The runner generates a Ninja graph for all five assembly objects, probe
objects, exact/one-byte-short linked images and 260/261-byte path images, then
boots normal and path-boundary headless guests per profile with
`-display none`. It also boots the tiny low-memory guest. The runner records
source revisions, compiler and linker identities, source and linked-artifact
SHA-256 values, the FreeDOS image and kernel hashes, and each guest PID and
command. It waits for each guest's ISA debug-exit signal without a wall-clock
timeout and checks the host process list after the guest exits.
