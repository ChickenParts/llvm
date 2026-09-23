# IA-16 full-width interrupt runtime

This fixture runs an 8086-targeted INT 15h dispatcher with a separately
targeted 386+ E820 service helper. It checks distinct high words for EAX,
EBX, ECX, and EDX, SS-qualified state access with SS different from DS,
full-width saved-vector input and output, edited FLAGS, AH=88h, E801h, and
8086-compatible fallback chaining at both O0 and O2.

Run `./run-runtime.rb` with `IA16_BIN` set to the built Clang and
llvm-objcopy directory. The runner uses NASM, GNU ld, Ruby, and QEMU's
`isa-debug-exit` device. QEMU exit 33 means success; other exits identify a
failed fixture assertion. The test program exits QEMU directly on both success
and failure.
