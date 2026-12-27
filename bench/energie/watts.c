// watts : puissance totale du Mac (clé SMC PSTR), dix fois par seconde, « secondes watts »
#include <IOKit/IOKitLib.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <unistd.h>
#include <time.h>
typedef struct{char major,minor,build,reserved;uint16_t release;}V; typedef struct{uint16_t version,length;uint32_t c,g,m;}P; typedef struct{uint32_t size,type;char attr;}I;
typedef struct{uint32_t key;V vers;P lim;I info;char result,status,data8;uint32_t data32;unsigned char bytes[32];}K;
static io_connect_t c; static int call(K*in,K*out){size_t n=sizeof(K);return IOConnectCallStructMethod(c,2,in,sizeof(K),out,&n);}
static uint32_t k(const char*s){return (s[0]<<24)|(s[1]<<16)|(s[2]<<8)|s[3];}
static double rd(const char*s){K a={0},b={0};a.key=k(s);a.data8=9;if(call(&a,&b))return -1;I i=b.info;memset(&a,0,sizeof a);a.key=k(s);a.info.size=i.size;a.data8=5;if(call(&a,&b))return -1;if(i.type==k("flt ")){float f;memcpy(&f,b.bytes,4);return f;}return -2;}
int main(int n,char**v){io_service_t s=IOServiceGetMatchingService(0,IOServiceMatching("AppleSMC"));if(IOServiceOpen(s,mach_task_self(),0,&c)){puts("refusé");return 1;}
 double end=n>1?atof(v[1]):5;struct timespec a,b;clock_gettime(CLOCK_REALTIME,&a);for(;;){clock_gettime(CLOCK_REALTIME,&b);double t=(b.tv_sec-a.tv_sec)+(b.tv_nsec-a.tv_nsec)/1e9;if(t>end)break;printf("%.2f %.3f\n",b.tv_sec+b.tv_nsec/1e9,rd("PSTR"));fflush(stdout);usleep(100000);}}
