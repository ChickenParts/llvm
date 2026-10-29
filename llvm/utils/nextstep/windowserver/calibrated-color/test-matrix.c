/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
#include <stdio.h>
#include <math.h>
#include "matrix.h"
#define CHECK(x) do {if(!(x)){fprintf(stderr,"line%d: %s\n",__LINE__,#x);return 1;}}while(0)
int main(void) {
 float input[3]={0.2f,0.4f,0.6f}, output[3];
 Next31CalibratedRGB(input,output);
 CHECK(fabs(output[0]-0.2000714f)<0.000002f);
 CHECK(fabs(output[1]-0.4000521f)<0.000002f);
 CHECK(fabs(output[2]-0.5999753f)<0.000002f);
 input[0]=1;input[1]=input[2]=0;Next31CalibratedRGB(input,output);
 CHECK(output[0]==1 && output[1]==0 && output[2]==0);
 input[0]=input[1]=0;input[2]=1;Next31CalibratedRGB(input,output);
 CHECK(output[0]>0.000080f && output[0]<0.000082f);
 CHECK(output[1]>0.000047f && output[1]<0.000048f);
 CHECK(output[2]>0.99998f && output[2]<1);
 input[0]=input[1]=input[2]=0;Next31CalibratedRGB(input,output);
 CHECK(output[0]==0 && output[1]==0 && output[2]==0);
 input[0]=input[1]=input[2]=1;Next31CalibratedRGB(input,output);
 CHECK(output[0]==1 && output[1]==1 && output[2]>0.9999f);
 puts("next31 calibrated matrix tests PASS");return 0;
}
