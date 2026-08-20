#!/usr/bin/env python3
from pathlib import Path

root = Path(__file__).resolve().parents[2]
path = root / "llvm/lib/Target/X86/AsmParser/X86AsmParser.cpp"
text = path.read_text()

old_include = '#include "MCTargetDesc/X86BaseInfo.h"\n'
new_include = old_include + '#include "MCTargetDesc/X86IA16CPUFloor.h"\n'
if text.count(old_include) != 1:
    raise SystemExit("unexpected X86BaseInfo include count")
text = text.replace(old_include, new_include, 1)

start_marker = "  if (is16BitMode()) {\n    const bool Has186 = getSTI().hasFeature(X86::Feature186);"
end_marker = "\n\n  if (isVFCMADDCPH"
start = text.find(start_marker)
if start < 0:
    raise SystemExit("IA-16 validation block start not found")
end = text.find(end_marker, start)
if end < 0:
    raise SystemExit("IA-16 validation block end not found")
replacement = '''  if (is16BitMode()) {
    X86IA16CPUFloor Floor = getX86IA16CPUFloor(Inst, MII);
    if (!isX86IA16CPUFloorAvailable(Floor, getSTI()))
      return Error(Ops[0]->getStartLoc(),
                   Twine("instruction requires: ") +
                       getX86IA16CPUFloorName(Floor));
  }'''
text = text[:start] + replacement + text[end:]
path.write_text(text)
print("parser CPU-floor validation refactored")
