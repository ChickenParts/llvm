# VAX dynamic TLS qualification

Run `ruby run.rb CLANG MC LLD LLC SIMH OUTPUT` with LLVM tools and SIMH VAX.
The optional trailing optimization levels select a subset of `O0 O2 Oz`.
The runner uses Ninja to build a real PIE and two independent shared ELF
objects, then an independent ELF32 loader oracle maps PT_LOAD segments,
initializes PT_TLS blocks, and applies the emitted RELA relocations.

The guest exercises local-exec, initial-exec, general-dynamic and hidden
local-dynamic references, including two TLS models for one imported symbol.
The shared library has a deliberately skewed PT_TLS segment, 64-byte aligned
TLS and a large zero-filled object. Two DTVs exercise migration while
checking independent thread contents and address equality across images.
The loader supports the exact VAX relocation forms used by these fixtures.
A deliberately incorrect initializer must fail before the success sentinel.
The executable also checks a nine-byte vector copy with adjacent canaries
and a vector comparison, covering the odd-sized-vector regression.

The small C resolver and the loader oracle are qualification fixtures. The
operating-system runtime is responsible for implementing the specified ABI,
including assigning module IDs and maintaining the current thread's DTV.
