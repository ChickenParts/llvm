// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// The fixture's loader publishes one DTV per simulated thread. A real runtime
// supplies its own resolver and thread-pointer helper.
struct tls_index { unsigned module, offset; };
unsigned current_tp;
unsigned *current_dtv;
unsigned first_tp, second_tp;
unsigned first_dtv[4], second_dtv[4];

void *__tls_get_addr(const struct tls_index *index) {
  return (void *)(current_dtv[index->module] + index->offset);
}
void migrate(void) {
  current_tp = second_tp;
  current_dtv = second_dtv;
}
void migrate_back(void) {
  current_tp = first_tp;
  current_dtv = first_dtv;
}
