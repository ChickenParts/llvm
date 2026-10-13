# Consumer source integrity audit

## Scope and correction (2026-10-13)

The maintained NeXT overlays rewrote staged consumer source despite preserving
the archived files. The user rejected this approach and authorized auditing and
undoing it. The rollback covers C/header edits, translated assembly, injected
diagnostics, and replacement headers or runtime shims used to hide incompatible
source or SDK APIs. External build configuration and original Makefile-generated
products remain supported. The explicitly approved addition of Git identification
alongside original build numbers is the only source-edit exception.

The audit and rollback are in progress. This document does not certify that all
transformations have been removed or that an unmodified build succeeds.

## Confirmed invalid acceptance paths

- WindowServer's default patch catalog rewrites 21 original C/header inputs.
  It includes Unix stream fork/teardown behavior changes associated with #152.
  Optional startup, event, and screen diagnostics inject additional code.
- WindowServer stages nine original assembly units through a translator and
  rewrites startup code. Its legacy Mach port closure (#140) includes inserted
  startup behavior and compatibility declarations.
- Original-library preparation edits libc, libdb, Objective-C, math, stdio,
  thread, and other source inputs. These require individual identity checks;
  a passing adapted-runtime fixture is insufficient.
- Firmware preparation rewrites standalone/ROM C and assembly. Preserve original
  Makefile generation and the authorized version identification separately.

Past guest observations are retained as observations of their actual patched
inputs. They cannot close original-source acceptance gates in #82, #98, #97,
or #147. The #152 closure must be reassessed as a genuine source/runtime defect;
it cannot be resolved by an unauthorized source repair. The #140 closure must
be reassessed against unchanged original compatibility implementations.

## Preserved compiler work

Do not roll back LLVM/Clang/MC/LLD fixes merely because an adapted consumer used
them. Native instruction encoding/decoding, relocation, ABI, driver, and linker
regressions remain independently valid. SDK-only diagnostic fixtures are our own
test code and may remain, provided they do not alter consumer compiler inputs.

## Completion evidence required

Record removed transformations and their introduction commits, verify original
and staged files byte for byte, reject stale transformation flags, and run the
maintained Ninja targets. Record real unmodified-source failures instead of
restoring an adapter to make the build pass. Revalidate runtime acceptance only
from an eligible unmodified build. No shared compiler rebuild is needed for
overlay-only rollback.
