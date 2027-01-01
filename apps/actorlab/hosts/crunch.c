/* Runs the Blood workloads and the same loops in C. Prints the median of 7 runs and each answer. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <time.h>
void actorlab_crunch(void);uint64_t actorlab_c_add(uint64_t,uint64_t);double actorlab_c_sum(const double*,size_t);void actorlab_c_scale(double*,size_t,double);
uint64_t actorlab_now(void){struct timespec a;clock_gettime(CLOCK_MONOTONIC,&a);return a.tv_sec*1000000000ull+a.tv_nsec;}
static double t[2][8][7],v[2][8];static int run,side;
void actorlab_record(uint64_t k,uint64_t ns,double x){t[side][k][run]=ns/1e6;v[side][k]=x;}
void actorlab_mark(uint64_t w){}void actorlab_delay(uint64_t n){}void actorlab_report(uint64_t a,uint64_t b,uint64_t c,uint64_t d,uint64_t e,uint64_t f){}
#define T uint64_t s=actorlab_now()
#define R(k,x) actorlab_record(k,actorlab_now()-s,x)
static void c_side(void){
 {T;uint64_t n=400,tot=0;for(uint64_t q=0;q<n;q++)for(uint64_t p=0;p<n;p++){double cr=(double)p/n*3-2,ci=(double)q/n*2-1,x=0,y=0;uint64_t k=0;while(k<200&&x*x+y*y<=4){double z=x*x-y*y+cr;y=2*x*y+ci;x=z;k++;}tot+=k;}R(0,tot);}
 {T;size_t n=256;double*a=malloc(n*n*8),*b=malloc(n*n*8),*c=calloc(n*n,8);for(size_t i=0;i<n*n;i++){a[i]=i%7+.5;b[i]=i%5+.25;}for(size_t i=0;i<n;i++)for(size_t k=0;k<n;k++){double r=a[i*n+k];for(size_t j=0;j<n;j++)c[i*n+j]+=r*b[k*n+j];}double z=0;for(size_t i=0;i<n*n;i++)z+=c[i];R(1,z);free(a);free(b);free(c);}
 {T;size_t n=2000000,cnt=0;uint8_t*m=calloc(n+1,1);for(size_t i=2;i<=n;i++)if(!m[i]){cnt++;for(size_t j=i*i;j<=n;j+=i)m[j]=1;}R(2,cnt);free(m);}
 {T;uint64_t x=0x9E3779B9;for(int i=0;i<20000000;i++){x^=(x&0x3FFFFFFFFFFF)<<13;x^=x>>7;x^=(x&0x3FFFFFFFFFF)<<17;}R(3,x%1000003);}
 {T;uint64_t a=0;for(uint64_t i=0;i<10000000;i++)a=actorlab_c_add(a,i);R(4,a);}
 double*xs=malloc(8000000);for(int i=0;i<1000000;i++)xs[i]=i%1000+.5;
 {T;double z=actorlab_c_sum(xs,1000000);R(5,z);}{T;actorlab_c_scale(xs,1000000,2);R(6,xs[999999]);}
 {T;double z=0;for(int i=0;i<1000000;i++)z+=xs[i];R(7,z);}free(xs);}
static int cmp(const void*a,const void*b){double x=*(double*)a,y=*(double*)b;return x<y?-1:x>y;}
int main(void){const char*nm[]={"mandelbrot 400x400","matrix multiply 256","primes to 2M","integer mixing 20M","10M tiny C calls","C sums 1M floats","C scales 1M floats","own loop sums 1M floats"};
 for(run=0;run<7;run++){side=0;actorlab_crunch();side=1;c_side();}
 for(int k=0;k<8;k++){for(int s=0;s<2;s++)qsort(t[s][k],7,8,cmp);printf("%-24s blood=%9.3fms C=%9.3fms answer=%.3f %s\n",nm[k],t[0][k][3],t[1][k][3],v[0][k],v[0][k]==v[1][k]?"same":"DIFFERENT");}}
