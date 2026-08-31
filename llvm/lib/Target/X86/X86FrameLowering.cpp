    Offset += getOffsetOfLocalArea();
  }


  if (IsWin64Prologue) {
    assert(!MFI.hasCalls() || (StackSize % 16) == 8);
