# Toolchain builtins acceptance

Build the maintained IA-16 runtime using the profile and Ninja targets described
in `llvm/docs/SharedBuild.md`, then run:

```sh
ruby llvm/utils/ia16/toolchain-builtins-runtime/run.rb \
  /mnt/build/llvm/metachicken-llvm \
  /mnt/build/llvm/builtins-validation/abi
```

The runner needs Ruby, NASM, QEMU (`QEMU` may select an alternative executable),
and the toolchain's `clang`, `ld.lld`, and `llvm-nm`. It queries the archive using
Clang, compiles separate C callers at `-O0`, `-O2`, and `-Oz`, and links both
through the driver and directly through LLD. It does not build a substitute
runtime. The driver test uses `-nostartfiles` with a custom startup and linker
script, leaving default runtime linking enabled. `-nolibc` suppresses the
bare-metal libc dependency; it does not suppress compiler-rt. Set
`IA16_TARGET=ia16-none-elf` to run the same matrix for the bare-metal driver.

Each positive image checks 416 deterministic boundary/random vectors through direct
`__udivsi3`/`__lshrsi3` calls and compiler-generated callers. It checks DX:AX
results, BX/SI/DI/BP preservation, stack balance, DS/ES preservation, and distinct
DS/SS segments. Each optimization also runs a deliberately incorrect expected
result to verify the failure path. Successful QEMU exits are 33; expected failure
exits are 35. No execution timeout is imposed.

The runtime and C callers are compiled for `-march=8086` and the small-model
near ABI; NASM enforces `cpu 8086` for the harness and boot sector. QEMU executes
the real-mode ABI tests but does not emulate an original 8086 CPU's precise
instruction restrictions or timing. Check compiler output when investigating
instruction-selection regressions.

Run the same command against a relocated staged installation to validate that
runtime discovery and driver linking are independent of build-tree paths.
`results.json` records the compiler version, queried archive path/hash, payload
hashes, and each exit status.

## Direct-link consumers

Query the same target, CPU, and memory model used to compile the consumer:

```sh
LLVM_IA16_ROOT=/mnt/build/llvm/metachicken-llvm
IA16_BUILTINS=$("$LLVM_IA16_ROOT/bin/clang" \
  --target=ia16-pc-msdos -march=8086 -mmemory-model=small \
  --print-libgcc-file-name)
test -f "$IA16_BUILTINS"
```

Pass that path after objects in the existing `ld.lld` link command. For an
existing RIPLey CMake configuration, pass `-DIA16_BUILTINS="$IA16_BUILTINS"`.
New consumers can invoke the query with CMake `execute_process` and validate
that the returned file exists, avoiding any assumption about Clang's resource
version or build-directory layout. Normal compiler-driver linking selects the
runtime automatically; `-nostdlib` and `-nodefaultlibs` intentionally suppress it.
