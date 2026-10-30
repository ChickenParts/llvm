// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c23 -Wall -Wextra -Werror -verify %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=gnu23 -Wall -Wextra -Werror -verify %s
// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -std=c23 -Wall -Wextra -Werror -verify %s
// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -std=gnu23 -Wall -Wextra -Werror -verify %s
// expected-no-diagnostics

struct big;
struct little;
struct holder { struct big *b; struct little *l; };
struct big { unsigned value; } __attribute__((scalar_storage_order("big-endian")));
struct little { unsigned value; } __attribute__((scalar_storage_order("little-endian")));
int assign(struct holder *h, struct big *b, struct little *l) {
  h->b = b;
  b = h->b;
  h->l = l;
  l = h->l;
  return b == h->b && l == h->l;
}
