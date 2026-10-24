// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Header-free fixture for authentic VC++ 2.x and the opt-in Clang EH ABI.
int cleanupTrace = 0;
int markerDestructions = 0;
struct Guard {
  int tag;
  Guard(int value) : tag(value) {}
  ~Guard() { cleanupTrace = cleanupTrace * 10 + tag; }
};
struct Marker {
  int value;
  Marker(int payload) : value(payload) {}
  ~Marker() { ++markerDestructions; }
};
int checks() {
  int rethrowCaught = 0;
  try {
    Guard outer(1);
    try {
      Guard inner(2);
      throw 17;
    } catch (int value) {
      if (value != 17) return 10;
      if (cleanupTrace != 2) return 11;
      throw;
    }
  } catch (...) {
    if (cleanupTrace != 21) return 12;
    rethrowCaught = 1;
  }
  if (!rethrowCaught) return 13;
  int classCaught = 0;
  int destructionsInCatch = -1;
  try { throw Marker(23); }
  catch (const Marker &value) {
    if (value.value != 23) return 20;
    classCaught = 1;
    destructionsInCatch = markerDestructions;
  } catch (...) { return 21; }
  if (!classCaught || markerDestructions != destructionsInCatch + 1) return 22;
  return 0;
}
extern "C" int entry() { return checks(); }
