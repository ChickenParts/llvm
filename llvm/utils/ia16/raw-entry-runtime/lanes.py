def select_lanes(*, optimization=None, memory_model=None, enable_if=None, stack_pointer=None, negative_control=False):
    """Return IA16 emulator test lanes as (optimization, memory_model, enable_if, stack_pointer).

    Default dimensions are ("O0","O2","Oz") × ("tiny","small") × (0,1) × (0xe000,0x10),
    with the last dimension varying fastest.  If negative_control is True, every
    unspecified dimension instead defaults to the singleton ("Oz",), ("small",), (0,), (0x10,).
    Any explicitly provided argument replaces the corresponding dimension with a singleton.
    """
    valid_optimizations = ("O0", "O2", "Oz")
    valid_memory_models = ("tiny", "small")

    if optimization is None:
        optimizations = ("Oz",) if negative_control else valid_optimizations
    else:
        if optimization not in valid_optimizations:
            raise ValueError("optimization must be one of O0, O2, Oz")
        optimizations = (optimization,)

    if memory_model is None:
        memory_models = ("small",) if negative_control else valid_memory_models
    else:
        if memory_model not in valid_memory_models:
            raise ValueError("memory_model must be 'tiny' or 'small'")
        memory_models = (memory_model,)

    if enable_if is None:
        enable_ifs = (0,) if negative_control else (0, 1)
    else:
        if isinstance(enable_if, bool) or not isinstance(enable_if, int) or enable_if not in (0, 1):
            raise ValueError("enable_if must be the integer 0 or 1")
        enable_ifs = (enable_if,)

    if stack_pointer is None:
        stack_pointers = (0x10,) if negative_control else (0xe000, 0x10)
    else:
        if isinstance(stack_pointer, bool) or not isinstance(stack_pointer, int) or not (0 <= stack_pointer <= 65535):
            raise ValueError("stack_pointer must be an integer in [0, 65535]")
        stack_pointers = (stack_pointer,)

    return [
        (opt, mem, en, sp)
        for opt in optimizations
        for mem in memory_models
        for en in enable_ifs
        for sp in stack_pointers
    ]
