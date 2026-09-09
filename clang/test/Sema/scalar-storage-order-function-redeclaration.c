// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -std=c11 -fsyntax-only -verify %s
// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -std=c11 -fsyntax-only -verify %s

struct Shared {
  int value;
};

typedef struct Shared
    __attribute__((scalar_storage_order("big-endian"))) BigShared;
typedef struct Shared
    __attribute__((scalar_storage_order("big-endian"))) AlsoBigShared;
typedef struct Shared
    __attribute__((scalar_storage_order("little-endian"))) LittleShared;

void by_value(BigShared value); // expected-note {{previous declaration}}
void by_value(LittleShared value); // expected-error {{conflicting types}}

void by_pointer(BigShared *value); // expected-note {{previous declaration}}
void by_pointer(LittleShared *value); // expected-error {{conflicting types}}

BigShared by_return(void); // expected-note {{previous declaration}}
LittleShared by_return(void); // expected-error {{conflicting types}}

void by_array(BigShared values[2]); // expected-note {{previous declaration}}
void by_array(LittleShared values[2]); // expected-error {{conflicting types}}

typedef void (*BigCallback)(BigShared *);
typedef void (*LittleCallback)(LittleShared *);
void by_callback(BigCallback callback); // expected-note {{previous declaration}}
void by_callback(LittleCallback callback); // expected-error {{conflicting types}}

// Repeated declarations using distinct typedefs with the same effective order
// remain compatible.
void same_order(BigShared *value);
void same_order(AlsoBigShared *value);
