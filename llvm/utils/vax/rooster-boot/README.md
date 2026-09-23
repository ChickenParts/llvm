# Rooster VAX boot acceptance under SIMH

This standalone Ruby runner checks a previously built Rooster VAX ISO under a
SIMH VAXstation 3100 M30 emulator. It does not build LLVM or Rooster. Supply an
ISO produced by the LLVM toolchain, the SIMH executable, a fresh result
directory, and the expected Chick idle-loop address:

```sh
ruby llvm/utils/vax/rooster-boot/run.rb \
  --iso /path/to/rooster-vax-pvax.iso \
  --simh /path/to/vaxstation3100m30 \
  --output /path/to/new-boot-results \
  --idle-pc 0x80402cc0
```

The input ISO must contain the Rooster configuration anchors `timeout: 3` and
the quoted kernel path `boot://chick"`, each exactly once. The runner leaves
that ISO unchanged and creates two same-size variants in the result directory:

- The positive image changes `timeout: 3` to `timeout: 0`, selecting the
  documented immediate-default boot path. It must process 12 Crow requests by
  default, print Chick's greeting, and stop at the supplied idle PC. Use
  `--crow-requests COUNT` only when the pinned consumer's expected request
  count differs.
- The negative image makes the same timeout change and changes the quoted
  kernel path to `boot://xhick`. It must report the missing kernel and must not
  print Chick's greeting or reach the idle PC.

Before writing either image, the runner checks that the configuration anchors
are unique and that the only changed bytes are the expected timeout digit and,
for the negative case, the first byte of the kernel path. Each case gets its
own working directory and NVRAM file. The output retains both ISO variants,
generated SIMH command files, emulator logs, NVRAM files, and `manifest.json`
with input/tool hashes, changed offsets, expected markers, observations, and
process statuses. SIMH output streams directly to each log so a manually
interrupted run retains its partial output and a manifest state of
`interrupted`. The manifest records the supplied local ISO and SIMH paths.

The manifest proves which ISO bytes were tested, but it cannot prove which
compiler produced them. Keep a build-provenance record alongside it with the
LLVM source revision, Rooster source revision, build configuration, and exact
build commands/tool identities used to produce the input ISO.

There is no process timeout or external timeout wrapper. If a guest does not
reach its expected stop, interrupt SIMH manually; the output directory and
manifest preserve the run state. This runner validates the immediate-default
boot route only. It does not test interactive menu input or timer behavior, and
it is not a claim of complete VAX ISA or ABI support.
