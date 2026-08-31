    Offset += getOffsetOfLocalArea();
  }

  // A far IA-16 entry has a four-byte CS:IP return address instead of a
  // two-byte IP. Code distance follows the function address space and remains
  // independent of argument placement and callee-cleanup conventions.
  if (IsIA16 && isIA16FarFunction(MF.getFunction()) && IsFixed)
    Offset += 2;

  if (IsWin64Prologue) {
    assert(!MFI.hasCalls() || (StackSize % 16) == 8);
