#!/usr/bin/env python3
# This follow-up push ensures the newly-added workflow is evaluated.
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PATH = ROOT / "llvm/lib/Target/X86/AsmParser/X86AsmParser.cpp"
text = PATH.read_text()

old_include = '#include "MCTargetDesc/X86BaseInfo.h"\n'
new_include = old_include + '#include "MCTargetDesc/X86IA16CPUFloor.h"\n'
if text.count(old_include) != 1:
    raise SystemExit(
        f"X86AsmParser.cpp: expected one X86BaseInfo include, "
        f"found {text.count(old_include)}"
    )
text = text.replace(old_include, new_include, 1)

start_marker = """  if (is16BitMode()) {
    const bool Has186 = getSTI().hasFeature(X86::Feature186);"""
end_marker = "\n\n  if (isVFCMADDCPH"
start = text.find(start_marker)
if start < 0:
    raise SystemExit("X86AsmParser.cpp: IA-16 validation block start not found")
end = text.find(end_marker, start)
if end < 0:
    raise SystemExit("X86AsmParser.cpp: IA-16 validation block end not found")

replacement = """  if (is16BitMode()) {
    X86IA16CPUFloor Floor = getX86IA16CPUFloor(Inst, MII);
    if (!isX86IA16CPUFloorAvailable(Floor, getSTI()))
      return Error(Ops[0]->getStartLoc(),
                   Twine("instruction requires: ") +
                       getX86IA16CPUFloorName(Floor));
  }"""
text = text[:start] + replacement + text[end:]
PATH.write_text(text)
print("IA-16 assembler CPU-floor validation now uses the shared helper")
