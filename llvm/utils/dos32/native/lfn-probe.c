// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <fcntl.h>
#include <unistd.h>

int main(int Argc, char **Argv) {
  (void)Argv;
  int UseAlias = Argc > 1;
#ifdef __DJGPP__
  if (!UseAlias && !_use_lfn("A:\\"))
    return 23;
#endif

  const char *Path = UseAlias ? "DEEPNA~1.TXT" : "DeepName Control.txt";
  int Fd = open(Path, O_RDONLY | O_BINARY);
  if (Fd < 0)
    return 20;
  char Bytes[2];
  int Good = read(Fd, Bytes, sizeof(Bytes)) == sizeof(Bytes) &&
             Bytes[0] == 'Y' && Bytes[1] == '\n';
  return close(Fd) == 0 && Good ? 37 : 21;
}
