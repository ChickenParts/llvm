# IA16 soft-float and compiler-rt abort acceptance

Build the complete archive with `bash build.sh SOURCE_ROOT TOOL_ROOT NEW_BUILD_ROOT`.
Use a pinned IA16 Clang tool directory. The archive is emitted beneath the build
root's `lib` directory; the exact subdirectory depends on CMake platform detection.
This uses compiler-rt's maintained CMake source lists, including generic soft-float
and 8086 assembly integer helpers. It does not assemble a hand-picked archive.

Run `python3 verify.py --tools TOOL_ROOT --archive ARCHIVE --sysroot SYSROOT
--dos-link-script DOS_COM_SCRIPT --dosbox DOSBOX_X --out NEW_OUTPUT_DIRECTORY`.
SYSROOT must contain target include and lib directories, generic newlib headers
under include/newlib, and a working DOS startup/runtime. DOS_COM_SCRIPT must be
the sysroot's LLD-compatible tiny-model linker script (without implicit GCC libs).
The output directory must not already exist. No installed tools or libraries are
replaced. DOSBox-X runs at its 8086 CPU setting and writes output plus exact DOS
exit checks for each executable. `results.json` records hashes and all verdicts.

The five lanes check:

* snprintf signed long-long, truncation, and floating formatting;
* binary32/binary64 arithmetic, ordered and NaN comparisons, conversions;
* a deliberately wrong addition expectation, which must exit 70;
* compiler-rt abort, whose INT3 handler returns twice and terminates on the third
  trap, proving that a returning handler cannot make the abort hook return;
* a replacement abort hook that returns, which the same harness rejects at exit 71.

The INT3 handler restores the original vector before terminating. The five lanes run in one
fresh DOSBox-X instance, so the fixture does not change a persistent DOS
installation. These are bounded arithmetic samples, not exhaustive IEEE-754
rounding, subnormal, exception-flag, or libm conformance tests.
