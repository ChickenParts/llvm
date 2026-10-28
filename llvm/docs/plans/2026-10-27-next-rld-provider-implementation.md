# Original RLD Provider Implementation Plan

**Goal:** Produce and qualify the original non-profile 17-member RLD archive without changing original inputs.

**Architecture:** Follow the existing sound provider's default-off Ninja profile and live receipt contract. Pin the original recipe, source and actual header dependencies; verify per-object producer, argv, exports, archive ordering and generated version provenance. Limit the conditional compatibility mode to symbols.c.

**Tech Stack:** CMake, Ninja, Ruby, Clang, llvm-ar and llvm-nm.

1. Derive the exact Makefile order, source and dependency hashes and observed definition kinds from clean compilation. Record the generated version acceptance identity. Test input rejection against missing and changed pins.
2. Add the default-off RLD target and build the unchanged C files with `-DRLD`, without profiling or shared-library options. Capture dependencies and producers with the existing sound contract. Test scoped flags and failure on warning escalation.
3. Verify all definition name/kind pairs and the generated public version symbols and stamp. Build a canonical indexed archive in Makefile order, verify byte identity and producer provenance; invalidate the live receipt before each qualification.
4. Exercise changed inputs, producer/argv/object/archive mutations, missing dependencies and sidecar recovery, unsafe output paths and default-off configuration. Run O0 and O1 with the feature compiler when available.
5. Record exact commands, pins, results and limitations. Archive/link qualification does not establish guest load, lookup, call or unload behavior.
