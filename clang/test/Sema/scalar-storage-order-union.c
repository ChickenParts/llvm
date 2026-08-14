// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fsyntax-only -verify=le %s
// RUN: %clang_cc1 -triple powerpc64-unknown-linux-gnu -fsyntax-only -verify=be %s
// RUN: %clang_cc1 -triple x86_64-unknown-linux-gnu -fsyntax-only -Wno-scalar-storage-order -verify=disabled %s

struct __attribute__((scalar_storage_order("big-endian"))) BigEndian {
  int value;
};

struct __attribute__((scalar_storage_order("little-endian"))) LittleEndian {
  int value;
};

struct Native {
  int value;
};

union NativeWithBigEndian {
  struct BigEndian value; // le-warning {{type punning toggles scalar storage order}}
};

union NativeWithLittleEndian {
  struct LittleEndian value; // be-warning {{type punning toggles scalar storage order}}
};

union NativeWithBigEndianArray {
  struct BigEndian value[2]; // le-warning {{type punning toggles scalar storage order}}
};

union NativeWithLittleEndianArray {
  struct LittleEndian value[2]; // be-warning {{type punning toggles scalar storage order}}
};

union NativeWithPointers {
  struct BigEndian *big;
  struct LittleEndian *little;
};

union __attribute__((scalar_storage_order("big-endian"))) ExplicitBigEndian {
  struct Native native; // le-warning {{type punning toggles scalar storage order}}
  struct BigEndian same;
  struct LittleEndian little; // le-warning {{type punning toggles scalar storage order}} be-warning {{type punning toggles scalar storage order}}
};

union __attribute__((scalar_storage_order("little-endian")))
    ExplicitLittleEndian {
  struct Native native; // be-warning {{type punning toggles scalar storage order}}
  struct BigEndian big; // le-warning {{type punning toggles scalar storage order}} be-warning {{type punning toggles scalar storage order}}
  struct LittleEndian same;
};

#pragma scalar_storage_order big-endian
union PragmaBigEndian {
  struct Native native; // le-warning {{type punning toggles scalar storage order}}
  struct BigEndian same;
  struct LittleEndian little; // le-warning {{type punning toggles scalar storage order}} be-warning {{type punning toggles scalar storage order}}
};
#pragma scalar_storage_order default

#pragma scalar_storage_order little-endian
union PragmaLittleEndian {
  struct Native native; // be-warning {{type punning toggles scalar storage order}}
  struct BigEndian big; // le-warning {{type punning toggles scalar storage order}} be-warning {{type punning toggles scalar storage order}}
  struct LittleEndian same;
};
#pragma scalar_storage_order default
