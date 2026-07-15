#!/usr/bin/env python3
"""Repair the diagnostic Batch-2 codemod for current LLVM formatting.

The implementation script intentionally uses exact transformations, but the
LowerCallResult CCState construction wraps across two lines in this checkout.
Replace only that transformation with an anchored regular expression.
"""

from pathlib import Path

path = Path("utils/ia16/apply_batch2.py")
text = path.read_text()

marker = (
    "# Split result descriptors before CC assignment, then reconstruct original\n"
    "# i32/i64 values after copying the physical result words.\n"
)
start = text.index("replace_once(\n", text.index(marker) + len(marker))
next_call = text.index(
    "\n\nreplace_once(\n"
    '    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",\n'
    '    """    InVals.push_back(Val);',
    start,
)

replacement = r'''regex_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    r"  SmallVector<CCValAssign, 16> RVLocs;\n"
    r"  CCState CCInfo\(CallConv, isVarArg, DAG\.getMachineFunction\(\), RVLocs,\n"
    r"\s+\*DAG\.getContext\(\)\);\n"
    r"  CCInfo\.AnalyzeCallResult\(Ins, RetCC_X86\);\n\n"
    r"  // Copy all of the result registers out of their specified physreg\.\n"
    r"  for \(unsigned I = 0, InsIndex = 0, E = RVLocs\.size\(\); I != E;\n"
    r"\s+\+\+I, \+\+InsIndex\) \{\n",
    """  SmallVector<ISD::InputArg, 8> SplitIns;
  SmallVector<unsigned, 8> IA16PartCounts;
  const SmallVectorImpl<ISD::InputArg> *InsPtr = &Ins;
  if (Subtarget.is16Bit()) {
    for (const ISD::InputArg &In : Ins) {
      unsigned Parts = In.VT == MVT::i64 ? 4 : In.VT == MVT::i32 ? 2 : 1;
      IA16PartCounts.push_back(Parts);
      for (unsigned I = 0; I != Parts; ++I) {
        ISD::InputArg Part = In;
        if (Parts != 1) {
          Part.VT = MVT::i16;
          Part.ArgVT = EVT(MVT::i16);
        }
        SplitIns.push_back(Part);
      }
    }
    InsPtr = &SplitIns;
  }

  SmallVector<CCValAssign, 16> RVLocs;
  CCState CCInfo(CallConv, isVarArg, DAG.getMachineFunction(), RVLocs,
                 *DAG.getContext());
  CCInfo.AnalyzeCallResult(*InsPtr, RetCC_X86);

  SmallVector<SDValue, 8> ResultParts;

  // Copy all of the result registers out of their specified physreg.
  for (unsigned I = 0, E = RVLocs.size(); I != E; ++I) {
""",
)'''

text = text[:start] + replacement + text[next_call:]
path.write_text(text)
