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

extern BigShared object; // expected-note {{previous declaration}}
extern LittleShared object; // expected-error {{conflicting types}}

extern BigShared *pointer; // expected-note {{previous declaration}}
extern LittleShared *pointer; // expected-error {{conflicting types}}

extern BigShared array[2]; // expected-note {{previous declaration}}
extern LittleShared array[2]; // expected-error {{conflicting types}}

typedef BigShared (*BigCallback)(BigShared *);
typedef LittleShared (*LittleCallback)(LittleShared *);
extern BigCallback callback; // expected-note {{previous declaration}}
extern LittleCallback callback; // expected-error {{conflicting types}}

// Distinct typedef names with the same effective storage order remain
// compatible for objects, pointers, arrays, and nested callback types.
extern BigShared same_object;
extern AlsoBigShared same_object;

extern BigShared *same_pointer;
extern AlsoBigShared *same_pointer;

extern BigShared same_array[2];
extern AlsoBigShared same_array[2];

typedef AlsoBigShared (*AlsoBigCallback)(AlsoBigShared *);
extern BigCallback same_callback;
extern AlsoBigCallback same_callback;
