#ifndef SCALAR_STORAGE_ORDER_MODULE_H
#define SCALAR_STORAGE_ORDER_MODULE_H

struct ModuleShared {
  unsigned value;
};

typedef struct ModuleShared
    __attribute__((scalar_storage_order("big-endian"))) ModuleBig;
typedef struct ModuleShared
    __attribute__((scalar_storage_order("little-endian"))) ModuleLittle;

#pragma scalar_storage_order big-endian
struct ModuleRecord {
  unsigned short value;
};

// Leave the pragma active inside the module deliberately. Its effect on the
// declaration above must serialize, but the pragma state itself must not leak
// into a translation unit that imports this module.

#endif
