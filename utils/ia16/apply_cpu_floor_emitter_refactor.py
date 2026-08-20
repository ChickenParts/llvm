#!/usr/bin/env python3
from pathlib import Path

root = Path(__file__).resolve().parents[2]

path = root / "llvm/lib/Target/X86/MCTargetDesc/X86MCCodeEmitter.cpp"
text = path.read_text()
old_include = '#include "MCTargetDesc/X86BaseInfo.h"\n'
new_include = old_include + '#include "MCTargetDesc/X86IA16CPUFloor.h"\n'
if text.count(old_include) != 1:
    raise SystemExit("unexpected X86BaseInfo include count")
text = text.replace(old_include, new_include, 1)

old = '''  uint64_t TSFlags = Desc.TSFlags;

  // Pseudo instructions don't get encoded.
'''
new = '''  uint64_t TSFlags = Desc.TSFlags;

  if (STI.hasFeature(X86::Is16Bit)) {
    X86IA16CPUFloor Floor = getX86IA16CPUFloor(MI, MCII);
    if (!isX86IA16CPUFloorAvailable(Floor, STI))
      report_fatal_error(Twine("IA-16 instruction requires: ") +
                         getX86IA16CPUFloorName(Floor));
  }

  // Pseudo instructions don't get encoded.
'''
if text.count(old) != 1:
    raise SystemExit("encodeInstruction insertion point not found")
text = text.replace(old, new, 1)
path.write_text(text)

path = root / "llvm/lib/Target/X86/MCTargetDesc/X86IA16CPUFloor.h"
text = path.read_text()
old = '#include "llvm/MC/MCSubtargetInfo.h"\n'
new = old + '#include "llvm/Support/ErrorHandling.h"\n'
if text.count(old) != 1:
    raise SystemExit("MCSubtargetInfo include not found")
path.write_text(text.replace(old, new, 1))
print("emitter CPU-floor validation refactored")
