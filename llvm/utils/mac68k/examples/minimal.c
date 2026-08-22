#include <MacTypes.h>

int main(void) {
  volatile UInt32 delay = 20000;
  while (delay != 0)
    --delay;
  return 0;
}
