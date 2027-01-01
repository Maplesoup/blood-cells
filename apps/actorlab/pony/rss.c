#include <stdio.h>
#include <stdint.h>
uint64_t actorlab_rss_kb(void){long a,b=0;FILE*f=fopen("/proc/self/statm","r");if(fscanf(f,"%ld %ld",&a,&b)!=2)b=0;fclose(f);return b*4;}
