//===--- BuiltinsX86LegacyMMX.td - Legacy MMX builtins ----------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Restore the __m64 builtin surface removed when upstream Clang made
// mmintrin.h unconditionally use SSE2.  This keeps genuine MMX, MMX2/SSE, and
// the small set of MMX/SSE2 operations available to pre-SSE2 retro targets.
// IA-16 uses its own fixed-width inline-assembly header because C int is 16
// bits there; these prototypes intentionally retain the i386 C ABI.
//
//===----------------------------------------------------------------------===//

let Attributes = [NoThrow, Const, RequiredVectorWidth<64>],
    Features = "mmx" in {
  def paddb : X86Builtin<"_Vector<8, char>(_Vector<8, char>, _Vector<8, char>)">;
  def paddw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<4, short>)">;
  def paddd : X86Builtin<"_Vector<2, int>(_Vector<2, int>, _Vector<2, int>)">;
  def paddsb : X86Builtin<"_Vector<8, char>(_Vector<8, char>, _Vector<8, char>)">;
  def paddsw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<4, short>)">;
  def paddusb : X86Builtin<"_Vector<8, char>(_Vector<8, char>, _Vector<8, char>)">;
  def paddusw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<4, short>)">;

  def psubb : X86Builtin<"_Vector<8, char>(_Vector<8, char>, _Vector<8, char>)">;
  def psubw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<4, short>)">;
  def psubd : X86Builtin<"_Vector<2, int>(_Vector<2, int>, _Vector<2, int>)">;
  def psubsb : X86Builtin<"_Vector<8, char>(_Vector<8, char>, _Vector<8, char>)">;
  def psubsw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<4, short>)">;
  def psubusb : X86Builtin<"_Vector<8, char>(_Vector<8, char>, _Vector<8, char>)">;
  def psubusw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<4, short>)">;

  def pmulhw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<4, short>)">;
  def pmullw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<4, short>)">;
  def pmaddwd : X86Builtin<"_Vector<2, int>(_Vector<4, short>, _Vector<4, short>)">;

  def pand : X86Builtin<"_Vector<1, long long int>(_Vector<1, long long int>, _Vector<1, long long int>)">;
  def pandn : X86Builtin<"_Vector<1, long long int>(_Vector<1, long long int>, _Vector<1, long long int>)">;
  def por : X86Builtin<"_Vector<1, long long int>(_Vector<1, long long int>, _Vector<1, long long int>)">;
  def pxor : X86Builtin<"_Vector<1, long long int>(_Vector<1, long long int>, _Vector<1, long long int>)">;

  def psllw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<1, long long int>)">;
  def pslld : X86Builtin<"_Vector<2, int>(_Vector<2, int>, _Vector<1, long long int>)">;
  def psllq : X86Builtin<"_Vector<1, long long int>(_Vector<1, long long int>, _Vector<1, long long int>)">;
  def psrlw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<1, long long int>)">;
  def psrld : X86Builtin<"_Vector<2, int>(_Vector<2, int>, _Vector<1, long long int>)">;
  def psrlq : X86Builtin<"_Vector<1, long long int>(_Vector<1, long long int>, _Vector<1, long long int>)">;
  def psraw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<1, long long int>)">;
  def psrad : X86Builtin<"_Vector<2, int>(_Vector<2, int>, _Vector<1, long long int>)">;

  def psllwi : X86Builtin<"_Vector<4, short>(_Vector<4, short>, int)">;
  def pslldi : X86Builtin<"_Vector<2, int>(_Vector<2, int>, int)">;
  def psllqi : X86Builtin<"_Vector<1, long long int>(_Vector<1, long long int>, int)">;
  def psrlwi : X86Builtin<"_Vector<4, short>(_Vector<4, short>, int)">;
  def psrldi : X86Builtin<"_Vector<2, int>(_Vector<2, int>, int)">;
  def psrlqi : X86Builtin<"_Vector<1, long long int>(_Vector<1, long long int>, int)">;
  def psrawi : X86Builtin<"_Vector<4, short>(_Vector<4, short>, int)">;
  def psradi : X86Builtin<"_Vector<2, int>(_Vector<2, int>, int)">;

  def packsswb : X86Builtin<"_Vector<8, char>(_Vector<4, short>, _Vector<4, short>)">;
  def packssdw : X86Builtin<"_Vector<4, short>(_Vector<2, int>, _Vector<2, int>)">;
  def packuswb : X86Builtin<"_Vector<8, char>(_Vector<4, short>, _Vector<4, short>)">;

  def punpckhbw : X86Builtin<"_Vector<8, char>(_Vector<8, char>, _Vector<8, char>)">;
  def punpckhwd : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<4, short>)">;
  def punpckhdq : X86Builtin<"_Vector<2, int>(_Vector<2, int>, _Vector<2, int>)">;
  def punpcklbw : X86Builtin<"_Vector<8, char>(_Vector<8, char>, _Vector<8, char>)">;
  def punpcklwd : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<4, short>)">;
  def punpckldq : X86Builtin<"_Vector<2, int>(_Vector<2, int>, _Vector<2, int>)">;

  def pcmpeqb : X86Builtin<"_Vector<8, char>(_Vector<8, char>, _Vector<8, char>)">;
  def pcmpeqw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<4, short>)">;
  def pcmpeqd : X86Builtin<"_Vector<2, int>(_Vector<2, int>, _Vector<2, int>)">;
  def pcmpgtb : X86Builtin<"_Vector<8, char>(_Vector<8, char>, _Vector<8, char>)">;
  def pcmpgtw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<4, short>)">;
  def pcmpgtd : X86Builtin<"_Vector<2, int>(_Vector<2, int>, _Vector<2, int>)">;
}

