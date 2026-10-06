/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */

#import <objc/Object.h>
#include <stdio.h>

static int load_probe_status;

@interface NextOriginalObjCLoadProbe : Object
@end

@implementation NextOriginalObjCLoadProbe
+ load
{
    id object = [NextOriginalObjCLoadProbe new];

    if (object && [object self] == object) {
        load_probe_status = 1;
        puts("LLVM-NEXTSTEP-ORIGINAL-OBJC-LOAD-PASS before-main");
    }
}
@end

int main(void)
{
    if (!load_probe_status)
        return 1;
    puts("LLVM-NEXTSTEP-ORIGINAL-OBJC-LOAD-MAIN-PASS");
    return 0;
}
