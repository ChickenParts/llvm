/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Authored qualification fixture; the original providers remain unchanged. */
#include <pwd.h>
#include <stdio.h>
#include <string.h>

int main(void) {
  struct passwd *entry;
  entry = getpwnam("root");
  if (!entry || entry->pw_uid != 0 || strcmp(entry->pw_name, "root")) {
    puts("PASSWD217 name lookup failed");
    return 1;
  }
  entry = getpwuid(0);
  if (!entry || entry->pw_uid != 0 || strcmp(entry->pw_name, "root")) {
    puts("PASSWD217 uid lookup failed");
    return 2;
  }
  puts("PASSWD217 name and uid lookup passed");
  return 0;
}
