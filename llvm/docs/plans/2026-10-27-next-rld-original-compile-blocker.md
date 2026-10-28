# Original RLD non-profile compile probe

Issue #264. At LLVM revision `f0d52d521859`, the unchanged `cc-31.1/ld`
`Makefile` selects 16 source members and generated `ld_vers.c`; the non-profile
probe uses `-DRLD`, without `-pg` or `-DSHLIB`. The Makefile SHA-256 is
`bf3e487808d8dc1420ad4acb4196f74ed366964505a0a410308b9d84a7baae7f`.
The original generation recipe is `vers_string -c ld > ld_vers.c`, using
`sgcmds-18/usr.bin/vers_string/vers_string.csh` (SHA-256
`60dc0be4d5983fc3aa80bc5619e7b55ae4acd9656a58ab43f2a18e5b02380106`).
The script derives `PROJECT` and revision from the nearest hyphenated working
directory ancestor and includes `USER` and `date` in its output. Preserve the
actual generator, command, working directory, environment, status, stderr, and
output when collecting a genuine generated version source.

On 2026-10-27 the shared tested clang (SHA-256
`287ea7c0af5d6798dd7fff82b3786b294f2e272e651ed2a00c6df82357cc0622`)
compiled 15 of the 16 unchanged C members. `symbols.c` (SHA-256
`c2d82c284f74a883916edca1d59f9d2037a102fb64ff50f24a24659c2101570f`)
failed at line 653: `#ifdef 0`, with `macro name must be an identifier`.
No generated version member was compiled. This is not an archive, link, or
runtime qualification, and the exact selected headers still require a reviewed
provenance and ABI closure. In particular, this exploratory command uses the
original kernel's `kern` include directory to resolve Mach interfaces; it does
not establish equivalence to the historically installed generated interfaces.

Reproduce with the following paths and flags. The first two include directories
represent the original Makefile's `-I.. -I../../include` from its object
subdirectory. The remaining paths select unmodified original libc and kernel
headers and SDK defaults. The already qualified pointer-target compatibility
mode is needed for original declaration qualifiers; the other target and legacy
flags match the existing provider profiles. This probe writes only under the
artifact directory and does not patch sources or headers.

```sh
root=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/cc-31.1
inc=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/libc-34.1/usr.include
kernel=/home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1
sdk=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31
out=/mnt/build/llvm/next264-rld-20261027
mkdir -p "$out"
for n in ld pass1 objects sections cstring_literals symbols fvmlibs layout specs pass2 generic_reloc rld sets 4byte_literals 8byte_literals literal_pointers; do
  TMPDIR="$out" /mnt/build/llvm/metachicken-llvm/bin/clang \
    --target=m68k-next-nextstep --sysroot="$sdk" \
    -fnext-pointer-target-qualifier-compat -I"$kernel/kern" \
    -I"$root/ld" -I"$root/include" -I"$inc" -I"$kernel" \
    -I"$sdk/usr/include/defaults" -DRLD -g -O -Wall \
    -DTARGET_PAGESIZE=8192 -mcpu=M68040 -std=gnu89 -fcommon \
    -fwritable-strings -fno-builtin -fno-stack-protector -fno-pic \
    -fno-unwind-tables -fno-asynchronous-unwind-tables -O1 -msoft-float \
    -Wno-error=return-mismatch -MD -MF "$out/strict-$n.d" \
    -c "$root/ld/$n.c" -o "$out/strict-$n.o" \
    >"$out/strict-$n.log" 2>&1 || printf '%s failed\n' "$n"
done
```

A rerun of the command above without int-conversion or incompatible-function-pointer
error demotions again produced 15 objects; `symbols.c` remained the only error.
No int-conversion or incompatible-function-pointer diagnostic occurred. No
additional call or prototype conversion compatibility option was used. Its
compiler diagnostics, objects and depfiles are in
`/mnt/build/llvm/next264-rld-20261027/strict-*`. The earlier exploratory
`qualified-*.log` files include actual argument vectors and the two now-removed
demotions; they are not evidence for the stricter rerun. Before the
compatibility flag was applied, original libc's `volatile void abort` declaration
conflicted with its `void abort` declaration; RLD also has qualifier differences
in `getsegbyname` and `internal_rld_load`. An exploratory `-U__GNUC__` run is
not accepted build evidence. The invalid directive remains with the qualified
flag. A faithful build requires resolving that compiler/source compatibility
blocker without rewriting the original input, then verifying the generated
version, every header dependency, producing tools and ordered archive/index,
full link extraction, and native runtime behavior independently.

## Archived preprocessor source and proposed scope

