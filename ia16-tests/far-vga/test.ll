; Far pointer VGA test: write to B800:0000, read back, verify via serial.
target datalayout = "e-m:e-p:16:16-p1:16:16-p2:16:16-p3:32:32-p4:32:32-p5:16:16-p6:32:32-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-n8:16-S16"
target triple = "ia16-unknown-none-elf"

declare i16 @llvm.x86.far.load.i16(i16, i16)
declare void @llvm.x86.far.store.i16(i16, i16, i16)

define void @_start() #0 {
entry:
  ; Serial init
  call void asm sideeffect "outb $0, $1", "{ax},N{dx},~{dirflag},~{fpsr},~{flags}"(i8 0, i16 1017)
  call void asm sideeffect "outb $0, $1", "{ax},N{dx},~{dirflag},~{fpsr},~{flags}"(i8 -128, i16 1019)
  call void asm sideeffect "outb $0, $1", "{ax},N{dx},~{dirflag},~{fpsr},~{flags}"(i8 12, i16 1016)
  call void asm sideeffect "outb $0, $1", "{ax},N{dx},~{dirflag},~{fpsr},~{flags}"(i8 0, i16 1017)
  call void asm sideeffect "outb $0, $1", "{ax},N{dx},~{dirflag},~{fpsr},~{flags}"(i8 3, i16 1019)
  call void asm sideeffect "outb $0, $1", "{ax},N{dx},~{dirflag},~{fpsr},~{flags}"(i8 -57, i16 1018)

  ; Write 0x0748 ('H' with attribute) to B800:0000 via far store
  call void @llvm.x86.far.store.i16(i16 47104, i16 0, i16 1864)  ; 0xB800=47104, 0x0748=1864

  ; Read it back via far load
  %val = call i16 @llvm.x86.far.load.i16(i16 47104, i16 0)

  ; Compare
  %cmp = icmp eq i16 %val, 1864
  br i1 %cmp, label %pass, label %fail

pass:
  ; Send 'Y' to serial
  br label %wait_tx_y
wait_tx_y:
  %s1 = call i8 asm sideeffect "inb $1, $0", "={ax},N{dx},~{dirflag},~{fpsr},~{flags}"(i16 1021)
  %ready1 = and i8 %s1, 32
  %done1 = icmp ne i8 %ready1, 0
  br i1 %done1, label %send_y, label %wait_tx_y
send_y:
  call void asm sideeffect "outb $0, $1", "{ax},N{dx},~{dirflag},~{fpsr},~{flags}"(i8 89, i16 1016)
  br label %done

fail:
  ; Send 'N' to serial
  br label %wait_tx_n
wait_tx_n:
  %s2 = call i8 asm sideeffect "inb $1, $0", "={ax},N{dx},~{dirflag},~{fpsr},~{flags}"(i16 1021)
  %ready2 = and i8 %s2, 32
  %done2 = icmp ne i8 %ready2, 0
  br i1 %done2, label %send_n, label %wait_tx_n
send_n:
  call void asm sideeffect "outb $0, $1", "{ax},N{dx},~{dirflag},~{fpsr},~{flags}"(i8 78, i16 1016)
  br label %done

done:
  ; Send newline
  br label %wait_tx_nl
wait_tx_nl:
  %s3 = call i8 asm sideeffect "inb $1, $0", "={ax},N{dx},~{dirflag},~{fpsr},~{flags}"(i16 1021)
  %ready3 = and i8 %s3, 32
  %done3 = icmp ne i8 %ready3, 0
  br i1 %done3, label %send_nl, label %wait_tx_nl
send_nl:
  call void asm sideeffect "outb $0, $1", "{ax},N{dx},~{dirflag},~{fpsr},~{flags}"(i8 10, i16 1016)
  br label %halt

halt:
  call void asm sideeffect "cli\0Ahlt", "~{dirflag},~{fpsr},~{flags}"()
  br label %halt
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
