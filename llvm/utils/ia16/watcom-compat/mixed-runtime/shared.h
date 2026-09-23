#pragma aux w_bx "w_bx" parm [bx]
unsigned short w_bx(unsigned short);
#pragma aux w_pair "w_pair" parm [bx] [cx]
unsigned short w_pair(unsigned short, unsigned short);
#pragma aux w_dx "w_dx" parm routine [] value [dx]
unsigned short w_dx(void);
#pragma aux w_caller "w_caller" parm caller []
unsigned short w_caller(unsigned short, unsigned short);
#pragma aux w_routine "w_routine" parm routine []
unsigned short w_routine(unsigned short, unsigned short);
#pragma aux w_driver "w_driver" parm caller []
unsigned short w_driver(void);
#pragma aux l_bx "l_bx" parm [bx]
unsigned short l_bx(unsigned short);
#pragma aux l_pair "l_pair" parm [bx] [cx]
unsigned short l_pair(unsigned short, unsigned short);
#pragma aux l_dx "l_dx" parm routine [] value [dx]
unsigned short l_dx(void);
#pragma aux l_caller "l_caller" parm caller []
unsigned short l_caller(unsigned short, unsigned short);
#pragma aux l_routine "l_routine" parm routine []
unsigned short l_routine(unsigned short, unsigned short);
#pragma aux l_driver "l_driver" parm caller []
unsigned short l_driver(void);
#ifdef IGNORE_MODIFY
#pragma aux w_si "w_si" parm routine []
#else
#pragma aux w_si "w_si" parm routine [] modify [si]
#endif
void w_si(void);
#pragma aux l_pressure "l_pressure" parm caller []
unsigned short l_pressure(void);
#pragma aux l_mul "l_mul" parm [bx]
unsigned short l_mul(unsigned short);
#pragma aux w_mul "w_mul" parm [bx]
unsigned short w_mul(unsigned short);
#pragma aux w_pressure "w_pressure" parm caller []
unsigned short w_pressure(void);
#pragma aux l_reg_pressure "l_reg_pressure" parm caller []
unsigned short l_reg_pressure(void);
#pragma aux l_dxmul "l_dxmul" parm routine [] value [dx]
unsigned short l_dxmul(unsigned short, unsigned short);

unsigned long __watcall w_long_mixed(unsigned short, unsigned long,
                                     unsigned short);
unsigned long __watcall w_long_spill(unsigned short, unsigned short,
                                     unsigned short, unsigned long,
                                     unsigned short);
unsigned long __watcall l_long_mixed(unsigned short, unsigned long,
                                     unsigned short);
unsigned long __watcall l_long_spill(unsigned short, unsigned short,
                                     unsigned short, unsigned long,
                                     unsigned short);
unsigned long long __watcall w_i64_after_one_short(unsigned short,
                                                   unsigned long long,
                                                   unsigned short);
unsigned long long __watcall w_i64_after_two_shorts(unsigned short,
                                                    unsigned short,
                                                    unsigned long long,
                                                    unsigned short);
unsigned long long __watcall w_i64_after_three_shorts(unsigned short,
                                                      unsigned short,
                                                      unsigned short,
                                                      unsigned long long,
                                                      unsigned short);
unsigned long long __watcall w_two_i64(unsigned long long, unsigned long long);
unsigned long long __watcall w_short_two_i64(unsigned short, unsigned long long,
                                             unsigned long long,
                                             unsigned short);
unsigned long long __watcall l_i64_after_one_short(unsigned short,
                                                   unsigned long long,
                                                   unsigned short);
unsigned long long __watcall l_i64_after_two_shorts(unsigned short,
                                                    unsigned short,
                                                    unsigned long long,
                                                    unsigned short);
unsigned long long __watcall l_i64_after_three_shorts(unsigned short,
                                                      unsigned short,
                                                      unsigned short,
                                                      unsigned long long,
                                                      unsigned short);
unsigned long long __watcall l_two_i64(unsigned long long, unsigned long long);
unsigned long long __watcall l_short_two_i64(unsigned short, unsigned long long,
                                             unsigned long long,
                                             unsigned short);
#pragma aux w_dxmul "w_dxmul" parm routine [] value [dx]
unsigned short w_dxmul(unsigned short, unsigned short);

unsigned long long __watcall w_transform64(unsigned long long);
unsigned long long __watcall w_constant64(void);
unsigned long long __watcall l_transform64(unsigned long long);
unsigned long long __watcall l_constant64(void);

// These names deliberately have no #pragma aux aliases. Open Watcom's
// explicit __watcall functions use a trailing underscore, and C data uses a
// leading underscore; the mixed call directions validate both spellings.
extern unsigned short l_symbol_data;
extern unsigned short w_symbol_data;
unsigned short __watcall l_symbol_call(unsigned short);
unsigned short __watcall w_symbol_call(unsigned short);
#pragma aux l_aux_symbol parm [bx]
unsigned short l_aux_symbol(unsigned short);
#pragma aux w_aux_symbol parm [bx]
unsigned short w_aux_symbol(unsigned short);
unsigned short __cdecl l_cdecl_named(unsigned short, unsigned short);
unsigned short __stdcall l_stdcall_named(unsigned short, unsigned short);
unsigned short __cdecl w_cdecl_named(unsigned short, unsigned short);
unsigned short __stdcall w_stdcall_named(unsigned short, unsigned short);

typedef unsigned short __far *far_u16_ptr;
extern unsigned short l_far_data;
extern unsigned short w_far_data;
unsigned short __watcall l_far_pointer(unsigned short, far_u16_ptr);
unsigned short __watcall w_far_pointer(unsigned short, far_u16_ptr);
unsigned short __watcall l_far_pointer_multiply(unsigned short, far_u16_ptr);
unsigned short __watcall w_far_pointer_multiply_caller(unsigned short,
                                                       far_u16_ptr,
                                                       unsigned short);
