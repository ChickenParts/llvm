#ifndef _ARCH_INCLUDE_H_
#define _ARCH_INCLUDE_H_

#ifndef __TARGET_ARCHITECTURE__
#define __TARGET_ARCHITECTURE__ __ARCHITECTURE__
#endif

#define ARCH_INCLUDE(prefix, suffix) #prefix __TARGET_ARCHITECTURE__ "/" #suffix

#endif
