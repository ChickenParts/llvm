#include <sound/accesssound.h>
#include <sound/sounddriver.h>
#include <mach/mach.h>
#include <fcntl.h>
#include <unistd.h>
#include <stdio.h>
static int mark(char *p) {int f=open(p,O_WRONLY|O_CREAT|O_TRUNC,0600);if(f<0)return -1;write(f,"ready\n",6);close(f);sync();return 0;}
int main(int argc,char **argv) {
  port_t device=PORT_NULL,owner=PORT_NULL,stream=PORT_NULL;
  int e,protocol=0,first,samples=-1,rc=0;
  if(argc!=5)return 2;
  first=argv[4][0]=='1';
  e=SNDAcquire(SND_ACCESS_OUT,2,1,-1,0,0,&device,&owner);
  printf("ACQUIRE=%d\n",e);fflush(stdout);sync();
  if(!e) {
    e=snddriver_stream_setup(device,owner,SNDDRIVER_STREAM_TO_SNDOUT_44,vm_page_size/2,2,256*1024,512*1024,&protocol,&stream);
    printf("SETUP=%d\n",e);fflush(stdout);sync();
  }
  if(mark(argv[1]))return 3;
  while(access(argv[2],F_OK)!=0)sleep(1);
  if(e){if(first)mark(argv[3]);return 4;}
  e=snddriver_stream_nsamples(stream,&samples);
  printf("NSAMPLES=%d VALUE=%d\n",e,samples);fflush(stdout);sync();
  e=snddriver_stream_control(stream,0,SNDDRIVER_PAUSE_STREAM);
  printf("PAUSE=%d\n",e);fflush(stdout);sync();
  e=snddriver_stream_control(stream,0,SNDDRIVER_RESUME_STREAM);
  printf("RESUME=%d\n",e);fflush(stdout);sync();
  if(!first) {
    while(access(argv[3],F_OK)!=0)sleep(1);
    samples=-1;e=snddriver_stream_nsamples(stream,&samples);
    printf("NSAMPLES_AFTER_PEER_RELEASE=%d VALUE=%d\n",e,samples);fflush(stdout);sync();
  }
  e=SNDRelease(SND_ACCESS_OUT,device,owner);
  printf("RELEASE=%d\n",e);fflush(stdout);sync();
  if(e)rc=5;
  if(first && mark(argv[3]))return 6;
  e=SNDRelease(SND_ACCESS_OUT,device,owner);
  printf("RELEASE_AGAIN=%d\n",e);fflush(stdout);sync();
  return rc;
}
