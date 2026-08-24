#include <stddef.h>
#include <stdint.h>

static volatile uint32_t state;

struct Probe {
  uint32_t value;
  explicit Probe(uint32_t input) : value(input) { state += input; }
  ~Probe() { state ^= value; }
};

static Probe global_probe(3);

static Probe &local_probe(void) {
  static Probe probe(5);
  return probe;
}

extern "C" int main(void) {
  Probe &probe = local_probe();
  return state == 8 && probe.value == 5 && sizeof(uintptr_t) == sizeof(void *)
             ? 0
             : 1;
}
