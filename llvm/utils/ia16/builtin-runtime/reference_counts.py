def reference_counts(width, value):
    """Return (leading zeros, trailing zeros, popcount) for width-bit value."""
    if isinstance(width, bool) or width not in (8, 16, 32, 64):
        raise ValueError("invalid width")
    if isinstance(value, bool) or not isinstance(value, int):
        raise ValueError("invalid value")
    if not 0 <= value < (1 << width):
        raise ValueError("invalid value")
    if value == 0:
        return (width, width, 0)
    pop = bin(value).count("1")
    leading = width - value.bit_length()
    b = bin(value)
    trailing = len(b) - len(b.rstrip("0"))
    return (leading, trailing, pop)
