#ifndef __CONDITIONALMACROS__
#define __CONDITIONALMACROS__

#error "the semantic importer must mask historical ConditionalMacros.h"

#define ONEWORDINLINE(a) = a
#define SEVENWORDINLINE(a, b, c, d, e, f, g) = {a, b, c, d, e, f, g}
#define TWELVEWORDINLINE(a, b, c, d, e, f, g, h, i, j, k, l) \
  = {a, b, c, d, e, f, g, h, i, j, k, l}

#endif
