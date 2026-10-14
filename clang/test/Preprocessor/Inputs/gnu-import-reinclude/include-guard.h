#ifndef CLANG_TEST_GNU_IMPORT_REINCLUDE_INCLUDE_GUARD_H
#define CLANG_TEST_GNU_IMPORT_REINCLUDE_INCLUDE_GUARD_H
struct ImportReincludeGuardedType {
  int value;
};
#endif

#if defined(EXPORT_GUARDED_MACRO)
#define GUARDED_SIDE_EFFECT 1
#endif
