// RUN: %clang_cc1 -triple i686-pc-windows-msvc -std=c++14 -fmsvc2-eh -fexceptions -fcxx-exceptions -emit-llvm -o - %s | FileCheck %s
// RUN: %clang_cc1 -triple i686-pc-windows-msvc -std=c++14 -fexceptions -fcxx-exceptions -emit-llvm -o - %s | FileCheck %s --check-prefix=MODERN

struct Error {
  Error();
  Error(const Error &);
  ~Error();
};

int scalar_rethrow() {
  try {
    try {
      throw 7;
    } catch (int) {
      throw;
    }
  } catch (...) {
    return 1;
  }
}

int class_catch() {
  Error value;
  try {
    throw value;
  } catch (const Error &) {
    return 2;
  }
}

// CHECK-NOT: __CxxFrameHandler3
// CHECK-NOT: ??_7type_info@@6B@
// CHECK: @"??_R0H@8" = linkonce_odr global {{.*}} { ptr null, ptr null, [3 x i8] c".H\00" }
// CHECK-NOT: __CxxFrameHandler3
// CHECK-NOT: ??_7type_info@@6B@
// CHECK: @"??_R0?AUError@@@8" = linkonce_odr global {{.*}} { ptr null, ptr null,
// CHECK-NOT: __CxxFrameHandler3
// CHECK-NOT: ??_7type_info@@6B@
// CHECK: personality ptr @__CxxFrameHandler
// CHECK-NOT: __CxxFrameHandler3
// CHECK-NOT: ??_7type_info@@6B@
// CHECK-LABEL: define dso_local noundef i32 @"?class_catch@@YAHXZ"()
// CHECK: ehcleanup:
// CHECK: cleanuppad within none
// CHECK: call x86_thiscallcc void @"??1Error@@QAE@XZ"
// CHECK: cleanupret from
// CHECK-NOT: __CxxFrameHandler3
// CHECK-NOT: ??_7type_info@@6B@

// MODERN: @"??_7type_info@@6B@" = external constant ptr
// MODERN: @"??_R0H@8" = linkonce_odr global {{.*}} { ptr @"??_7type_info@@6B@", ptr null, [3 x i8] c".H\00" }
// MODERN: personality ptr @__CxxFrameHandler3
