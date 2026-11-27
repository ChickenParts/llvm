// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

extern "C" void dos32_runtime_throw(int *CleanupSeen) {
  struct CleanupProbe {
    int *Seen;
    ~CleanupProbe() { *Seen = 1; }
  } Cleanup = {CleanupSeen};
  throw 42;
}
