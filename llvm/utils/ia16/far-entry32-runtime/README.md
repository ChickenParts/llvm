# IA16 foreign 386 far-entry runtime

This fixture checks the C-only `ia16_far_entry32` boundary in a headless
486 guest. It builds `monitor.c` and `finish.c` as DOS COM programs with Clang
and LLD through Ninja, installs them into a disposable DOS floppy image, and
runs the image in QEMU. The guest control flow and monitor are C; the indirect
`__far` function-pointer call emits the real `CALL FAR` instruction. The
linker defines `foreign_entry_offset` as an absolute alias so the C caller
constructs the relocated 16:16 target without depending on function-pointer
relocation representation.

The host GDB oracle waits for the guest's debugcon readiness record, releases
its C latch, and stops at each actual far-entry instruction. It seeds distinct
upper GPR halves while retaining the low halves and the hardware far-return
frame. For the two failure entries it also seeds distinct DS/ES/FS/GS values,
then checks the real-mode continuation, full GPR restoration, segment
restoration, ESP adjustment, and CF set. After recording and verifying the
actual RETF continuation, the oracle restores only the injected DS/ES values
to the fixture's original C data selectors before ordinary C resumes. The
third entry transfers to its original callsite in a 16-bit protected code
selector. The oracle checks the protected CS/DS/ES/SS selectors, zero high
ESP, FS/GS null, and CF clear. The C continuation checks PE, entry snapshots,
stack and GDT guards, GDTR, and the exact code/data/PSP descriptor bytes, then
restores DOS mode and exits through the normal batch file.

Run one optimization lane at a time with a Clang/LLD toolchain whose installed
`ia16intrin.h` matches this source tree, a disposable DOS floppy image, Ninja,
mtools, GDB, QEMU, and Ruby:

```sh
ruby llvm/utils/ia16/far-entry32-runtime/run.rb --opt=O0 TOOLCHAIN DOS_IMAGE NEW_OUTPUT
ruby llvm/utils/ia16/far-entry32-runtime/run.rb --opt=O2 TOOLCHAIN DOS_IMAGE NEW_OUTPUT
ruby llvm/utils/ia16/far-entry32-runtime/run.rb --opt=Oz TOOLCHAIN DOS_IMAGE NEW_OUTPUT
```

`TOOLCHAIN` is the Clang/LLD installation root, and each `NEW_OUTPUT` must not
already exist. The runner records the exact QEMU command, tool/input hashes,
entry observations, protected/real-mode return observations, and exit status
in `receipt.json`. Git source revisions are optional context; the recorded
input hashes identify the exact files used. It also retains the generated
Ninja file, disassembly, debugger transcript, QEMU log, and DOS image in that
output directory.

The debugger seed is an explicit host-side test precondition. It verifies the
compiler boundary with distinct full-width register values without adding
application assembly to the COM image. The test covers same-CPL real-to-
protected continuation on QEMU's 486; it does not claim a complete DPMI host or
physical-hardware qualification.
For the IA16 transparent entry, pass `--transparent`. The first two
calls return through real-mode RETF with the original CF, DF, IF and other
FLAGS intact. The debugger checks a canary directly below the documented
scratch area. The fixture still verifies the protected continuation and
return to DOS.
