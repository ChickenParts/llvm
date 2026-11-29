// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <strings.h>

#if ELOOP != 40
#error "DOS32 ELOOP must use its stable POSIX value"
#endif

#if EINPROGRESS != 115
#error "DOS32 EINPROGRESS must use its stable POSIX value"
#endif

static int compare_ints(const void *left, const void *right) {
  const int a = *(const int *)left;
  const int b = *(const int *)right;
  return (a > b) - (a < b);
}

int main(void) {
  int values[] = {-1, 2, 5, 8};
  const int key = 5;
  if (bsearch(&key, values, sizeof(values) / sizeof(values[0]), sizeof(key),
              compare_ints) != &values[2])
    return 51;
  if (strcasecmp("Ruby", "rUbY") != 0 || strcasecmp("a", "B") >= 0)
    return 52;
  if (strncasecmp("ruby!", "RUBY?", 4) != 0 ||
      strncasecmp("ruby", "rubz", 4) >= 0)
    return 53;
  if (atol("-42") != -42L)
    return 54;
  if (puts("DOS32 Ruby API PASS") < 0)
    return 55;
  return 37;
}
