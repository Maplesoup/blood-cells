#include <stdint.h>
#include <stddef.h>
uint64_t actorlab_c_add(uint64_t a,uint64_t b){return a+b;}
double actorlab_c_sum(const double*x,size_t n){double s=0;for(size_t i=0;i<n;i++)s+=x[i];return s;}
void actorlab_c_scale(double*x,size_t n,double by){for(size_t i=0;i<n;i++)x[i]*=by;}
/* Only crunch.c records; the actor benchmark links this and never calls it. */
__attribute__((weak)) void actorlab_record(uint64_t k,uint64_t ns,double v){(void)k;(void)ns;(void)v;}
__attribute__((weak)) void actorlab_event(uint64_t k,uint64_t n,uint64_t v){(void)k;(void)n;(void)v;}
