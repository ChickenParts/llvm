// REQUIRES: x86-registered-target
// Type/register-group correctness: explicit-register pragmas only lower
// single i16 values (backend remaps ValVT == i16 AX/DX -> BX/CX/DX).
// Narrower/wider/non-integer forms must error loudly, never silently keep
// generic AX/DX. Both pragma orders (after-decl and forward) enforce the
// same policy. Positive i16 forms stay accepted.
// RUN: %clang_cc1 -triple=ia16-pc-msdos -fwatcom-compat -verify %s

// Positive i16 forms: no diagnostic.
#pragma aux ok_bx parm [bx]
unsigned short ok_bx(unsigned short a);
#pragma aux ok_bxcx parm [bx] [cx]
unsigned short ok_bxcx(unsigned short a, unsigned short b);
#pragma aux ok_dx parm routine [] value [dx]
unsigned short ok_dx(void);
#pragma aux ok_int parm [bx]
int ok_int(int a);
// One multi-register group is not two scalar argument groups.
#pragma aux unsupported_wat parm [ax dx] // expected-error {{parm register set is not supported}}
unsigned short unsupported_wat(unsigned short a, unsigned short b);

// Backward pragma (after declaration): narrow parm rejected.
unsigned char narrow_backward(unsigned char a);
#pragma aux narrow_backward parm [bx] // expected-error {{'#pragma aux' parm type for 'reg-bx' is not supported}}

signed char narrow_s_backward(signed char a);
#pragma aux narrow_s_backward parm [bx] // expected-error {{'#pragma aux' parm type for 'reg-bx' is not supported}}

// Backward pragma: wide parm rejected.
unsigned long wide_backward(unsigned long a);
#pragma aux wide_backward parm [bx] // expected-error {{'#pragma aux' parm type for 'reg-bx' is not supported}}

// Backward pragma: wide second group rejected.
unsigned short wide_bxcx_backward(unsigned short a, unsigned long b);
#pragma aux wide_bxcx_backward parm [bx] [cx] // expected-error {{'#pragma aux' parm type for 'reg-bx-cx' is not supported}}

// Backward pragma: floating parm rejected.
float float_backward(float a);
#pragma aux float_backward parm [bx] // expected-error {{'#pragma aux' parm type for 'reg-bx' is not supported}}

struct Agg { unsigned short x; };
struct Agg agg_backward(struct Agg a);
#pragma aux agg_backward parm [bx] // expected-error {{'#pragma aux' parm type for 'reg-bx' is not supported}}

// Backward pragma: narrow/wide DX returns rejected.
unsigned char narrow_ret_backward(void);
#pragma aux narrow_ret_backward parm routine [] value [dx] // expected-error {{'#pragma aux' value [dx] is not supported}}

unsigned long wide_ret_backward(void);
#pragma aux wide_ret_backward parm routine [] value [dx] // expected-error {{'#pragma aux' value [dx] is not supported}}

// Forward pragma (before declaration): same policy.
#pragma aux narrow_forward parm [bx] // expected-error {{'#pragma aux' parm type for 'reg-bx' is not supported}}
unsigned char narrow_forward(unsigned char a);

#pragma aux wide_forward parm [bx] // expected-error {{'#pragma aux' parm type for 'reg-bx' is not supported}}
unsigned long wide_forward(unsigned long a);

#pragma aux wide_bxcx_forward parm [bx] [cx] // expected-error {{'#pragma aux' parm type for 'reg-bx-cx' is not supported}}
unsigned short wide_bxcx_forward(unsigned short a, unsigned long b);

#pragma aux narrow_ret_forward parm routine [] value [dx] // expected-error {{'#pragma aux' value [dx] is not supported}}
unsigned char narrow_ret_forward(void);

#pragma aux wide_ret_forward parm routine [] value [dx] // expected-error {{'#pragma aux' value [dx] is not supported}}
unsigned long wide_ret_forward(void);

#pragma aux float_forward parm [bx] // expected-error {{'#pragma aux' parm type for 'reg-bx' is not supported}}
float float_forward(float a);
