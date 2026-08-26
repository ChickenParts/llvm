#ifndef LLVM_MAC68K_INTERFACE_FIXTURE_EXTRA_H
#define LLVM_MAC68K_INTERFACE_FIXTURE_EXTRA_H

#include "InterfaceFixture.h"

typedef unsigned short UInt16;

typedef struct ExtraRecord {
  UInt16 tag;
  Ptr payload;
} ExtraRecord;

typedef struct ExtraBitRecord {
  UInt16 active : 1;
  UInt16 mode : 3;
  UInt16 reserved : 12;
} ExtraBitRecord;

#define kExtraInterfaceValue 0x1234
#define ExtraAlias(value) ExtraTrap(value)

extern Ptr gExtraPointer;
extern pascal SInt16 ExtraTrap(UInt16 selector)
    THREEWORDINLINE(0x3F3C, 0x0001, 0xA9FF);

#endif
