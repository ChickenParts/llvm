; RUN: llc -mtriple=vax-unknown-elf -verify-machineinstrs < %s -o /dev/null
; RUN: llc -mtriple=vax-unknown-elf -verify-machineinstrs -filetype=obj < %s -o %t.o

declare void @nested(ptr, i32, i32, i32)
declare ptr @llvm.stacksave()
declare void @llvm.stackrestore(ptr)

define i8 @dynamic_alloca(i32 %size) {
entry:
  %saved = call ptr @llvm.stacksave()
  %count = add i32 %size, 1
  %buffer = alloca i8, i32 %count, align 4
  store volatile i8 17, ptr %buffer, align 1
  %last = getelementptr i8, ptr %buffer, i32 %size
  store volatile i8 29, ptr %last, align 1
  call void @nested(ptr %buffer, i32 %size, i32 1, i32 2)
  %first = load volatile i8, ptr %buffer, align 1
  call void @llvm.stackrestore(ptr %saved)
  ret i8 %first
}
