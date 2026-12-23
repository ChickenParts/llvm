// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
__thread int a_tls = 7;
static __thread int hidden_ie __attribute__((tls_model("initial-exec"))) = 29;
static __thread int local = 3;
static __thread unsigned char padding[0x9000] __attribute__((section(".tbss.padding")));
static __thread int distant __attribute__((aligned(64), section(".tbss.distant")));
extern __thread int b_tls;
extern __thread int b_ie __attribute__((tls_model("initial-exec")));
extern void migrate(void) __attribute__((returns_twice));

int *a_address(void) { return &a_tls; }
int *a_distant(void) { return &distant; }
unsigned char *a_padding(void) { return padding; }
int a_local(void) { return local + hidden_ie; }
int a_other(void) { return b_tls + b_ie; }
int a_switch(void) {
  int before = a_tls;
  migrate();
  return before + a_tls;
}
