#!/usr/bin/env python3
"""Preserve the explicit near stack pointer type in IA-16 address selection."""

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PATH = ROOT / "llvm/lib/Target/X86/X86ISelDAGToDAG.cpp"
text = PATH.read_text()
old = '''      if (AM.BaseType == X86ISelAddressMode::FrameIndexBase)
        Base = CurDAG->getTargetFrameIndex(
            AM.Base_FrameIndex, TLI->getPointerTy(CurDAG->getDataLayout()));
      else if (AM.Base_Reg.getNode())
'''
new = '''      if (AM.BaseType == X86ISelAddressMode::FrameIndexBase) {
        // IA-16 compact/large models use a far AS0 data pointer, but stack
        // objects are explicitly near AS2 values.  Recreating the frame index
        // with the default pointer type turns a legal i16 stack address into an
        // illegal i32 value.  Preserve the address VT selected for this memory
        // operand; retain the historical default-pointer behavior elsewhere.
        MVT FrameIndexVT =
            Subtarget->is16Bit()
                ? VT
                : TLI->getPointerTy(CurDAG->getDataLayout());
        Base = CurDAG->getTargetFrameIndex(AM.Base_FrameIndex, FrameIndexVT);
      } else if (AM.Base_Reg.getNode())
'''
if text.count(old) != 1:
    raise RuntimeError(f"expected one frame-index construction, found {text.count(old)}")
PATH.write_text(text.replace(old, new, 1))

# Extend the direct backend test so SelectionDAG must create a frame index while
# the default AS0 pointer is 32 bits.  At both optimization levels this must
# survive instruction selection and the machine verifier.
test = ROOT / "llvm/test/CodeGen/X86/ia16/stack-address-space.ll"
t = test.read_text()
needle = '''define i16 @stack_object(i16 %x) {
entry:
  %local = alloca i16, align 2, addrspace(2)
  store volatile i16 %x, ptr addrspace(2) %local, align 2
  %v = load volatile i16, ptr addrspace(2) %local, align 2
  %r = add i16 %v, 1
  ret i16 %r
}
'''
addition = needle + '''
; A nontrivial object keeps multiple frame-index users alive and catches any
; late recreation of the address as the far AS0 pointer type.
define i16 @stack_array(i16 %index, i16 %value) {
entry:
  %array = alloca [32 x i16], align 2, addrspace(2)
  %slot = getelementptr [32 x i16], ptr addrspace(2) %array, i16 0, i16 %index
  store volatile i16 %value, ptr addrspace(2) %slot, align 2
  %first = getelementptr [32 x i16], ptr addrspace(2) %array, i16 0, i16 0
  %v = load volatile i16, ptr addrspace(2) %first, align 2
  ret i16 %v
}
'''
if t.count(needle) != 1:
    raise RuntimeError("stack-address-space.ll body drifted")
test.write_text(t.replace(needle, addition, 1))

print("IA-16 frame-index address type preserved")
