/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Included only by the explicitly selected derived graphics/colorops1.c. */
#include "space.h"
#include "matrix.h"
extern Color ChangeColor();
extern procedure SetDevColor();
extern procedure MakePName();
extern procedure PopPColorVal();

static void Next31SpaceObject(char *name, PObject result)
{
  NameObj key;
  MakePName(name, &key);
  SysDictGetP(key, result);
}
static void Next31SelectCalibrated(void)
{
  AryObj requested;
  Object expected;
  Color c;
  if (gs->noColorAllowed) Undefined();
  PopPArray(&requested);
  Next31SpaceObject("_Next31KnownCIE", &expected);
  if (requested.length != expected.length ||
      requested.val.arrayval != expected.val.arrayval) RangeCheck();
  c=ChangeColor();
  c->colorSpace=NEXT31_CALIBRATED_RGB_SPACE;
  c->inputColor.value.rgb.red=fpZero;
  c->inputColor.value.rgb.green=fpZero;
  c->inputColor.value.rgb.blue=fpZero;
  SetDevColor(c);
}
static void Next31SetCalibrated(void)
{
  real r,g,b;
  Color c;
  if (gs->noColorAllowed) Undefined();
  if (!gs->color || gs->color->colorSpace!=NEXT31_CALIBRATED_RGB_SPACE)
    RangeCheck();
  PopPColorVal(&b); PopPColorVal(&g); PopPColorVal(&r);
  c=ChangeColor();
  c->inputColor.value.rgb.red=r;
  c->inputColor.value.rgb.green=g;
  c->inputColor.value.rgb.blue=b;
  SetDevColor(c);
}
static void Next31CurrentColor(void)
{
  Color c=gs->color;
  if (!c) Undefined();
  switch(c->colorSpace) {
  case DEVGRAY_COLOR_SPACE:
    PushPReal(&c->inputColor.value.gray); break;
  case DEVRGB_COLOR_SPACE:
  case NEXT31_CALIBRATED_RGB_SPACE:
    PushPReal(&c->inputColor.value.rgb.red);
    PushPReal(&c->inputColor.value.rgb.green);
    PushPReal(&c->inputColor.value.rgb.blue); break;
  case DEVCMYK_COLOR_SPACE:
    PushPReal(&c->inputColor.value.cmyk.cyan);
    PushPReal(&c->inputColor.value.cmyk.magenta);
    PushPReal(&c->inputColor.value.cmyk.yellow);
    PushPReal(&c->inputColor.value.cmyk.black); break;
  default: RangeCheck();
  }
}
static void Next31CurrentSpace(void)
{
  Object result;
  char *name;
  if (!gs->color) Undefined();
  switch(gs->color->colorSpace) {
  case DEVGRAY_COLOR_SPACE: name="_Next31DeviceGray"; break;
  case DEVRGB_COLOR_SPACE: name="_Next31DeviceRGB"; break;
  case DEVCMYK_COLOR_SPACE: name="_Next31DeviceCMYK"; break;
  case NEXT31_CALIBRATED_RGB_SPACE: name="_Next31KnownCIE"; break;
  default: RangeCheck(); return;
  }
  Next31SpaceObject(name,&result);
  PushP(&result);
}
static void Next31RegisterColor(void)
{
  RgstExplicit("_next31selectcalibrated",Next31SelectCalibrated);
  RgstExplicit("_next31setcalibrated",Next31SetCalibrated);
  RgstExplicit("currentcolor",Next31CurrentColor);
  RgstExplicit("currentcolorspace",Next31CurrentSpace);
}
