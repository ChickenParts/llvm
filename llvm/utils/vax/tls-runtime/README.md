# VAX local-exec TLS runtime qualification

Run `ruby run.rb CLANG MC LLD OBJCOPY NM SIMH OUTPUT` with the LLVM tools
and a SIMH VAX simulator. The runner builds independent `-O0`, `-O2`, and
`-Oz` programs using Ninja, then loads the binaries at their linked address.
An optional trailing list selects optimization levels.

The fixture tests both zero and nonzero PT_TLS alignment bias, two separately
compiled translation units, initialized and zero-filled TLS, and a 64-byte
aligned object beyond 32 KB. The test runtime supplies the hidden JSB/RSB
thread-pointer helper and simulates migration by replacing the current thread
pointer in a CALLS function. A wrong-address run checks the acceptance oracle.
No OS or hardcoded kernel thread-pointer address is required.
