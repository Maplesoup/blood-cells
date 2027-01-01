/* demo bench RANDOM ACCOUNTS HOPS FLYING WORKERS [REPEAT]
 * demo io ACCOUNTS IO_WORKERS [WAIT_MS]
 * demo bust ACCOUNTS ROUNDS SIZE
 * demo node ME PORT SEED_NODE SEED_PORT [WAIT_FOR PAYMENTS ACCOUNTS ASKS FAMILIES HOPS]
 * demo tree FAMILIES
 */
#include <arpa/inet.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
int32_t blood_last_trap_code(void); const char *blood_last_trap_msg(void);
void demo_bench(uint64_t,uint64_t,uint64_t,uint64_t,uint64_t,uint64_t);
void demo_io(uint64_t,uint64_t,uint64_t);
void demo_bust(uint64_t,uint64_t,uint64_t);
void demo_node(uint64_t,uint64_t,uint64_t,uint64_t,uint64_t,uint64_t,uint64_t,uint64_t,uint64_t,uint64_t);
void demo_tree(uint64_t);
static uint64_t me; static double t0;
static double wall(void){struct timespec t;clock_gettime(CLOCK_REALTIME,&t);return (t.tv_sec%100000)+t.tv_nsec/1e9;}
uint64_t cells_now(void);
uint64_t demo_knob(uint64_t k){const char*n[]={"SPIN","TOKENS","GRIND","KEY","POLL","HOW","ON","ACCOUNTS"},*s=getenv(n[k]);return s?strtoull(s,0,10):0;}
void demo_say(uint64_t k,uint64_t a,uint64_t b){
  const char*w[]={"","up","down","connected to","connection ended to"};
  if(k==10)printf("  %lu hops in %.1fms: %.3f us each\n",b,a/1e6,a/1e3/b);
  else if(k==6)printf("%.3f n%lu sent %lu payments in %.3fs\n",wall(),me,a,b/1e9);
  else if(k==7)printf("%.3f n%lu holds %lu shards, %lu accounts",wall(),me,a,b);
  else if(k==8)printf(", paid %lu (handled %lu)\n",a,b);
  else if(k==11)printf("  %lu crashes, %lu payments handled",a,b);
  else if(k==12){long x,y=0;FILE*f=fopen("/proc/self/statm","r");if(fscanf(f,"%ld %ld",&x,&y)!=2)y=0;fclose(f);printf(" in %.0fms, memory %ldMB\n",a/1e6,y*4/1024);}
  else if(k==13)printf("  %lu accounts answered in %.0fms, %.0f a second\n",a,b/1e6,a/(b/1e9));
  else if(k==14)printf("  answers so far: %lu saved, %lu refused, %lu without an answer\n",a%1000000,a/1000000%1000,a/1000000000);
  else if(k==15)printf("  2,000,000 hops %s: %.0fms\n",b?"with every I/O worker stuck":"with I/O at rest",a/1e6);
  else if(k==16)printf("%.3f n%lu asked for %lu jobs and timers\n",wall(),me,a);
  else if(k==17)printf("%.3f n%lu crashed one of each of %lu families\n",wall(),me,a);
  else if(k==18)printf("%.3f n%lu has %lu fallen, %lu halted\n",wall(),me,a,b);
  else if(k==19)printf("  %lu families restarted in %.1fms\n",a,b/1e6);
  else if(k==20)printf("  what is left of their %lu payments\n",a);
  else if(k==21)printf("  one message hopping %lu times: %.1fus a hop\n",a,b/1e3/a);
  else if(k==22)printf("  %lu questions and answers: %.1fus each\n",a,b/1e3/a);
  else if(k==9)printf("n%lu could not open its port\n",me);
  else printf("%.3f n%lu %s n%lu\n",wall(),me,w[k],a);}
int main(int c,char**v){setvbuf(stdout,0,_IOLBF,0);signal(SIGPIPE,SIG_IGN);
  uint64_t a[10]={0};for(int i=2;i<c&&i<12;i++)a[i-2]=strtoull(v[i],0,10);(void)t0;
  if(c>1&&!strcmp(v[1],"bench")){for(uint64_t r=0;r<(a[5]?a[5]:1);r++)demo_bench(a[0],a[1],a[2],a[3],a[4],0);}
  else if(c>1&&!strcmp(v[1],"io")){mkdir("/tmp/actordemo_files",0755);demo_io(a[0],a[1],a[2]?a[2]:60000);}
  else if(c>1&&!strcmp(v[1],"tree"))demo_tree(a[0]);
  else if(c>1&&!strcmp(v[1],"bust")){for(int r=0;r<3;r++)demo_bust(a[0],a[1],a[2]);}
  else {me=a[0];uint64_t ip=(uint64_t)ntohl(inet_addr("127.0.0.1"))<<16;struct timespec t;clock_gettime(CLOCK_REALTIME,&t);
    demo_node(me,t.tv_sec*1000ull+t.tv_nsec/1000000,ip|a[1],a[2],a[2]?ip|a[3]:0,a[4],a[5],a[6],a[7],a[9]);}
  if(blood_last_trap_code())printf("stopped: %s\n",blood_last_trap_msg());return 0;}
