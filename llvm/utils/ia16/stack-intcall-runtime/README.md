# Foreign-stack INT acceptance

```sh
IA16_BIN=/path/to/toolchain/bin IA16_RUNS=/mnt/build/llvm/stack-int-8086 \
  ruby llvm/utils/ia16/stack-intcall-runtime/run.rb
IA16_BIN=/path/to/toolchain/bin IA16_RUNS=/mnt/build/llvm/stack-int-386 \
  IA16_CPU=80386 ruby llvm/utils/ia16/stack-intcall-runtime/run.rb
```

The maintained Ninja graphs compile the same C fixture at O0/O2 in all five
memory models. An independent NASM handler inspects every input register and
all twelve words above the native IRET frame, replaces every output register,
sets DF/CF and clears IF. The C caller checks its original IF, DS, SS and SP.
The 386 handler additionally replaces all seven GPR high halves; the compiler
must preserve its full live register state rather than leaking those values.
Set `IA16_FRAME_POINTER=1` to additionally qualify a live compiler frame pointer.

The fixture uses CS=1000, DS=1100 and kernel SS=2000, with foreign stacks in
segments 3000 and 4000. It covers both full-register and AX-only return forms,
pre-INT SP=0, recursive calls through the same intrinsic site using the
published safe stack floor, and a handler unwinding the native frame plus nine
caller-register words before IRET to the original caller. Both abandonment
paths are followed by a fresh invocation. Four-byte debug-port receipts
independently record SS:SP at each hardretn continuation.

QEMU runs headless on a 486 CPU and exits through the debug-exit device; 33 is
success. `IA16_CPU=8086` qualifies the compiler's selected ISA floor but is not
an independent hardware-8086 execution claim. Each guest has a recorded owner
and QMP socket and is reaped. There is no wall-clock program timeout. A failed
or abandoned guest can be inspected through its task-owned QMP socket.

Raw real-mode acceptance does not certify a DOS kernel's application teardown,
InDOS bookkeeping, or actual Borland library integration. Those consumers use
the documented frame contract without compiler-generated recovery words.
