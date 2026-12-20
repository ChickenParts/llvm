# IA16 size-sharing runtime probe

This freestanding guest checks every branch of a function with many common
failure exits, ten identical register-save prologues, repeated register-image
far calls, pushed-word interrupts and saved-vector chains with local and
staged images. The independent assembly entry checks the original caller's
stack, registers, DS, IF and DF, while the foreign procedures check and modify
word registers and return flags. The provider and stack use distinct segments.

Define absolute paths for source (this directory), clang, lld and objcopy
in a Ninja build directory. Include the local build.ninja, build, then run
`ruby run.rb BUILD_DIRECTORY`. For LTO set options to `-flto` and link_options
to `-mllvm -enable-machine-outliner=always -mllvm -x86-ia16-outline-epilogues`.
The runner uses a separate headless QEMU guest and checks its exit status.
To exercise another memory model, add the matching `-mmemory-model=` to
options. For medium and large models also set `asm_options = -DFAR_CODE`.
