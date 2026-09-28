# IA-16 aligned dword comparison execution test

Run with a built IA-16 toolchain, Ruby, Ninja, NASM, GNU ld (elf_i386), and QEMU:

```sh
QEMU_I386=/path/to/qemu-system-i386 ruby llvm/utils/ia16/compare32-runtime/run.rb \
  /path/to/llvm-build /path/to/new-output-directory
```

The runner builds through Ninja and runs without program deadlines. It checks
O0/O2/Os/Oz. The optimized assembly must contain both selected memory compares;
O0 retains the ordinary split lowering. C is compiled with
`-fno-strict-aliasing` because the current combine conservatively rejects
alias-tagged split memory operands.

For each optimization level, 21 calls test `< 20`, `<= 20`, and `>= 20` on
0, 19, 20, 21, 65535, 65536 and 4294967295 at SS:fffc, the largest aligned
16-bit dword offset. The fixture checks all seven GPR high halves, DS/ES/SS/SP,
the source value, and guards immediately below the object and at SS:0000.
DS=3000h, ES=4000h and SS=2000h. The `>= 20` function is deliberately retained
as a pair-lowering control. QEMU exit 33 means success; 65 means failure.

The shared interrupt-runtime bootloader loads the fixture at CS=1000h. Each
lane retains its Ninja file, objects, disassembly source, image and QEMU log;
`results.json` records exits and optimized compare counts. This tests semantics,
not physical 8088 timing.
