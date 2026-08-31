
  // For X86_Far16, the return address is 4 bytes (CS:IP) instead of 2 bytes.
  // Adjust fixed object offsets by an extra 2 bytes to account for the
  // larger return address.
  if (IsIA16 && MF.getFunction().getCallingConv() == CallingConv::X86_Far16 &&
      IsFixed) {
    Offset += 2;  // Extra 2 bytes for CS pushed by CALL FAR
  }

