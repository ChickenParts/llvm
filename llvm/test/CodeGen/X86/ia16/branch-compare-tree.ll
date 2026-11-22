; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 < %s | FileCheck %s --check-prefix=IA16
; RUN: llc -mtriple=i386-unknown-linux-gnu -mcpu=i386 -O2 < %s | FileCheck %s --check-prefix=I386

; IA16 should branch directly for nested OR-of-equality trees. Preserve the
; compact AND reduction and materialize a boolean tree when its value is live.
declare void @consume_i1(i1)

define i16 @or_eq_tree(ptr %a, ptr %b, ptr %c) {
entry:
  %ca = icmp eq ptr %a, null
  %cb = icmp eq ptr %b, null
  %ab = or i1 %ca, %cb
  %cc = icmp eq ptr %c, null
  %abc = or i1 %ab, %cc
  br i1 %abc, label %return, label %store

store:
  %av = load i16, ptr %a, align 2
  %bv = load i16, ptr %b, align 2
  %sum = add i16 %av, %bv
  store i16 %sum, ptr %c, align 2
  br label %return

return:
  %result = phi i16 [ 1, %entry ], [ 0, %store ]
  ret i16 %result
}

define i16 @and_eq_tree(ptr %a, ptr %b, ptr %c, ptr %out) {
entry:
  %ca = icmp eq ptr %a, null
  %cb = icmp eq ptr %b, null
  %ab = and i1 %ca, %cb
  %cc = icmp eq ptr %c, null
  %abc = and i1 %ab, %cc
  br i1 %abc, label %store, label %return

store:
  store volatile i16 1, ptr %out, align 2
  br label %return

return:
  ret i16 0
}

; The nested OR value has a real non-branch use; it must remain materialized.
define i16 @or_eq_tree_live(ptr %a, ptr %b, ptr %c) {
entry:
  %ca = icmp eq ptr %a, null
  %cb = icmp eq ptr %b, null
  %ab = or i1 %ca, %cb
  %cc = icmp eq ptr %c, null
  %abc = or i1 %ab, %cc
  call void @consume_i1(i1 %ab)
  br i1 %abc, label %return, label %store

store:
  %av = load i16, ptr %a, align 2
  %bv = load i16, ptr %b, align 2
  %sum = add i16 %av, %bv
  store i16 %sum, ptr %c, align 2
  br label %return

return:
  %result = phi i16 [ 1, %entry ], [ 0, %store ]
  ret i16 %result
}

; Separate short-circuit blocks already lower to direct conditional branches.
define i16 @separate_eq_checks(ptr %a, ptr %b, ptr %c) {
entry:
  %ca = icmp eq ptr %a, null
  br i1 %ca, label %return, label %check.b

check.b:
  %cb = icmp eq ptr %b, null
  br i1 %cb, label %return, label %check.c

check.c:
  %cc = icmp eq ptr %c, null
  br i1 %cc, label %return, label %store

store:
  %av = load i16, ptr %a, align 2
  %bv = load i16, ptr %b, align 2
  %sum = add i16 %av, %bv
  store i16 %sum, ptr %c, align 2
  br label %return

return:
  %result = phi i16 [ 1, %entry ], [ 1, %check.b ], [ 1, %check.c ], [ 0, %store ]
  ret i16 %result
}

; IA16-LABEL: or_eq_tree:
; IA16:       {{(testw|cmpw)}} {{.*}}, {{.*}}
; IA16:       je
; IA16:       {{(testw|cmpw)}} {{.*}}, {{.*}}
; IA16:       je
; IA16:       {{(testw|cmpw)}} {{.*}}, {{.*}}
; IA16:       je
; IA16-NOT:   orb
; IA16-NOT:   movb $1
; IA16-NOT:   movb $0

; The AND-of-equality case stays on the cost path and folds to a word OR
; reduction instead of becoming a longer sequence of branches.
; IA16-LABEL: and_eq_tree:
; IA16:       orw {{.*}}, %ax
; IA16-NEXT:  orw {{.*}}, %ax
; IA16-NEXT:  jne
; IA16-NOT:   andb
; IA16-NOT:   orb

; IA16-LABEL: or_eq_tree_live:
; IA16:       orw
; IA16:       andw $255,
; IA16:       callw consume_i1
; IA16:       testb
; IA16:       jne

; IA16-LABEL: separate_eq_checks:
; IA16:       {{(testw|cmpw)}} {{.*}}, {{.*}}
; IA16-NEXT:  je
; IA16:       {{(testw|cmpw)}} {{.*}}, {{.*}}
; IA16-NEXT:  je
; IA16:       {{(testw|cmpw)}} {{.*}}, {{.*}}
; IA16-NEXT:  je

; The IA16-specific nested-tree rule must not change the default X86 lowering.
; I386-LABEL: or_eq_tree:
; I386:       sete
; I386:       sete
; I386:       orb
; I386:       sete
; I386:       orb
