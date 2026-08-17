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

// Repeating the same typedef name with the same effective order is valid.
typedef BigShared SameView;
typedef AlsoBigShared SameView;

// Opposite-order views of the same record must not be merged merely because
// ordinary canonical type comparison sees the same RecordDecl.
typedef BigShared DirectConflict; // expected-note {{previous declaration}}
typedef LittleShared DirectConflict; // expected-error {{redefinition of typedef.*incompatible scalar storage order}}

// Preserve the order carried through a chain of typedef sugar as well.
typedef BigShared BigAlias;
typedef LittleShared LittleAlias;
typedef BigAlias SugaredConflict; // expected-note {{previous declaration}}
typedef LittleAlias SugaredConflict; // expected-error {{redefinition of typedef.*incompatible scalar storage order}}
