/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */

#import <objc/Object.h>
#include <stdio.h>

@interface NextOriginalObjCBase : Object
- (int)baseValue;
- (int)sum:(int)left and:(int)right;
@end

@implementation NextOriginalObjCBase
- (int)baseValue
{
    return 19;
}

- (int)sum:(int)left and:(int)right
{
    return left + right;
}
@end

@interface NextOriginalObjCChild : NextOriginalObjCBase
- (int)baseValue;
@end

@implementation NextOriginalObjCChild
- (int)baseValue
{
    return [super baseValue] + 23;
}
@end

int main(void)
{
    id object = nil;
    SEL self_selector = @selector(self);

    if ([object self] != nil)
        return 1;

    object = [NextOriginalObjCChild new];
    if (object == nil)
        return 2;
    if ([object self] != object)
        return 3;
    if ([object perform:self_selector] != object)
        return 4;
    if ([object baseValue] != 42)
        return 5;
    if ([object sum:0x1234 and:0x4321] != 0x5555)
        return 6;

    [object free];
    puts("LLVM-NEXTSTEP-ORIGINAL-OBJC-PASS checks=6");
    return 0;
}
