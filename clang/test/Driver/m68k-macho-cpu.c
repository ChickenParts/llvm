// A Mach-O triple must preserve M68k and forward CPU selection to cc1.
// RUN: %clang -### --target=m68k-next-unknown-macho -mcpu=M68040 -c %s 2>&1 | FileCheck %s --check-prefix=MC68040
// RUN: %clang -### --target=m68k-next-unknown-macho -arch m68k -m68030 -c %s 2>&1 | FileCheck %s --check-prefix=MC68030
// RUN: %clang -### --target=m68k-next-unknown-macho -mcpu=68040 -c %s 2>&1 | FileCheck %s --check-prefix=MC68040
// RUN: %clang -### --target=m68k-unknown-linux-gnu -fobject-format=macho -mcpu=M68040 -c %s 2>&1 | FileCheck %s --check-prefix=FORMAT
// MC68040-NOT: error:
// MC68040: "-triple" "m68k-next-unknown-macho"
// MC68040-SAME: "-target-cpu" "M68040"
// MC68030-NOT: error:
// MC68030: "-triple" "m68k-next-unknown-macho"
// MC68030-SAME: "-target-cpu" "M68030"
// FORMAT-NOT: error:
// FORMAT: "-triple" "m68k-unknown-linux-gnu-macho"
// FORMAT-SAME: "-target-cpu" "M68040"
