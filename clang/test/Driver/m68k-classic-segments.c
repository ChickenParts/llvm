// RUN: %clang --target=m68k-apple-classic -### %s -o Application.bin \
// RUN:   -Wl,--mac68k-segment-manifest,segments.json 2>&1 \
// RUN:   | FileCheck %s

// CHECK: "--mac68k-segment-manifest" "segments.json"

int main(void) { return 0; }
