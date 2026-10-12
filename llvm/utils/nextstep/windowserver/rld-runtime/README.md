# Original SDK RLD runtime fixture

This isolated Ninja project builds a small M68k executable with the pinned
NeXTSTEP 3.1 SDK and a plain `MH_OBJECT` module. The executable first asks the
original SDK `rld_load_basefile` to load itself, then calls `rld_load` on the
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

The inspector also records Mach-O load-command compatibility. The pinned
NeXTSTEP RLD source accepts segment/symbol-table, FVMLIB, thread, and identify
commands, but its input-object parser has no `LC_DYSYMTAB` case. Current LLVM
object output includes that command, so the separately named
`nextstep-rld-runtime-legacy-load-commands` check reports this second blocker.
The selected NeXTSTEP 3.1 guest reproduced both boundaries. With the baseline
compiler, `rld_load_basefile` returned success, then `rld_load` rejected the
module's `__TEXT,__text` flags (`0x80000400`, `PURE_INSTRUCTIONS` and
`SOME_INSTRUCTIONS`). With the fixed compiler, the same base-file phase
returned success and the module's text flags were `0x00000000`, but `rld_load`
then rejected load command 2 as unknown. The maintained host check reports
that command as `LC_DYSYMTAB`. The raw module was passed directly to RLD in
both trials; no object-byte rewriting or successful module-load claim is part
of this fixture.

Configure with Ninja and the existing canonical toolchain:

```sh
cmake -S llvm/utils/nextstep/windowserver/rld-runtime \
  -B /mnt/build/llvm/issue145-rld-runtime-20261012/build \
  -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE=llvm/utils/nextstep/windowserver/cmake/NeXTSTEPToolchain.cmake
ninja -C /mnt/build/llvm/issue145-rld-runtime-20261012/build \
  nextstep-rld-runtime-unit-tests nextstep-rld-runtime-inspect
```

The runtime executable is a guest artifact. Building and inspecting it on the
host does not claim RLD runtime acceptance; guest execution must be coordinated
separately.
