# IA16 `argv` condition diagnostic

`fixture.c` is a small LLVM-owned runtime reproducer for a segmented-data
selector issue involving the weak/common `__argv` symbol. It retains the
alignment globals that expose the bad `__argv!` selector and checks the same
combined `argc`/`argv`/`environ`/`getenv` expression as the DOS SDK acceptance
fixture. Defining `SEPARATE_CHECKS` builds a passing control with the same data
layout and separate return codes.

Use a generated IA16 profile and DOSBox to compile and run the fixture as a
diagnostic. The original SDK acceptance fixture remains the end-to-end test.
With the shared compact profile at baseline `addde1699dfe`,
the combined fixture exits 10 and the `SEPARATE_CHECKS` control exits 0. The
selector mismatch is in the generated `argv != __argv` comparison; NOPing that
branch in a generated object makes the diagnostic return 0.

For an unmodified diagnostic build, source the generated profile and use Ninja
rules invoking the following commands (substitute paths as needed):

```sh
ia16_clang_compact -ffunction-sections -fdata-sections -c fixture.c -o combined.o
ia16_link_compact -Wl,--gc-sections combined.o -o COMBINED.EXE
ia16_clang_compact -DSEPARATE_CHECKS -ffunction-sections -fdata-sections -c fixture.c -o separate.o
ia16_link_compact -Wl,--gc-sections separate.o -o SEPARATE.EXE
```

In the headless DOS guest, set `I276=runtime` and invoke each executable with
`alpha "two words"`. Both unmodified executables must exit zero with a fixed
linker. The separate-check control's data declarations are the same, but its
code size and resulting image placement can differ.

`patch-branch.rb` can NOP one conditional branch in a generated `.o` file after
verifying its bytes. It was used to identify which comparison takes the common
failure path. For the reproducer build where the `argv != __argv` branch is at
`.text.main+0x713`, the invocation is:

```sh
ruby patch-branch.rb combined.o argv-compare-nopped.o 0x713 753e
```

Relink and run that output only to diagnose control flow. Patched executables
are not acceptance results.
