// RUN: %clang_cc1 -std=c11 -fsyntax-only -Wscalar-storage-order -verify %s

struct __attribute__((scalar_storage_order("big-endian"))) Packet {
  unsigned short length;
  unsigned short words[];
};

void flexible_array_rules(struct Packet *packet) {
  unsigned short *decayed = packet->words; // expected-warning {{address of array with reverse scalar storage order requested}}
  unsigned short (*whole)[] = &packet->words; // expected-warning {{address of array with reverse scalar storage order requested}}
  unsigned short *element = &packet->words[0]; // expected-error {{cannot take address of scalar with reverse storage order}}

  // Array-to-pointer conversion used solely for subscripting is not an address
  // escape and therefore does not warn.
  unsigned short value = packet->words[1];

  (void)decayed;
  (void)whole;
  (void)element;
  (void)value;
}
