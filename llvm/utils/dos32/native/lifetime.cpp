// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

extern "C" int puts(const char *);
extern "C" int atexit(void (*)());

namespace {
unsigned constructed;

struct Global {
  Global() {
    constructed = 42;
    puts("CTOR");
  }
  ~Global() { puts("DTOR"); }
};

Global global;
void onExit() { puts("ATEXIT"); }
} // namespace

int main() {
  if (constructed != 42 || atexit(onExit) != 0)
    return 7;
  puts("MAIN");
  return 37;
}