The archived `cc-31.1/cc/cccp.c` SHA-256 is
`a5fb73820ea3ff081df535d61149cdeb98bc69ac923b03f76c942faac600f904`.
Its `do_xifdef` (lines 3662–3692) scans `is_idchar`, including digits, then
looks up that exact run and inverts the result for `#ifndef`. For an absent
name this selects the `#else` branch of `#ifdef` and the first branch of
`#ifndef`. With no name or leading punctuation it treats the name as absent and
warns outside traditional mode. With a digit-leading name it warns under
`-pedantic`; otherwise extra text after the scanned name warns outside
traditional mode. The `else if` in the warning logic means the pedantic digit
warning takes precedence over the extra-text warning. `do_define` permits a
name beginning with a digit after a warning and installs it in the same lookup
table; `do_undef` uses the same identifier-character scan. Thus historical
`#ifdef 0` is not unconditionally false if `0` was defined. These are source
observations, not yet a claim that a particular shipped binary matches them.

For this RLD case, consider a **default-off**, deliberately limited compiler
mode that accepts exactly raw `0` as the operand of `#ifdef` and, if separately
verified, `#ifndef`, treating it as an absent name. Retain ordinary directive
trailing-token diagnostics and conditional nesting, and keep every other invalid
operand and invalid macro definition subject to normal diagnostics. The mode
would not implement historical numeric macro definitions, other numeric or
punctuation operands, or the complete historical warning policy. Tests would
need enabled and default-disabled cases, both branches, nesting, comments and
extra tokens, and rejection of other malformed operands and numeric definitions.
This is a design proposal pending user approval, not an implemented change.

A guest fixture for the separately sourced NeXTSTEP 3.1 preprocessor is at
`/mnt/build/llvm/next264-rld-20261027/ifdef-legacy-fixture.c`, SHA-256
`c7ae2bc3cef7257be0e63d1bf0ada5e5eb35263549373355d130b564613582de`.
It covers digit and punctuation operands, missing and trailing operands, and
numeric definition/undefinition under ordinary and pedantic settings. The guest
binary is the m68k slice of the Developer 3.1 media `cpp`, SHA-256
`809deaff1e46ac451dcc15686764cae0484cb3627504cab10e47e6cccbeb3674`;
its relationship to this archived source is not established by matching hashes.

### Shipped preprocessor guest observations

The separately sourced NeXTSTEP 3.1 m68k `cpp` was run on the pinned fixture in
both normal and `-pedantic` modes. Both selected the false branch for absent
`#ifdef 0` and the true branch for absent `#ifndef 0`. The other tested
undefined digit-leading operands, punctuation and missing operands also acted as
absent; trailing operands did not alter the selected branch. Normal mode warned
for punctuation, missing operands and trailing text; pedantic mode warned for
digit-leading operands instead of the trailing-text warning, as well as for
punctuation and missing operands.

Both runs exited 33: unlike the archived `cccp.c` source's warning in
`do_define`, this shipped binary diagnosed `#define 0` and `#undef 0` as invalid
macro names. Nevertheless, the output selected the defined branches after the
invalid definition and the undefined branch after the invalid undefinition. The
result therefore confirms the selected conditional behavior while explicitly
showing a source/binary diagnostic difference; neither failing run is a clean
acceptance of numeric macro definitions.

The extracted outputs are under
`/mnt/build/llvm/next264-265-version-generation-20261027/results/extracted/vers217`:

| File | SHA-256 |
| --- | --- |
| `cpp-normal.out` | `8e78074acdf5f1fb794cb7ae5f2b4e7c2a96ce475dfc695821ccca4313657bd5` |
| `cpp-normal.err` | `7a97458ec1e659c943ae63fa2b88a9790ac7446f9bc5086b93ec9ebc697f3abe` |
| `cpp-pedantic.out` | `8e78074acdf5f1fb794cb7ae5f2b4e7c2a96ce475dfc695821ccca4313657bd5` |
| `cpp-pedantic.err` | `dab4479e53513e371b8a15080c0b857e30354c108249e5f97dc53b6f9d684235` |
| `cpp-status.txt` | `3d0e3b012a62c7323f43310b6d4e5d9b884ea15bfbadd108f549c5c58e165c11` |

The same stopped guest produced original `vers_string -c ld` output with status
0 and empty stderr. `ld_vers.c` SHA-256 is
`d37549ff9417e2a21285acdd70d99dc577e89b0cd82fce8f0a51ac4f76ab3162`.
Generation provenance, working directory, environment and extracted output path
are recorded in
`/mnt/build/llvm/next264-265-version-generation-20261027/GENERATION-ACCEPTANCE.json`.
This generated source has not yet been incorporated into a qualified RLD build.
