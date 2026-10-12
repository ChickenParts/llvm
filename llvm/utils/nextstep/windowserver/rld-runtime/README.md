# Original SDK RLD runtime fixture

This isolated Ninja project builds small M68k executables with the pinned
NeXTSTEP 3.1 SDK and plain `MH_OBJECT` modules. Each executable asks the
original SDK `rld_load_basefile` to load itself, then calls `rld_load` on its
module, looks up `_rld_fixture_value`, and invokes it. Each phase prints a
separate marker and status; a successful module call prints value `42`.

The project watches and verifies SHA-256 pins for all five SDK inputs at
configure time: `usr/include/mach-o/rld.h`,
`usr/include/mach-o/loader.h`, `usr/include/streams/streams.h`,
`usr/lib/crt0.o`, and `usr/lib/libsys_s.a`. The checker verifies that SDK
archive member `librld.o` defines the absolute RLD APIs, and that the linked
executable carries the original fixed-VM library load command and those
absolute imports. The Ruby Mach-O reader records exact `__TEXT,__text` flags
and alignment for both the executable and module. The strict
`nextstep-rld-runtime-legacy-attributes` target requires zero section
attributes, which is the spelling accepted by the original loader. The regular
inspect target records the actual flags without changing them. The fixture
intentionally contains no debug information.

The separate `nextstep-rld-runtime-relocation-inspect` target checks a second
module variant: its caller defines `_rld_fixture_helper` to return `1`, while
the module calls that external function and adds `41`. The host check requires
the helper definition in the caller, an undefined helper reference in the
module, and an emitted relocation naming that symbol. The original NeXTSTEP
3.1 loader successfully resolved and executed this callback in the acceptance
run described below.

The inspector also records Mach-O load-command compatibility. The pinned
NeXTSTEP RLD source accepts segment/symbol-table, FVMLIB, thread, and identify
commands, but its input-object parser has no `LC_DYSYMTAB` case. The initial
issue #145 fixed-flags guest candidate still emitted that command, so the
original loader rejected the raw module at command 2; that blocker was tracked
as issue #146. The current fixed-toolchain output omits `LC_DYSYMTAB`, and the
maintained `nextstep-rld-runtime-legacy-load-commands` host check passes.

The selected NeXTSTEP 3.1 guest recorded the earlier boundaries. With the
baseline compiler, `rld_load_basefile` returned success, then `rld_load`
rejected the module's `__TEXT,__text` flags (`0x80000400`, `PURE_INSTRUCTIONS`
and `SOME_INSTRUCTIONS`). With the issue #145 fixed-flags candidate, the same
base-file phase returned success and the module's text flags were `0x00000000`,
but `rld_load` rejected load command 2 as unknown. The raw module was passed
directly to RLD in both trials; no object-byte rewriting or successful module
load claim is part of those receipts.

On 2026-10-12, source revision `95858a00fc11` passed both original-guest
trials: the constant module and the external-callback module each reported
base-file, module-load, and symbol-lookup success, call value `42`, and process
status `0`. Both modules were raw compiler objects; no object rewriting or
loader modification was used. Exact-byte transferred shell wrappers captured
the process status. Evidence, transfer checksums, and artifact pins are under
`/mnt/build/llvm/next98-asm-20261012/rld-runtime-guest/issue145-post146-20261012/`;
the result screenshots are `constant-result.png` and `relocation-result.png`.
This validates the small RLD fixtures, not full WindowServer desktop readiness.

Configure with Ninja and the existing canonical toolchain:

```sh
cmake -S llvm/utils/nextstep/windowserver/rld-runtime \
  -B /mnt/build/llvm/issue145-rld-runtime-20261012/build \
  -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE=llvm/utils/nextstep/windowserver/cmake/NeXTSTEPToolchain.cmake
ninja -C /mnt/build/llvm/issue145-rld-runtime-20261012/build \
  nextstep-rld-runtime-unit-tests nextstep-rld-runtime-inspect \
  nextstep-rld-runtime-relocation-inspect
```

The runtime executable is a guest artifact. Building and inspecting it on the
host does not claim RLD runtime acceptance; guest execution must be coordinated
separately.
