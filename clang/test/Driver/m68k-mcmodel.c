// The m68k backend implements the small, medium and large code models, but the
// driver had no arm in its -mcmodel= validation switch, so it rejected all of
// them and the only way through was -Xclang.

// RUN: %clang --target=m68k-linux-gnu -### -c -mcmodel=small  %s 2>&1 | FileCheck %s --check-prefix=SMALL
// RUN: %clang --target=m68k-linux-gnu -### -c -mcmodel=medium %s 2>&1 | FileCheck %s --check-prefix=MEDIUM
// RUN: %clang --target=m68k-linux-gnu -### -c -mcmodel=large  %s 2>&1 | FileCheck %s --check-prefix=LARGE
// SMALL:  "-mcmodel=small"
// MEDIUM: "-mcmodel=medium"
// LARGE:  "-mcmodel=large"

// "kernel" must still be rejected: M68kTargetMachine::getEffectiveCodeModel()
// answers it with an llvm_unreachable, so accepting it would crash the backend.
// RUN: not %clang --target=m68k-linux-gnu -c -mcmodel=kernel %s 2>&1 | FileCheck %s --check-prefix=KERNEL
// KERNEL: error: unsupported argument 'kernel' to option '-mcmodel=' for target 'm68k-unknown-linux-gnu'
