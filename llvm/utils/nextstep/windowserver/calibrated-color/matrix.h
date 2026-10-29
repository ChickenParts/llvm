/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
#ifndef NEXT31_CALIBRATED_MATRIX_H
#define NEXT31_CALIBRATED_MATRIX_H
/* Fixed D65 space and active 2-bit display CRD captured from NeXTSTEP3.1.
 * Parameter storage is PostScript real (binary32). Keep both matrix stages;
 * their rounded product is close to identity, but is not identity. The matched
 * white points require no chromatic adaptation; absent decode/encode entries
 * use the CIE defaults. Arbitrary profiles/rendering dictionaries are not used.
 */
static void Next31CalibratedRGB(const float input[3], float output[3])
{
  static const float space[3][3] = {
    {0.4124f,0.3576f,0.1805f},
    {0.2126f,0.7152f,0.0722f},
    {0.0193f,0.1192f,0.9505f}
  };
  static const float rendering[3][3] = {
    {3.241f,-1.5374f,-0.4986f},
    {-0.9692f,1.876f,0.0416f},
    {0.0556f,-0.204f,1.057f}
  };
  float xyz[3];
  unsigned i,j;
  double sum;
  for (i=0;i<3;++i) {
    sum=0;
    for (j=0;j<3;++j) sum+=(double)space[i][j]*input[j];
    xyz[i]=(float)sum;
  }
  for (i=0;i<3;++i) {
    sum=0;
    for (j=0;j<3;++j) sum+=(double)rendering[i][j]*xyz[j];
    output[i]=(float)(sum<0 ? 0 : sum>1 ? 1 : sum);
  }
}
#endif
