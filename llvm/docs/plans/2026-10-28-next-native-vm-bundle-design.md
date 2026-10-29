# Maintained native PS.VM workflow

This implements the remaining maintained-workflow step of the accepted original
VM-generation plan. The source-faithful guest experiment and its result remain
independent acceptance evidence.

A standalone LANGUAGES NONE CMake project under windowserver/native-vm defaults
to OFF. Enabling NEXT_ENABLE_NATIVE_PSVM requires an explicit source-built PS
executable and its SHA256. The shared Clang preprocesses the original copyright
header; the original sed steps and package ordering generate the three recipe
resources. A checked-in manifest pins the 70 original scripts/recipes/headers.
Existing recipe validation is reused from scripts/stage_psvm_bundle.rb.

The nextstep-native-psvm-bundle Ninja target stages exact source bytes, the
selected executable, and new generation/restore launch scripts beneath a
private build's payload/nextvm. It creates nextvm.tar and a live bundle receipt
recording original inputs, actual generator commands, compiler dependencies,
tools/helpers and payload hashes. Host staging never executes M68k code. The
launch scripts operate only in /private/tmp/nextvm in a disposable guest and
preserve optional driver diagnostics.

A separate nextstep-native-psvm-import target is exposed only with an explicit
NEXT_PSVM_GUEST_RESULTS tar path. It verifies the current bundle and exact guest
payload, both status files and log markers, then imports the generated VM/logs
and an acceptance receipt. This proves only the exercised generation/restore
paths. It does not infer rendering, driver success, desktop or client support.
Guest ownership/boot/transfer/read-only export stays with the existing operator
acceptance workflow; these host targets do not launch arbitrary QEMU instances.

A shared-only extension of the old target would entangle SDK/link provenance;
a second untracked artifact script would leave the reproducibility gap intact.
The standalone profile reuses recipe checks while retaining explicit native
input and result boundaries.

Output roots must be canonical private directories under /mnt/build/llvm,
separate from all inputs. Reject symlink/hardlink output aliases and unsafe tar
members; reject changed source, tools, helpers, dependencies and payload bytes.
Failed validation invalidates old success receipts. Tests cover real recipe
output identity, changed inputs, failed reconfiguration, output aliases, and
corrupted guest results. A fresh headless guest run must qualify the maintained
bundle before reporting runtime success. No original C/header/assembly or
PostScript source edits, new compiler flags, SDK runtime substitution or shared
compiler configuration changes are part of this work.
