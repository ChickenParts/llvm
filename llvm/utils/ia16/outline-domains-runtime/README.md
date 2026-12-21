# IA16 outlining domain and return ABI guest

This headless guest calls near and far C functions in separate input sections,
implicit text, and callee-cleanup functions with six- and eight-byte argument
lists. The independent 8086 caller checks each return value, the original SP,
the caller's stack canary and callee-saved registers. Far calls use actual
16:16 CALL instructions. The linker places the opted-in domains in one code
output section.

Create a Ninja file in a build directory defining `source`, `clang`, `lld`
and `objcopy` as absolute paths, then include `source/build.ninja`. Run Ninja
and `ruby llvm/utils/ia16/size-sharing-runtime/run.rb BUILD_DIRECTORY` from
the repository root. For full or ThinLTO set `options` to `-flto=full` or
`-flto=thin` and `link_options` to the `outline` options in `build.ninja` plus
`-mllvm -separate-named-sections`. The exit code identifies the failing call
if any of the checks fail.
