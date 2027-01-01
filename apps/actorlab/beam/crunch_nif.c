#include <stdint.h>
#include <erl_nif.h>
#include <string.h>
double actorlab_c_sum(const double*,size_t);void actorlab_c_scale(double*,size_t,double);uint64_t actorlab_c_add(uint64_t,uint64_t);
#define F(n) static ERL_NIF_TERM n(ErlNifEnv*e,int c,const ERL_NIF_TERM a[])
F(add){ErlNifUInt64 x,y;enif_get_uint64(e,a[0],&x);enif_get_uint64(e,a[1],&y);return enif_make_uint64(e,actorlab_c_add(x,y));}
static double*from(ErlNifEnv*e,ERL_NIF_TERM l,unsigned*n){enif_get_list_length(e,l,n);double*b=enif_alloc(8ull**n);ERL_NIF_TERM h;for(unsigned i=0;enif_get_list_cell(e,l,&h,&l);i++)enif_get_double(e,h,b+i);return b;}
F(sum_list){unsigned n;double*b=from(e,a[0],&n);double s=actorlab_c_sum(b,n);enif_free(b);return enif_make_double(e,s);}
F(scale_list){unsigned n;double*b=from(e,a[0],&n);actorlab_c_scale(b,n,2);ERL_NIF_TERM l=enif_make_list(e,0);for(unsigned i=n;i-->0;)l=enif_make_list_cell(e,enif_make_double(e,b[i]),l);enif_free(b);return l;}
F(sum_bin){ErlNifBinary b;enif_inspect_binary(e,a[0],&b);return enif_make_double(e,actorlab_c_sum((double*)b.data,b.size/8));}
F(scale_bin){ErlNifBinary b;ERL_NIF_TERM r;enif_inspect_binary(e,a[0],&b);double*o=(double*)enif_make_new_binary(e,b.size,&r);memcpy(o,b.data,b.size);actorlab_c_scale(o,b.size/8,2);return r;}
static ErlNifFunc fs[]={{"add",2,add},{"sum_list",1,sum_list},{"scale_list",1,scale_list},{"sum_bin",1,sum_bin},{"scale_bin",1,scale_bin}};
ERL_NIF_INIT(Elixir.N,fs,NULL,NULL,NULL,NULL)
