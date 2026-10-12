/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */

#import <objc/Object.h>
#include <objc/objc.h>
#include <stdio.h>
#include <string.h>

static int checks;
static int failures;
static int initialized_count;
static int freed_count;

static void check(int condition, const char *label)
{
    ++checks;
    if (!condition) {
        ++failures;
        printf("FAIL %s\n", label);
    }
}

@interface NextOriginalObjCRuntimeBase : Object
- (int)baseValue;
- (int)sum:(int)left and:(int)right;
@end

@implementation NextOriginalObjCRuntimeBase
- (int)baseValue
{
    return 19;
}

- (int)sum:(int)left and:(int)right
{
    return left + right;
}
@end

@interface NextOriginalObjCRuntimeChild : NextOriginalObjCRuntimeBase
- (int)baseValue;
@end

@implementation NextOriginalObjCRuntimeChild
- init
{
    self = [super init];
    if (self)
        ++initialized_count;
    return self;
}

- (int)baseValue
{
    return [super baseValue] + 23;
}

- free
{
    ++freed_count;
    return [super free];
}
@end

@interface NextOriginalObjCRuntimeChild (RuntimeCoverage)
- (int)categoryValue;
@end

@implementation NextOriginalObjCRuntimeChild (RuntimeCoverage)
- (int)categoryValue
{
    return [self baseValue] + 7;
}
@end

/* Preserve selectors exported by objc-34 that the later SDK renamed. */
@interface Object (NeXTOriginalSuperClassSelectors)
+ superClass;
- superClass;
@end

int main(void)
{
    SEL category_selector = @selector(categoryValue);
    IMP self_implementation;
    id object;
    int index;

    check([nil self] == nil, "nil receiver returns nil");
    check(sel_isMapped(category_selector) == YES,
          "category selector is mapped by the runtime");
    check(sel_getUid("categoryValue") == category_selector,
          "selector lookup returns the mapped category selector");
    check(strcmp(sel_getName(category_selector), "categoryValue") == 0,
          "selector introspection returns its original name");

    [NextOriginalObjCRuntimeChild setVersion:2];
    check([NextOriginalObjCRuntimeChild version] == 2,
          "class version selects the historical new-and-init path");
    object = [NextOriginalObjCRuntimeChild new];
    check(object != nil, "class new allocates an instance");
    check(initialized_count == 1, "class new initializes the allocated instance");
    check([object self] == object, "self returns the same instance");
    check([object class] == [NextOriginalObjCRuntimeChild class],
          "instance class identifies the concrete class");
    check([object superClass] == [NextOriginalObjCRuntimeBase class],
          "instance superclass identifies its original superclass");
    check([NextOriginalObjCRuntimeChild superClass] ==
              [NextOriginalObjCRuntimeBase class],
          "class superclass identifies its original superclass");
    check([object isKindOf:[NextOriginalObjCRuntimeBase class]] == YES,
          "inheritance query includes the base class");
    check([object isMemberOf:[NextOriginalObjCRuntimeChild class]] == YES,
          "membership query identifies the concrete class");
    check(strcmp([object name], "NextOriginalObjCRuntimeChild") == 0,
          "instance name returns the original class name");

    check([object baseValue] == 42,
          "overridden method dispatches to super");
    check([object sum:0x1234 and:0x4321] == 0x5555,
          "inherited two-argument method dispatches through its base class");
    check([object respondsTo:category_selector] == YES,
          "instance selector introspection finds a category method");
    check([NextOriginalObjCRuntimeChild instancesRespondTo:category_selector] == YES,
          "class selector introspection finds a category method");
    check([object categoryValue] == 49,
          "category method dispatches through the original runtime");
    for (index = 0; index < 4; ++index)
        check([object categoryValue] == 49,
              "repeated category dispatch returns the cached method result");
    for (index = 0; index < 3; ++index)
        check([object sum:0x1234 and:0x4321] == 0x5555,
              "repeated inherited dispatch returns the cached method result");
    check([object methodFor:category_selector] ==
              [object methodFor:category_selector],
          "repeated category lookup preserves its cached implementation");

    self_implementation = [object methodFor:@selector(self)];
    check(self_implementation != (IMP)0,
          "method lookup returns an implementation for a mapped selector");
    check(self_implementation(object, @selector(self)) == object,
          "looked-up implementation follows the original IMP calling convention");
    check([object perform:@selector(self)] == object,
          "perform sends a selector resolved at run time");

    [object free];
    check(freed_count == 1, "instance free dispatches before Object deallocation");

    printf("LLVM-NEXTSTEP-ORIGINAL-OBJC-RUNTIME-PASS checks=%d failures=%d exit=%d\n",
           checks, failures, failures ? 1 : 0);
    return failures ? 1 : 0;
}
