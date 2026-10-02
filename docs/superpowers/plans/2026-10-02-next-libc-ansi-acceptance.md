# NeXT libc ANSI Acceptance Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the exact 42 C translation units in the original `libc/ansi/Makefile` as a maintained Ninja archive and exercise selected ANSI APIs in a guest fixture with link provenance.

**Architecture:** Keep the archived source tree, SDK, and historical Makefiles read-only. A Ruby helper will stage only the two evidence-backed source compatibility edits under the dedicated build directory, record source/output fingerprints, and reject path overlap or symlinks. CMake will compile all 42 original units, substituting staged copies only for `localeconv.c` and `strftime.c`; the latter drops an obsolete private header include whose eight cache declarations conflict with definitions in that same translation unit.

**Tech Stack:** Standalone CMake/Ninja cross-build, Ruby staging/provenance helpers, original NeXTSTEP SDK, pinned NeXTSTEP guest.

---

### Task 1: Preserve the reproduced baseline and map the exact inputs

**Files:**
- Read: `llvm/utils/nextstep/original/LibcTargets.cmake`
- Read: external `libc-34.1/libc/ansi/Makefile`, `localeconv.c`, `strftime.c`, `strftimeprivate.h`, and `usr.include/libc.h`
- Evidence: `/mnt/build/llvm/nextstep-bringup/libm-83/o0/libc-ansi-baseline.log`

- [x] Run the existing `next_libc_ansi` target with `ninja -k 0` and save the complete diagnostic log.
- [x] Confirm the CMake list equals the Makefile's exact 42 `CFILES` entries.
- [x] Record both failure classes and confirm `localeconv.c` does not use declarations unique to `<libc.h>`.

### Task 2: Stage the narrow source compatibility overlay

**Files:**
- Create: `llvm/utils/nextstep/original/prepare-libc-ansi.rb`
- Modify: `llvm/utils/nextstep/original/LibcTargets.cmake`
- Generated only below the build tree: `libc-34.1-ansi-compat/localeconv.c`, `strftime.c`, `strftimeprivate.h`, and fingerprint manifest.

- [x] Add the helper using the guarded staging pattern in `prepare-libdb.rb`: resolve and reject source/output overlap, reject symlink path components and staging entries, fingerprint inputs and outputs, and preserve timestamps on identical content.
- [x] Require exactly one `<libc.h>` include in `localeconv.c`; remove only that line in the staged copy. Preserve all declarations and code from `c.h`, standard headers, locale headers, and `defaults.h`.
- [x] Require exactly one `#include "strftimeprivate.h"` in `strftime.c`; remove only that line in the staged copy. Verify that the fingerprinted private header contains the eight stale `extern const char *` cache declarations that conflict with the file's local definitions; do not alter that header.
- [x] Verify all other staged bytes against their expected transforms.
- [x] Add all original Makefile C files in their existing order; substitute only staged localeconv/strftime paths and keep total unit count at 42.
- [x] Add CMake configure dependencies for all three source/header inputs and the helper; invoke it during configure and fail closed on unexpected input bytes or transform counts.

### Task 3: Add archive provenance and the bounded guest fixture

**Files:**
- Create: `llvm/utils/nextstep/original/libc-ansi-smoke.c`
- Create: `llvm/utils/nextstep/original/check-libc-ansi-link.rb`
- Modify: `llvm/utils/nextstep/original/LibcTargets.cmake`, `CMakeLists.txt`

- [ ] Link a guest executable against `next_libc_ansi`, with function-pointer calls that force archive references to `localeconv`, `setlocale`, `strftime`, `strtol`, and `strstr`. The link currently exposes duplicate strong FVMLIB exports; LLD precedence work is tracked by issue #88.
- [x] Add checks for the deterministic C-locale `lconv`, locale switching and rejection, source-specific fixed-time `strftime` directives plus exact-fit/undersized buffers, `strtol` values/end pointers/32-bit overflow errno, and ordinary/empty-needle `strstr` source behavior.
- [x] Have the post-link Ruby checker require global defined code symbols and map membership for `localeconv.c`, `setlocale.c`, `strftime.c`, `strtol.c`, and `strstr.c`, each associated with `libnext-original-libc-ansi.a`.
- [x] Add `nextstep-original-libc-ansi` depending on the archive and guest executable when the full runtime input is configured; retain the existing Mach-O/FVMLIB format gate.

### Task 4: Build and validate independent optimization levels

**Files:**
- Update: `llvm/utils/nextstep/original/README.md`
- Evidence under: `/mnt/build/llvm/nextstep-bringup/libm-83/o0` and `o1`

- [ ] Run `ninja -C /mnt/build/llvm/nextstep-bringup/libm-83/o0 -k 0 next_libc_ansi nextstep-original-libc-ansi` and the equivalent `o1` targets; keep full logs. The 42-member archives and fixture objects build at both levels; executable linking awaits issue #88.
- [ ] Verify the archive member count is 42 and the map/nm checks tie fixture references to the original ANSI archive.
- [ ] Have the root agent run the O0/O1 fixtures in the pinned guest and report exit/status/output evidence.
- [x] Document the exact scope, adapter transformations, hashes/provenance, tests actually run, and any remaining failures; do not claim full libc acceptance.
- [x] Run `git diff --check`, Ruby syntax checks, and review the final file set; root reviewed and cleared this checkpoint, which is being committed and pushed now.
