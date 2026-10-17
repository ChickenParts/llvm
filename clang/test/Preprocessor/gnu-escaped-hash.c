// RUN: %clang_cc1 -std=gnu89 -fgnu-escaped-hash -verify -E -P %s | FileCheck %s --check-prefix=ENABLED
// RUN: %clang_cc1 -x objective-c -std=gnu89 -fgnu-escaped-hash -verify -E -P %s | FileCheck %s --check-prefix=ENABLED
// RUN: %clang_cc1 -x assembler-with-cpp -fgnu-escaped-hash -verify -E -P %s | FileCheck %s --check-prefix=ENABLED
// expected-no-diagnostics

#define OBJECT \#0
#define FUNCTION(x) \#x
#define FUNCTION_LITERAL(x) \#0
#define STRINGIFY(x) #x
#define PREFIXED(x) left \#x
#define MIXED(x) \# prefix ## x
#define SPLICE(x) \\
#x
#define SPACED(x) \ #x
#define COMMENTED(x) \/**/#x
#define DIGRAPH(x) \%:x
#define QUOTED "\#"
#define CHARACTER '\#'
#define PASTE_EMPTY_ADJACENT(x) \###x
#define STRINGIFY_AFTER_HASH(x) \##x
#define PASTE_EMPTY_SPLICED(x) \#\
##x
#define STRINGIFY_AFTER_HASH_SPLICED_INSIDE(x) \#\
#x
#define STRINGIFY_AFTER_HASH_SPLICED(x) \\
##x

// Identical redefinitions compare the normalized literal-hash token.
#define REDEFINED \#1
#define REDEFINED \#1
#define CROSSSPELLING \#2
#define CROSSSPELLING #2
#define PASTE_EMPTY(x) \# ## x

OBJECT
FUNCTION(word)
FUNCTION_LITERAL(word)
STRINGIFY(word)
PREFIXED(word)
MIXED(word)
SPLICE(word)
SPACED(word)
COMMENTED(word)
DIGRAPH(word)
QUOTED
CHARACTER
REDEFINED
CROSSSPELLING
PASTE_EMPTY()
PASTE_EMPTY_ADJACENT()
STRINGIFY_AFTER_HASH(word)
PASTE_EMPTY_SPLICED()
STRINGIFY_AFTER_HASH_SPLICED_INSIDE(word)
STRINGIFY_AFTER_HASH_SPLICED(word)

// ENABLED: {{^ *#0 *$}}
// ENABLED-NEXT: {{^ *#word *$}}
// ENABLED-NEXT: {{^ *#0 *$}}
// ENABLED-NEXT: {{^ *"word" *$}}
// ENABLED-NEXT: {{^ *left #word *$}}
// ENABLED-NEXT: {{^ *# prefixword *$}}
// ENABLED-NEXT: {{^ *#word *$}}
// ENABLED-NEXT: {{^ *\\ "word" *$}}
// ENABLED-NEXT: {{^ *\\ "word" *$}}
// ENABLED-NEXT: {{^ *\\"word" *$}}
// ENABLED-NEXT: {{^ *"\\#" *$}}
// ENABLED-NEXT: {{^ *'\\#' *$}}
// ENABLED-NEXT: {{^ *#1 *$}}
// ENABLED-NEXT: {{^ *#2 *$}}
// ENABLED-NEXT: {{^ *# *$}}
// ENABLED-NEXT: {{^ *# *$}}
// ENABLED-NEXT: {{^ *#"word" *$}}
// ENABLED-NEXT: {{^ *# *$}}
// ENABLED-NEXT: {{^ *#"word" *$}}
// ENABLED-NEXT: {{^ *#"word" *$}}
