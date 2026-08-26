#ifndef LLVM_MAC68K_HISTORICAL_CONDITIONAL_FIXTURE_H
#define LLVM_MAC68K_HISTORICAL_CONDITIONAL_FIXTURE_H

#include "ConditionalMacros.h"

#if !GENERATING68K
#error "classic profiles must select 68K generation"
#endif
#if GENERATINGPOWERPC || GENERATINGCFM || CFMSYSTEMCALLS
#error "classic profiles must not select PowerPC or CFM calls"
#endif

#if SystemSevenOrLater
extern pascal void System7Only(void)
    SEVENWORDINLINE(0x4E71, 0x4E71, 0x4E71, 0x4E71, 0x4E71, 0x4E71,
                    0xA9C8);
#else
extern pascal void System6Only(void)
    SEVENWORDINLINE(0x4E71, 0x4E71, 0x4E71, 0x4E71, 0x4E71, 0x4E71,
                    0xA9C8);
#endif

#if SystemSevenFiveOrLater
extern pascal void System75Only(void) ONEWORDINLINE(0xA9C8);
#endif

extern pascal void TwelveWordTrap(void)
    TWELVEWORDINLINE(0x4E71, 0x4E71, 0x4E71, 0x4E71, 0x4E71, 0x4E71,
                     0x4E71, 0x4E71, 0x4E71, 0x4E71, 0x4E71, 0xA9C8);

#endif
