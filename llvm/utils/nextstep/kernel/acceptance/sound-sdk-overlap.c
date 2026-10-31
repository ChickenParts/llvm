#include <sound/accesssound.h>
#include <sound/filesound.h>
#include <sound/sounddriver.h>
#include <sound/soundstruct.h>
#include <sound/utilsound.h>
#include <mach/mach.h>
#include <fcntl.h>
#include <unistd.h>
#include <stdio.h>
#include <string.h>
struct counts { int started; int completed; int tag; };
static void started(void *p,int tag){struct counts *c=p;if(tag==c->tag)c->started++;}
static void completed(void *p,int tag){struct counts *c=p;if(tag==c->tag)c->completed++;}
static int mark(char *p){int f=open(p,O_WRONLY|O_CREAT|O_TRUNC,0600);if(f<0)return -1;write(f,"ready\n",6);close(f);sync();return 0;}
#define FAIL(code) do {mark(argv[2]);return code;} while(0)
#define STATUS(label,e) do {printf(label "=%d\n",e);fflush(stdout);sync();} while(0)
int main(int argc,char **argv) {
  port_t device=PORT_NULL,owner=PORT_NULL,stream=PORT_NULL,reply=PORT_NULL;
  SNDSoundStruct *sound=0;snddriver_handlers_t handlers;struct counts counts;
  union {msg_header_t header;char bytes[8192];} message;
  int e,protocol=0,tag;
  if(argc!=5)return 2;
  tag=argv[4][0]=='1'?1:2;
  counts.started=counts.completed=0;counts.tag=tag;
  memset(&handlers,0,sizeof(handlers));handlers.arg=&counts;handlers.started=started;handlers.completed=completed;
  e=SNDReadSoundfile(argv[1],&sound);STATUS("READ",e);if(e)FAIL(3);
  e=SNDAcquire(SND_ACCESS_OUT,2,1,-1,0,0,&device,&owner);STATUS("ACQUIRE",e);if(e)FAIL(4);
  e=snddriver_stream_setup(device,owner,SNDDRIVER_STREAM_TO_SNDOUT_22,vm_page_size/2,2,256*1024,512*1024,&protocol,&stream);STATUS("SETUP",e);if(e)FAIL(5);
  e=port_allocate(task_self(),&reply);STATUS("REPLY_ALLOC",e);if(e)FAIL(6);
  e=snddriver_stream_control(stream,0,SNDDRIVER_PAUSE_STREAM);STATUS("PAUSE",e);if(e)FAIL(7);
  e=snddriver_stream_start_writing(stream,(char *)sound+sound->dataLocation,sound->dataSize/2,tag,0,0,1,1,0,0,0,0,reply);STATUS("QUEUE",e);if(e)FAIL(8);
  if(mark(argv[2]))return 9;
  while(access(argv[3],F_OK)!=0)usleep(1000);
  e=snddriver_stream_control(stream,0,SNDDRIVER_RESUME_STREAM);STATUS("RESUME",e);if(e)return 10;
  while(!counts.completed){
    message.header.msg_size=sizeof(message);message.header.msg_local_port=reply;
    e=msg_receive(&message.header,MSG_OPTION_NONE,0);STATUS("RECEIVE",e);if(e)return 11;
    e=snddriver_reply_handler(&message.header,&handlers);STATUS("HANDLER",e);if(e)return 12;
  }
  printf("COUNTS=%d,%d\n",counts.started,counts.completed);fflush(stdout);sync();
  e=SNDRelease(SND_ACCESS_OUT,device,owner);STATUS("RELEASE",e);if(e)return 13;
  e=port_deallocate(task_self(),reply);STATUS("REPLY_FREE",e);if(e)return 14;
  e=SNDFree(sound);STATUS("FREE",e);if(e)return 15;
  return counts.started==1 && counts.completed==1?0:16;
}
