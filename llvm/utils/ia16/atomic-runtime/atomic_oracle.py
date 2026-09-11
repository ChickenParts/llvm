def atomic_result(width, op, old, operand):
    mask = (1 << width) - 1
    if op == "add":
        new = (old + operand) & mask
    elif op == "sub":
        new = (old - operand) & mask
    elif op == "and":
        new = old & operand
    elif op == "or":
        new = old | operand
    elif op == "xor":
        new = old ^ operand
    elif op == "nand":
        new = (~(old & operand)) & mask
    elif op == "xchg":
        new = operand & mask
    elif op == "min":
        half = 1 << (width - 1)
        full = 1 << width
        old_s = old - full if old >= half else old
        op_s = operand - full if operand >= half else operand
        if old_s <= op_s:
            new = old
        else:
            new = operand
    elif op == "max":
        half = 1 << (width - 1)
        full = 1 << width
        old_s = old - full if old >= half else old
        op_s = operand - full if operand >= half else operand
        if old_s >= op_s:
            new = old
        else:
            new = operand
    elif op == "umin":
        if old <= operand:
            new = old
        else:
            new = operand
    elif op == "umax":
        if old >= operand:
            new = old
        else:
            new = operand
    else:
        raise ValueError("unknown op")
    return (old, new)
