// RUN: %clang_cc1 -triple x86_64-apple-macosx10.15.0 \
// RUN:   -fobjc-runtime=macosx-10.15.0 -O0 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=DEFAULT
// RUN: %clang_cc1 -triple x86_64-apple-macosx10.15.0 \
// RUN:   -fobjc-runtime=macosx-10.15.0 -fno-next-argument-evaluation-order \
// RUN:   -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=DEFAULT
// RUN: %clang_cc1 -triple x86_64-apple-macosx10.15.0 \
// RUN:   -fobjc-runtime=macosx-10.15.0 -fnext-argument-evaluation-order \
// RUN:   -O0 -emit-llvm -o - %s | FileCheck %s --check-prefix=RTL
// RUN: %clang_cc1 -triple x86_64-apple-macosx10.15.0 \
// RUN:   -fobjc-runtime=macosx-10.15.0 -fnext-argument-evaluation-order \
// RUN:   -O1 -emit-llvm -o - %s | FileCheck %s --check-prefix=RTL
// RUN: %clang_cc1 -triple x86_64-apple-macosx10.15.0 \
// RUN:   -fobjc-runtime=macosx-10.15.0 -fnext-argument-evaluation-order \
// RUN:   -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=RTL

extern int trace(int);
extern id get_receiver(void);

@interface Receiver
- (int)first:(int)first second:(int)second third:(int)third;
@end

int message_call(void) {
  return [get_receiver() first:trace(41) second:trace(42) third:trace(43)];
}

// Receiver evaluation remains ahead of explicit message arguments; only the
// argument expressions change order. The message send keeps selector and
// parameter positions unchanged.
// RTL-LABEL: define{{.*}} @message_call(
// RTL: [[RECEIVER:%.*]] = {{(tail )?}}call ptr @get_receiver()
// RTL: [[M43:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 43)
// RTL-NOT: call i32 @trace(i32{{.*}} 43)
// RTL: [[M42:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 42)
// RTL-NOT: call i32 @trace(i32{{.*}} 42)
// RTL: [[M41:%.*]] = {{(tail )?}}call i32 @trace(i32{{.*}} 41)
// RTL-NOT: call i32 @trace(i32{{.*}} 41)
// RTL: call i32 @objc_msgSend(ptr{{.*}} [[RECEIVER]], ptr{{.*}}, i32{{.*}} [[M41]], i32{{.*}} [[M42]], i32{{.*}} [[M43]])

// DEFAULT-LABEL: define{{.*}} @message_call(
// DEFAULT: [[RECEIVER_DEFAULT:%.*]] = call ptr @get_receiver()
// DEFAULT: [[MD41:%.*]] = call i32 @trace(i32{{.*}} 41)
// DEFAULT: [[MD42:%.*]] = call i32 @trace(i32{{.*}} 42)
// DEFAULT: [[MD43:%.*]] = call i32 @trace(i32{{.*}} 43)
// DEFAULT: call i32 @objc_msgSend(ptr{{.*}} [[RECEIVER_DEFAULT]], ptr{{.*}}, i32{{.*}} [[MD41]], i32{{.*}} [[MD42]], i32{{.*}} [[MD43]])
