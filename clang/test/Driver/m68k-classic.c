// REQUIRES: m68k-registered-target
// RUN: env MAC68K_RUNTIME_DIR=%S/../../../llvm/utils/mac68k \
// RUN:   %clang -### --target=m68k-apple-classic %s -o %t.bin 2>&1 \
// RUN:   | FileCheck --check-prefix=DEFAULT %s
// RUN: env MAC68K_RUNTIME_DIR=%S/../../../llvm/utils/mac68k \
// RUN:   %clang -### --target=m68k-apple-classic \
// RUN:     -Wl,--mac68k-format,applesingle %s -o %t.as 2>&1 \
// RUN:   | FileCheck --check-prefix=APPLESINGLE %s
// RUN: env MAC68K_RUNTIME_DIR=%S/../../../llvm/utils/mac68k \
// RUN:   %clang -### --target=m68k-apple-classic \
// RUN:     -Wl,--mac68k-format,binhex %s -o %t.hqx 2>&1 \
// RUN:   | FileCheck --check-prefix=BINHEX %s
// RUN: env MAC68K_RUNTIME_DIR=%S/../../../llvm/utils/mac68k \
// RUN:   %clang -### --target=m68k-apple-classic \
// RUN:     -Wl,--mac68k-input-resource-source,Resources.r \
// RUN:     %s -o %t-resources.bin 2>&1 \
// RUN:   | FileCheck --check-prefix=RESOURCES %s

// DEFAULT: "-cc1"
// DEFAULT-SAME: "-triple" "m68k-apple-classic"
// DEFAULT-SAME: "-nostdsysteminc"
// DEFAULT-SAME: "-ffreestanding"
// DEFAULT-SAME: "-fno-builtin"
// DEFAULT-SAME: "-ffunction-sections"
// DEFAULT-SAME: "-fdata-sections"
// DEFAULT-SAME: "-target-feature" "+reserve-a4"
// DEFAULT-SAME: "-target-feature" "+reserve-a5"
// DEFAULT-SAME: "-fvisibility=hidden"
// DEFAULT: "-internal-isystem" "{{.*}}llvm/utils/mac68k/include"
// DEFAULT: "{{.*}}python3{{.*}}"
// DEFAULT-SAME: "{{.*}}llvm/utils/mac68k/mac68k_link.py"
// DEFAULT-SAME: "--mac68k-clang"
// DEFAULT-SAME: "{{.*}}clang{{.*}}"
// DEFAULT-SAME: "--mac68k-ld-lld"
// DEFAULT-SAME: "{{.*}}ld.lld{{.*}}"
// DEFAULT-SAME: "--mac68k-runtime-dir"
// DEFAULT-SAME: "{{.*}}llvm/utils/mac68k"
// DEFAULT-SAME: "-o" "[[OUTPUT:.*\.bin]]"
// DEFAULT-SAME: "--"
// DEFAULT-SAME: "{{.*}}\.o"

// APPLESINGLE: "{{.*}}python3{{.*}}"
// APPLESINGLE-SAME: "{{.*}}llvm/utils/mac68k/mac68k_link.py"
// APPLESINGLE-SAME: "-o" "{{.*}}\.as"
// APPLESINGLE-SAME: "--"
// APPLESINGLE-SAME: "--mac68k-format"
// APPLESINGLE-SAME: "applesingle"
// APPLESINGLE-SAME: "{{.*}}\.o"

// BINHEX: "{{.*}}python3{{.*}}"
// BINHEX-SAME: "{{.*}}llvm/utils/mac68k/mac68k_link.py"
// BINHEX-SAME: "-o" "{{.*}}\.hqx"
// BINHEX-SAME: "--"
// BINHEX-SAME: "--mac68k-format"
// BINHEX-SAME: "binhex"
// BINHEX-SAME: "{{.*}}\.o"

// RESOURCES: "{{.*}}python3{{.*}}"
// RESOURCES-SAME: "{{.*}}llvm/utils/mac68k/mac68k_link.py"
// RESOURCES-SAME: "--mac68k-input-resource-source"
// RESOURCES-SAME: "Resources.r"

int main(void) { return 0; }