let Attributes = [NoThrow, RequiredVectorWidth<64>], Features = "mmx,sse" in {
  def maskmovq : X86Builtin<"void(_Vector<8, char>, _Vector<8, char>, char*)">;
  def movntq : X86Builtin<"void(_Vector<1, long long int>*, _Vector<1, long long int>)">;
}

let Attributes = [NoThrow, Const, RequiredVectorWidth<64>],
    Features = "mmx,sse" in {
  def cvtpi2ps : X86Builtin<"_Vector<4, float>(_Vector<4, float>, _Vector<2, int>)">;
  def cvtps2pi : X86Builtin<"_Vector<2, int>(_Vector<4, float>)">;
  def cvttps2pi : X86Builtin<"_Vector<2, int>(_Vector<4, float>)">;
  def pavgb : X86Builtin<"_Vector<8, char>(_Vector<8, char>, _Vector<8, char>)">;
  def pavgw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<4, short>)">;
  def pmaxsw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<4, short>)">;
  def pmaxub : X86Builtin<"_Vector<8, char>(_Vector<8, char>, _Vector<8, char>)">;
  def pminsw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<4, short>)">;
  def pminub : X86Builtin<"_Vector<8, char>(_Vector<8, char>, _Vector<8, char>)">;
  def pmovmskb : X86Builtin<"int(_Vector<8, char>)">;
  def pmulhuw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Vector<4, short>)">;
  def psadbw : X86Builtin<"_Vector<4, short>(_Vector<8, char>, _Vector<8, char>)">;
  def pshufw : X86Builtin<"_Vector<4, short>(_Vector<4, short>, _Constant int)">;
}

let Attributes = [NoThrow, Const, RequiredVectorWidth<64>],
    Features = "mmx,sse2" in {
  def cvtpd2pi : X86Builtin<"_Vector<2, int>(_Vector<2, double>)">;
  def cvtpi2pd : X86Builtin<"_Vector<2, double>(_Vector<2, int>)">;
  def cvttpd2pi : X86Builtin<"_Vector<2, int>(_Vector<2, double>)">;
  def paddq : X86Builtin<"_Vector<1, long long int>(_Vector<1, long long int>, _Vector<1, long long int>)">;
  def pmuludq : X86Builtin<"_Vector<1, long long int>(_Vector<2, int>, _Vector<2, int>)">;
  def psubq : X86Builtin<"_Vector<1, long long int>(_Vector<1, long long int>, _Vector<1, long long int>)">;
}
