static int pch_target(void);
int pch_target(void);
int (*pch_address_before_definition)(void) = pch_target;
int pch_caller_before_definition(void) { return pch_target(); }
