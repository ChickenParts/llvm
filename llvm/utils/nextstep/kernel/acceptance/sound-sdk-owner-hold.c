#include <sound/accesssound.h>
#include <mach/mach.h>
#include <fcntl.h>
#include <unistd.h>
#include <stdio.h>
static void mark(char *p){int f=open(p,O_WRONLY|O_CREAT|O_TRUNC,0600);if(f>=0){write(f,"ready\n",6);close(f);sync();}}
int main(void) {
  port_t device=PORT_NULL,owner=PORT_NULL;
  int e=SNDAcquire(SND_ACCESS_OUT,2,1,-1,0,0,&device,&owner);
  printf("HOLD_ACQUIRE=%d\n",e);fflush(stdout);mark("holder.ready");
  while(access("holder.done",F_OK)!=0)sleep(1);
  if(e)return 1;
  e=SNDRelease(SND_ACCESS_OUT,device,owner);
  printf("HOLD_RELEASE=%d\n",e);fflush(stdout);return e?2:0;
}
