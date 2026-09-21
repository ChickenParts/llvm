# VAX SIMH CPU smoke checks

This standalone Ruby utility executes LLVM-generated objects on a SIMH
VAXstation 3100 M30 CPU. It requires Ruby, a VAX-enabled LLVM build, GNU VAX
assembler/objcopy/nm, a VAX ELF linker (GNU ld or LLD), and the SIMH
`vaxstation3100m30` executable. It is not part of the default lit suite.

Pass absolute tool paths and a **new** output directory:

```sh
ruby run.rb \
  --llc /path/to/llc --clang /path/to/clang \
  --linker /path/to/vax-elf-ld --as /path/to/vax-elf-as \
  --objcopy /path/to/vax-elf-objcopy --nm /path/to/vax-elf-nm \
  --simh /path/to/vaxstation3100m30 --output /path/to/new-results
```

For LLD, pass its path as `--linker` and add `--lld`. Select a subset with
`--modes ir,c-O2`; only selected frontend tools are required. All three modes
(`ir`, `c-O0`, `c-O2`) run by default. C uses `--target=vax-unknown-elf` and
`-ffreestanding`; its addition callee is explicitly noinline.

LLVM emits objects directly. GNU as assembles the independent caller/checker;
the selected linker combines the objects and objcopy extracts the image. SIMH
loads it at physical address 0x1000 with PSL zero. Guest instructions check
subtraction, nested direct calls with a value live across both calls, indirect
CALLS, load/store, R6 preservation, and exact stack restoration. A final
breakpoint with R10=0x600dcafe indicates success. A second image deliberately
expects the wrong subtraction result; it must stop at that check with R10=1
and R0=14. The script checks CPU state, not merely emulator process exit status.

The output records tool/input hashes, compiler assembly, linker/simulator logs,
ELF hashes and observed registers. C modes also save predefined ABI macros and
compile assertions for integer/pointer widths. There are no process timeouts:
a defective guest that loops away from the final breakpoint may need operator
interruption. Each simulator invocation starts fresh, without ROM or disk boot.

This is a small scalar/call acceptance slice, not full ABI, floating-point,
operating-system or Rooster boot validation. A passing GNU-linked run does not
establish LLD correctness; select and test each linker independently.
