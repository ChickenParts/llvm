# IA-16 WatCall runtime acceptance

This fixture compiles the issue's nested-call pattern with
`-fdefault-calling-conv=watcall`, then runs it with the maintained DOS runtime
profile in tiny, small, medium, compact and large memory models. The fixture
also exercises a mixed-width argument list whose suffix spills to the stack, a
near or far data pointer argument, an indirect function pointer call, and the
startup C call to `main`.

```sh
ruby llvm/utils/ia16/fastcc-runtime/run.rb \
  --profile /path/to/ia16-dos-install/profile.sh \
  --out /mnt/build/llvm/fastcc-runtime-acceptance \
  --emulator /path/to/dosbox
```

The runner defaults to `-Os`; select `--optflag=-Oz` or `--optflag=-O2` for a
separate fresh output directory when checking optimizer-sensitive lowering.
The regular run uses the translation-unit WatCall default. To qualify LLVM's
internal `fastcc` rewrite separately, pass `--internal-fastcc`; this leaves the
source at its C default, records optimized IR, and checks that the two calls to
the noinline `f` carry dynamic arguments and use `fastcc`. Volatile runtime
inputs prevent the optimizer from replacing the argument tests with constants.
The startup entry uses C calling convention and an explicit `main` assembler
name because `-fwatcom-compat` decorates other external C names.

```sh
ruby llvm/utils/ia16/fastcc-runtime/run.rb \
  --profile /path/to/ia16-dos-install/profile.sh \
  --internal-fastcc --optflag=-Oz \
  --out /mnt/build/llvm/fastcc-internal-abi-oz
```

For the issue 322 backend, size and dense-switch acceptance lane, include:

```sh
ruby llvm/utils/ia16/fastcc-runtime/run.rb \
  --profile /path/to/ia16-dos-install/profile.sh \
  --extra-source llvm/utils/ia16/fastcc-runtime/size-checks.c \
  --extra-source llvm/test/CodeGen/X86/Inputs/ia16-dense-switch.c \
  --extra-source llvm/utils/ia16/fastcc-runtime/jump-dispatch.c \
  --optflag=-Oz \
  --out /mnt/build/llvm/fastcc-runtime-size-oz
```

Each model gets a dedicated Ninja build graph and the model-specific compiler,
linker script, startup object, Newlib, libgloss and builtins from `profile.sh`.
The run writes image hashes, build logs, DOS receipts and emulator ownership
metadata to the fresh output directory. DOSBox runs with SDL offscreen output;
the runner stops and reaps its process group after the guest writes its receipt
and sets no execution deadline.

Additional test translation units can be supplied with repeated
`--extra-source PATH` options. Each is compiled with the WatCall TU default and
linked with the base fixture. An additional TU must define
`int ia16_fastcc_extra_test(void)`; the base program calls it using the same
WatCall convention and treats a zero result as failure. This lets backend
acceptance checks reuse the same five-model Ninja build and DOS guest run.

For far-member acceptance, use `--extra-source
llvm/utils/ia16/fastcc-runtime/far-member-test.c` alone. It allocates a separate
DOS memory block, checks fixed-segment far loads and stores across offset wrap,
checks huge loads and stores across a 64 KB boundary, invalidates ES between
member reads, and frees the block. Run fresh `-Oz` and `-O2` lanes. Integer
conversions to `__huge` take a linear address; a packed `mkfp` integer is not
that address. The fixture explicitly forms `(segment << 4) + offset` before
converting it to a huge pointer.
