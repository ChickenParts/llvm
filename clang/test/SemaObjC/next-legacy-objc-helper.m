// RUN: %clang_cc1 -fnext-legacy-objc -fsyntax-only -verify=legacy %s
// RUN: %clang_cc1 -fsyntax-only -verify=strict %s

__attribute__((objc_root_class))
@interface Other { @private int secret; }
@end
__attribute__((objc_root_class))
@interface Root { int value; }
@end
static int before(Root *p) { return p->value; } // legacy-error {{instance variable 'value' is protected}} strict-error {{instance variable 'value' is protected}}
@implementation Root
static int own(Root *p) { return p->value; }
static int unrelated(Other *p) { return p->secret; } // legacy-error {{instance variable 'secret' is private}} strict-error {{instance variable 'secret' is private}}
@end
static int after_end(Root *p) { return p->value; } // strict-error {{instance variable 'value' is protected}}
@implementation Other
@end
static int after_other(Root *p) { return p->value; } // legacy-error {{instance variable 'value' is protected}} strict-error {{instance variable 'value' is protected}}
@interface Root (Category)
@end
@implementation Root (Category)
@end
static int after_category(Root *p) { return p->value; } // strict-error {{instance variable 'value' is protected}}
@interface Child : Root
@end
@implementation Child
@end
static int inherited(Child *p) { return p->value; } // strict-error {{instance variable 'value' is protected}}
static int parent_typed(Root *p) { return p->value; } // legacy-error {{instance variable 'value' is protected}} strict-error {{instance variable 'value' is protected}}
