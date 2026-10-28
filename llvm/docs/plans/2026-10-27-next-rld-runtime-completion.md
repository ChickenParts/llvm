# Original RLD Runtime Completion Provider Plan

**Goal:** Qualify the four original standard setjmp/longjmp, sigstack, fsync and ftruncate assembly members as a default-off provider archive.

**Architecture:** A Ninja-only module preprocesses untouched STD sources using the existing GNU escaped-hash mode, assembles them with native M68040 llvm-mc and archives the ordered members. Pinned recipes, headers, dependencies, exact exports and actual tool/argument/output provenance are checked before producing a live receipt.

**Tech Stack:** CMake, Ninja, Ruby, Clang, llvm-mc, llvm-ar and llvm-nm.

1. Probe original source dependencies and external names/kinds against the pinned gen and sys Makefiles; test changed or missing pins and recipe membership.
2. Record actual preprocessing and assembly tool identities, commands, headers, generated assembly and object hashes for each member; test argument, producer and output mutations.
3. Produce a canonical ordered indexed archive, verify its producer and input hashes, and invalidate the receipt before each live check; test unsafe paths and missing output recovery.
4. Run isolated default-off, provider, and negative tests with Ninja. Record actual commands, hashes and the limit that compile/archive qualification does not establish guest behavior or full ISO longjmp semantics.

The standalone Ninja provider and negative-test targets passed under `/mnt/build/llvm/next264-rld-runtime-completion-20261027/build` using `/mnt/build/llvm/metachicken-llvm` and the original source and kernel roots from the existing provider profiles. Logs are `final-test.log` and `final-qualify.log` in the parent artifact directory. The final archive SHA256 is `e73bb89ad1cc89dac05a09694fb02742e83ab9314b60324cd45f2befc62a3fbd`; its receipt SHA256 is `625c29bdb6d8c3b34e41232b62b445356534eced8089bf1768e4eebeeef9761c`. The manifest pins 13 inputs, including both Makefiles and all actual four-source dependencies.

The archive order is setjmp, sigstack, fsync, ftruncate. Exports are code definitions `_setjmp`, `_longjmp`, `_sigstack`, `_fsync`, and `_ftruncate`. STD preprocessing uses `-DASSEMBLER -D__GNU__=1 -fgnu-escaped-hash`; native MC uses M68040 and register-prefix-optional mode. No profiling or FP_BUG define is supplied. Negative checks cover changed source pins, a repinned missing Makefile member, symbol kinds, compiler/MC argv and producer hashes, dependencies, generated assembly, objects, archive bytes, default-off configuration, symlink output guards, and missing depfile and provenance recovery. These checks establish source compilation and archive identity only; they do not establish guest behavior or full ISO longjmp semantics.
