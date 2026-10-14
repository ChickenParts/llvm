// RUN: %clang_cc1 -fsyntax-only %s

// This matches the relevant sys/boolean.h structure: the include guard
// protects declarations, while an export-controlled block follows it.
#include "Inputs/gnu-import-reinclude/include-guard-control.h"
#define EXPORT_GUARDED_MACRO
#include "Inputs/gnu-import-reinclude/include-guard-control.h"

#ifndef GUARDED_SIDE_EFFECT
#error "ordinary repeated include should process the block after the guard"
#endif

struct ImportReincludeGuardedType GuardedObject;
