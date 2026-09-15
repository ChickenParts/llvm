#include <stdio.h>
#include <string.h>
int main(void) {
 char b[32];
 int n=snprintf(b,sizeof b,"%lld",-9223372036854775807LL);
 if(n!=20 || strcmp(b,"-9223372036854775807")) return 61;
 n=snprintf(b,5,"%u",12345u);
 if(n!=5 || strcmp(b,"1234")) return 62;
 n=snprintf(b,sizeof b,"%.2f",1.25);
 if(n!=4 || strcmp(b,"1.25")) return 63;
 puts("IA16 DOS CRT PASS"); return 42;
}
