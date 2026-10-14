// RUN: %clang_cc1 -fsyntax-only -verify=disabled %s
// RUN: %clang_cc1 -x objective-c -fsyntax-only -verify=disabled %s
// RUN: %clang_cc1 -fsyntax-only -fgnu-import-reinclude -verify=enabled %s
// RUN: %clang_cc1 -fsyntax-only -fgnu-import-reinclude -fno-gnu-import-reinclude -verify=disabled %s
// RUN: %clang_cc1 -x objective-c -fsyntax-only -fgnu-import-reinclude -verify=enabled %s
// enabled-no-diagnostics

#import "Inputs/gnu-import-reinclude/reenter.h"
#undef IMPORT_REINCLUDE_MARKER
#include "Inputs/gnu-import-reinclude/reenter.h"
#ifndef IMPORT_REINCLUDE_MARKER
// disabled-error@+1 {{ordinary include after #import did not re-enter the header}}
#error "ordinary include after #import did not re-enter the header"
#endif

// A later #import still observes the import-once cache even after ordinary
// #include was allowed to re-enter the header.
#undef IMPORT_REINCLUDE_MARKER
#import "Inputs/gnu-import-reinclude/reenter.h"
#ifdef IMPORT_REINCLUDE_MARKER
#error "#import after #include re-entered an imported header"
#endif

// An ordinary include also records the file for a later #import.
#include "Inputs/gnu-import-reinclude/include-then-import.h"
#undef INCLUDE_THEN_IMPORT_MARKER
#import "Inputs/gnu-import-reinclude/include-then-import.h"
#ifdef INCLUDE_THEN_IMPORT_MARKER
#error "#import after ordinary include re-entered the header"
#endif

// Repeated #import remains include-once.
#import "Inputs/gnu-import-reinclude/repeated-import.h"
#undef REPEATED_IMPORT_MARKER
#import "Inputs/gnu-import-reinclude/repeated-import.h"
#ifdef REPEATED_IMPORT_MARKER
#error "repeated #import re-entered the header"
#endif

// Re-entering the header still evaluates its own include guard, while code
// outside that guard observes the new configuration.
#import "Inputs/gnu-import-reinclude/include-guard.h"
#define EXPORT_GUARDED_MACRO
#include "Inputs/gnu-import-reinclude/include-guard.h"
#ifndef GUARDED_SIDE_EFFECT
// disabled-error@+1 {{ordinary include after #import did not reprocess code outside the guard}}
#error "ordinary include after #import did not reprocess code outside the guard"
#endif
struct ImportReincludeGuardedType GuardedObject;

// #pragma once remains stronger than the compatibility rule.
#import "Inputs/gnu-import-reinclude/pragma-once.h"
#undef PRAGMA_ONCE_MARKER
#include "Inputs/gnu-import-reinclude/pragma-once.h"
#ifdef PRAGMA_ONCE_MARKER
#error "#pragma once header was re-entered"
#endif
