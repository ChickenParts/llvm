#ifndef LLVM_MAC68K_INTERFACE_FIXTURE_H
#define LLVM_MAC68K_INTERFACE_FIXTURE_H

typedef signed short SInt16;
typedef signed int SInt32;
typedef char *Ptr;
typedef pascal SInt32 (*GrowZoneProcPtr)(SInt32 needed);

typedef struct Point {
  SInt16 v;
  SInt16 h;
} Point;

enum FixtureConstants {
  kFixtureZero = 0,
  kFixtureAnswer = 42
};

enum {
  kAnonymousFixture = 7
};

#pragma parameter __A0 NewPtr(__D0)
extern pascal Ptr NewPtr(SInt32 byteCount) ONEWORDINLINE(0xA11E);

#pragma parameter DisposePtr(__A0)
extern pascal void DisposePtr(Ptr pointer) ONEWORDINLINE(0xA01F);

extern pascal void SysBeep(SInt16 duration) ONEWORDINLINE(0xA9C8);

extern pascal void TempDispatch(SInt16 ignored)
    THREEWORDINLINE(0x3F3C, 0x001D, 0xA88F);

extern SInt32 ExternalHelper(SInt32 value);

#endif
