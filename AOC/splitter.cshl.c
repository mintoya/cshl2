#include <string.h>
#include <stdio.h>
static inline void cshl_vcpy(volatile void *d, const volatile void *s, size_t n) {
  switch (n) {
  case 1: *(volatile unsigned char *)d = *(const volatile unsigned char *)s; return;
  case 2: *(volatile unsigned short *)d = *(const volatile unsigned short *)s; return;
  case 4: *(volatile unsigned int *)d = *(const volatile unsigned int *)s; return;
  case 8: *(volatile unsigned long long *)d = *(const volatile unsigned long long *)s; return;
  }
  volatile unsigned char *dd = d;
  const volatile unsigned char *ss = s;
  while (n--) *dd++ = *ss++;
}
#include "stdlib.h"
#include "stdio.h"
#include "stdlib.h"
typedef union { unsigned char b[8]; const void *p; } cshl_rom_word;
static const cshl_rom_word cshl_rom_w[167] __attribute__((aligned(16))) = {{.b = {5,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {8,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.p = (const unsigned char *)cshl_rom_w + 1328},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,4,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {16,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {32,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {33,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {1,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {1,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {1,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,1,0,0,0,0,0,0}}};
#define cshl_rom ((const unsigned char *)cshl_rom_w)
typedef signed char *t0;
typedef t0 *t1;
typedef unsigned char *t2;
typedef t2 *t3;
typedef t3 (*t4)(t1);
typedef int (*t5)(int, t3);
typedef int (*t6)(void);
typedef int *t7;
typedef t7 (*t8)(t7);
typedef struct t9 t9;
typedef struct t10 t10;
typedef void *t11;
typedef t11 (*t12)(t10 *, unsigned long long, unsigned long long, t11);
struct t10 { t12 f0; };
typedef t10 *t13;
struct t9 { t13 f0; };
typedef t9 (*t14)(void);
typedef struct t15 t15;
typedef struct t16 t16;
struct t16 { unsigned long long f0; };
typedef struct { t16 v[1]; } t17;
struct t15 { unsigned char f2; t17 f3; };
typedef t15 (*t18)(t15);
typedef t15 *t19;
typedef _Bool (*t20)(void);
typedef _Bool (*t21)(_Bool);
typedef _Bool *t22;
typedef struct t23 t23;
typedef struct t24 t24;
typedef struct { unsigned char v[0]; } t25;
typedef t25 *t26;
struct t24 { unsigned long long f0; t26 f1; };
typedef FILE *t27;
struct t23 { t15 f1; t24 f2; t27 f3; };
typedef t27 (*t28)(void);
typedef struct { unsigned char v[1024]; } t29;
typedef t29 *t30;
typedef t30 (*t31)(t30);
typedef t24 (*t32)(t30);
typedef t23 (*t33)(t27, t24);
typedef t23 (*t34)(t23);
typedef t23 *t35;
typedef struct t36 t36;
typedef struct t37 t37;
typedef struct t38 t38;
struct t38 { unsigned long long f0; t26 f1; };
struct t37 { unsigned long long f1; t38 f2; };
struct t36 { t35 f1; t37 f2; _Bool f3; };
typedef t36 (*t39)(t35);
typedef t36 (*t40)(t36);
typedef t36 *t41;
typedef struct t42 t42;
struct t42 { t24 f1; unsigned long long f2; };
typedef t42 (*t43)(t42);
typedef t42 *t44;
typedef struct t45 t45;
typedef struct t46 t46;
typedef t46 *t47;
typedef struct t48 t48;
typedef struct { const unsigned char v[0]; } t49;
typedef t49 *t50;
struct t48 { unsigned long long f0; t50 f1; };
typedef t15 (*t51)(t47, t48, _Bool);
struct t46 { t51 f0; };
struct t45 { t46 f0; t27 f1; };
typedef t45 (*t52)(t27);
typedef t45 (*t53)(t45);
typedef t45 *t54;
typedef struct t55 t55;
struct t55 { t47 f0; };
typedef t55 (*t56)(t54);
typedef t35 *t57;
typedef t15 (*t58)(void);
typedef t9 *t59;
typedef void (*t60)(t44, t59);
typedef _Bool (*t61)(t15);
typedef unsigned long long (*t62)(void);
typedef t13 (*t63)(t11);
typedef t13 (*t64)(t13);
typedef t13 *t65;
typedef t12 *t66;
typedef t12 (*t67)(void);
typedef t9 (*t68)(t9);
typedef _Bool (*t69)(unsigned long long, unsigned long long);
typedef struct { unsigned char v[2]; } t70;
typedef t70 *t71;
typedef t17 *t72;
typedef t24 (*t73)(t24);
typedef t24 *t74;
typedef t26 *t75;
typedef unsigned long long *t76;
typedef t27 *t77;
typedef struct t78 t78;
struct t78 { };
typedef t78 (*t79)(void);
typedef t35 (*t80)(t35);
typedef t37 (*t81)(t37);
typedef t37 *t82;
typedef t78 (*t83)(t78);
typedef t78 *t84;
typedef t37 (*t85)(t24);
typedef t38 *t86;
typedef t51 *t87;
typedef t51 (*t88)(void);
typedef t54 (*t89)(t47);
typedef _Bool (*t90)(int);
typedef t16 (*t91)(void);
typedef t15 (*t92)(t16);
typedef t24 (*t93)(t48);
typedef struct t94 t94;
typedef struct { unsigned long long v[1]; } t95;
struct t94 { unsigned char f2; t95 f3; };
typedef t94 (*t96)(t27, t24);
typedef _Bool (*t97)(t94);
typedef t16 (*t98)(t94);
typedef struct { unsigned char v[8]; } t99;
typedef t99 *t100;
typedef t16 *t101;
typedef t48 *t102;
typedef struct { unsigned char v[16]; } t103;
typedef t103 *t104;
typedef t104 (*t105)(t102);
typedef t74 (*t106)(t104);
typedef unsigned long long (*t107)(t27, t24);
typedef t94 (*t108)(unsigned long long);
typedef t94 (*t109)(t16);
typedef t94 *t110;
typedef t95 *t111;
typedef t55 (*t112)(t55);
typedef t55 *t113;
typedef t47 *t114;
typedef t47 (*t115)(t47);
typedef void (*t116)(t9, t74);
typedef void (*t117)(t9, t74, unsigned long long);
typedef t11 (*t118)(t26);
typedef t11 (*t119)(t9, unsigned long long, unsigned long long, t11);
typedef t26 (*t120)(t11);
static int f1(int a0, t1 a1);
static t3 f2(t1 a0);
static int f3(int a0, t3 a1);
static int f4(void);
static t7 f5(t7 a0);
static t9 f6(void);
static unsigned long long f7(void);
static t13 f8(t11 a0);
static t13 f9(t13 a0);
static t12 f10(void);
static t11 f11(t13 a0, unsigned long long a1, unsigned long long a2, t11 a3);
static unsigned long long f12(void);
static _Bool f13(unsigned long long a0, unsigned long long a1);
static t9 f14(t9 a0);
static void f15(void);
static void f16(void);
static t15 f17(t15 a0);
static t15 f18(t15 a0);
static void f19(void);
static t15 f20(t15 a0);
static void f21(void);
static _Bool f22(void);
static _Bool f23(_Bool a0);
static t27 f24(void);
static t30 f25(t30 a0);
static t24 f26(t30 a0);
static t24 f27(t24 a0);
static void f28(void);
static t23 f29(t27 a0, t24 a1);
static t23 f30(t23 a0);
static t36 f31(t35 a0);
static t78 f32(void);
static void f33(void);
static t37 f34(t78 a0, t24 a1);
static t37 f35(t24 a0);
static t37 f36(t24 a0);
static t37 f37(t37 a0);
static void f38(void);
static void f39(void);
static void f40(void);
static void f41(void);
static void f42(void);
static void f43(void);
static t35 f44(t35 a0);
static t78 f45(t78 a0);
static void f46(void);
static void f47(void);
static t36 f48(t36 a0);
static t42 f49(t42 a0);
static t27 f50(void);
static t45 f51(t27 a0);
static t45 f52(t45 a0);
static t51 f53(void);
static t15 f54(t47 a0, t48 a1, _Bool a2);
static t54 f55(t47 a0);
static _Bool f56(int a0);
static t16 f57(void);
static t15 f58(t16 a0);
static t15 f59(void);
static void f60(void);
static t24 f61(t48 a0);
static void f62(void);
static t104 f63(t102 a0);
static t74 f64(t104 a0);
static t94 f65(t27 a0, t24 a1);
static unsigned long long f66(t27 a0, t24 a1);
static unsigned long long f67(void);
static t94 f68(unsigned long long a0);
static t94 f69(t16 a0);
static _Bool f70(t94 a0);
static t16 f71(t94 a0);
static t55 f72(t54 a0);
static void f73(void);
static t55 f74(t55 a0);
static t47 f75(t47 a0);
static t15 f76(void);
static void f77(void);
static void f78(t44 a0, t59 a1);
static void f79(t9 a0, t74 a1);
static void f80(t9 a0, t74 a1, unsigned long long a2);
static void f81(void);
static t11 f82(t26 a0);
static t11 f83(t9 a0, unsigned long long a1, unsigned long long a2, t11 a3);
static t26 f84(t11 a0);
static _Bool f85(t15 a0);
static int f86(void);
static int f87(void);
static int f1(int a0, t1 a1) {
  int r0;
  t1 r1;
  t4 r2;
  t3 r3;
  t5 r4;
  int r5;
  r0 = a0;
  r1 = a1;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r2 = f2;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r3 = r2(r1);
#line 22 "splitter.cshl"
  r4 = f3;
#line 22 "splitter.cshl"
  r5 = r4(r0, r3);
#line 22 "splitter.cshl"
  return r5;
}
#line 265 ".zig-cache/cshl-c/splitter.c"
static t3 f2(t1 a0) {
  t1 r0;
  t3 r1;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r1 = (t3)r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r1;
}
#line 276 ".zig-cache/cshl-c/splitter.c"
static int f3(int a0, t3 a1) {
  int r0;
  t3 r1;
  t6 r2;
  int r3;
  int r4;
  t7 r5;
  int r6;
  int r7;
  t7 r8;
  t8 r9;
  t7 r10;
  int r11;
  t14 r12;
  t9 r13;
  t15 r14;
  t18 r15;
  t15 r16;
  t15 r17;
  t19 r18;
  t20 r19;
  _Bool r20;
  t21 r21;
  _Bool r22;
  _Bool r23;
  t22 r24;
  t23 r25;
  t28 r26;
  t27 r27;
  t29 r28;
  t29 r29;
  t30 r30;
  t31 r31;
  t30 r32;
  t32 r33;
  t24 r34;
  t33 r35;
  t23 r36;
  t34 r37;
  t23 r38;
  t23 r39;
  t35 r40;
  _Bool r41;
  t39 r42;
  t36 r43;
  t40 r44;
  t36 r45;
  t36 r46;
  t41 r47;
  _Bool r48;
  t42 r49;
  t43 r50;
  t42 r51;
  t42 r52;
  t44 r53;
  _Bool r54;
  _Bool r55;
  t28 r56;
  t27 r57;
  t52 r58;
  t45 r59;
  t53 r60;
  t45 r61;
  t45 r62;
  t54 r63;
  _Bool r64;
  t56 r65;
  t55 r66;
  _Bool r67;
  int r68;
  _Bool r69;
  t57 r70;
  t35 r71;
  int r72;
  _Bool r73;
  _Bool r74;
  t58 r75;
  t15 r76;
  t9 r77;
  t59 r78;
  t60 r79;
  t15 r81;
  t15 r82;
  t61 r83;
  _Bool r84;
  t6 r85;
  int r86;
  int r87;
  t6 r88;
  int r89;
#line 22 "splitter.cshl"
  r0 = a0;
#line 22 "splitter.cshl"
  r1 = a1;
  r2 = f4;
#line 23 "splitter.cshl"
  r3 = r2();
  memcpy(&r4, &r3, 4);
#line 24 "splitter.cshl"
  r5 = &r4;
#line 24 "splitter.cshl"
  r6 = (printf("%p\n", r5));
  memcpy(&r7, &r3, 4);
#line 25 "splitter.cshl"
  r8 = &r7;
#line 25 "splitter.cshl"
  r9 = f5;
#line 25 "splitter.cshl"
  r10 = r9(r8);
#line 25 "splitter.cshl"
  r11 = (printf("%p\n", r10));
#line 27 "splitter.cshl"
  r12 = f6;
#line 27 "splitter.cshl"
  r13 = r12();
  memset(&r14, 0, 16);
#line 28 "splitter.cshl"
  r15 = f17;
#line 28 "splitter.cshl"
  r16 = r15(r14);
#line 28 "splitter.cshl"
  memcpy(&r17, &r16, 16);
#line 28 "splitter.cshl"
  r18 = &r17;
#line 28 "splitter.cshl"
  r19 = f22;
#line 28 "splitter.cshl"
  r20 = r19();
#line 28 "splitter.cshl"
  r21 = f23;
#line 28 "splitter.cshl"
  r22 = r21(r20);
#line 28 "splitter.cshl"
  memcpy(&r23, &r22, 1);
#line 28 "splitter.cshl"
  r24 = &r23;
  memset(&r25, 0, 40);
#line 29 "splitter.cshl"
  r26 = f24;
#line 29 "splitter.cshl"
  r27 = r26();
#line 29 "splitter.cshl"
  memset(&r28, 0, 1024);
#line 29 "splitter.cshl"
  memcpy(&r29, &r28, 1024);
#line 29 "splitter.cshl"
  r30 = &r29;
#line 29 "splitter.cshl"
  r31 = f25;
#line 29 "splitter.cshl"
  r32 = r31(r30);
#line 29 "splitter.cshl"
  r33 = f26;
#line 29 "splitter.cshl"
  r34 = r33(r32);
#line 29 "splitter.cshl"
  r35 = f29;
#line 29 "splitter.cshl"
  r36 = r35(r27, r34);
#line 29 "splitter.cshl"
  r37 = f30;
#line 29 "splitter.cshl"
  r38 = r37(r36);
#line 29 "splitter.cshl"
  memcpy(&r39, &r38, 40);
#line 29 "splitter.cshl"
  r40 = &r39;
#line 28 "splitter.cshl"
  memcpy(&r41, r24, 1);
#line 28 "splitter.cshl"
  if (r41) {
#line 28 "splitter.cshl"
  } else {
#line 30 "splitter.cshl"
    r42 = f31;
#line 30 "splitter.cshl"
    r43 = r42(r40);
#line 30 "splitter.cshl"
    r44 = f48;
#line 30 "splitter.cshl"
    r45 = r44(r43);
#line 30 "splitter.cshl"
    memcpy(&r46, &r45, 40);
#line 30 "splitter.cshl"
    r47 = &r46;
#line 28 "splitter.cshl"
    memcpy(&r48, r24, 1);
#line 28 "splitter.cshl"
    if (r48) {
#line 28 "splitter.cshl"
    } else {
#line 31 "splitter.cshl"
      memset(&r49, 0, 24);
#line 31 "splitter.cshl"
      r50 = f49;
#line 31 "splitter.cshl"
      r51 = r50(r49);
#line 31 "splitter.cshl"
      memcpy(&r52, &r51, 24);
#line 31 "splitter.cshl"
      r53 = &r52;
#line 28 "splitter.cshl"
      memcpy(&r54, r24, 1);
#line 28 "splitter.cshl"
      if (r54) {
#line 28 "splitter.cshl"
      } else {
#line 28 "splitter.cshl"
        memcpy(&r55, r24, 1);
#line 28 "splitter.cshl"
        if (r55) {
#line 28 "splitter.cshl"
        } else {
#line 34 "splitter.cshl"
          r56 = f50;
#line 34 "splitter.cshl"
          r57 = r56();
#line 34 "splitter.cshl"
          r58 = f51;
#line 34 "splitter.cshl"
          r59 = r58(r57);
#line 34 "splitter.cshl"
          r60 = f52;
#line 34 "splitter.cshl"
          r61 = r60(r59);
#line 34 "splitter.cshl"
          memcpy(&r62, &r61, 16);
#line 34 "splitter.cshl"
          r63 = &r62;
#line 28 "splitter.cshl"
          memcpy(&r64, r24, 1);
#line 28 "splitter.cshl"
          if (r64) {
#line 28 "splitter.cshl"
          } else {
#line 35 "splitter.cshl"
            r65 = f72;
#line 35 "splitter.cshl"
            r66 = r65(r63);
#line 28 "splitter.cshl"
            memcpy(&r67, r24, 1);
#line 28 "splitter.cshl"
            if (r67) {
#line 28 "splitter.cshl"
            } else {
#line 37 "splitter.cshl"
              r68 = (printf("%p\n", r40));
#line 28 "splitter.cshl"
              memcpy(&r69, r24, 1);
#line 28 "splitter.cshl"
              if (r69) {
#line 28 "splitter.cshl"
              } else {
#line 38 "splitter.cshl"
                r70 = (t57)r47;
#line 38 "splitter.cshl"
                memcpy(&r71, r70, 8);
#line 38 "splitter.cshl"
                r72 = (printf("%p\n", r71));
#line 28 "splitter.cshl"
                memcpy(&r73, r24, 1);
#line 28 "splitter.cshl"
                if (r73) {
#line 28 "splitter.cshl"
                } else {
#line 28 "splitter.cshl"
                  memcpy(&r74, r24, 1);
#line 28 "splitter.cshl"
                  if (r74) {
#line 28 "splitter.cshl"
                  } else {
#line 28 "splitter.cshl"
                    r75 = f76;
#line 28 "splitter.cshl"
                    r76 = r75();
#line 28 "splitter.cshl"
                    memcpy(r18, &r76, 16);
#line 28 "splitter.cshl"
                  }
#line 28 "splitter.cshl"
                }
#line 28 "splitter.cshl"
              }
#line 28 "splitter.cshl"
            }
#line 28 "splitter.cshl"
          }
#line 28 "splitter.cshl"
        }
#line 33 "splitter.cshl"
        memcpy(&r77, &r13, 8);
#line 33 "splitter.cshl"
        r78 = &r77;
#line 33 "splitter.cshl"
        r79 = f78;
#line 33 "splitter.cshl"
        r79(r53, r78);
#line 28 "splitter.cshl"
      }
#line 28 "splitter.cshl"
    }
#line 28 "splitter.cshl"
  }
#line 40 "splitter.cshl"
  memcpy(&r81, r18, 16);
#line 40 "splitter.cshl"
  memcpy(&r82, &r81, 16);
#line 40 "splitter.cshl"
  r83 = f85;
#line 40 "splitter.cshl"
  r84 = r83(r82);
#line 40 "splitter.cshl"
  if (r84) {
#line 40 "splitter.cshl"
    r85 = f86;
#line 40 "splitter.cshl"
    r86 = r85();
#line 40 "splitter.cshl"
    memcpy(&r87, &r86, 4);
#line 40 "splitter.cshl"
  } else {
#line 40 "splitter.cshl"
    r88 = f87;
#line 40 "splitter.cshl"
    r89 = r88();
#line 40 "splitter.cshl"
    memcpy(&r87, &r89, 4);
#line 40 "splitter.cshl"
  }
#line 22 "splitter.cshl"
  return r87;
}
#line 609 ".zig-cache/cshl-c/splitter.c"
static int f4(void) {
  int r0;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  memcpy(&r0, "\x05\x00\x00\x00", 4);
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 617 ".zig-cache/cshl-c/splitter.c"
static t7 f5(t7 a0) {
  t7 r0;
#line 21 "splitter.cshl"
  r0 = a0;
#line 21 "splitter.cshl"
  return r0;
}
#line 625 ".zig-cache/cshl-c/splitter.c"
static t9 f6(void) {
  t62 r0;
  unsigned long long r1;
  t11 r2;
  t63 r3;
  t13 r4;
  t64 r5;
  t13 r6;
  t13 r7;
  t65 r8;
  t13 r9;
  t66 r10;
  t67 r11;
  t12 r12;
  t9 r13;
  t68 r14;
  t9 r15;
  t9 r16;
  t59 r17;
  t65 r18;
  t13 r19;
  t13 r20;
  t9 r21;
  t9 r22;
#line 59 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r0 = f7;
#line 59 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r1 = r0();
#line 59 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r2 = (malloc(r1));
#line 59 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r3 = f8;
#line 59 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r4 = r3(r2);
#line 59 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r5 = f9;
#line 59 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r6 = r5(r4);
#line 59 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  memcpy(&r7, &r6, 8);
#line 59 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r8 = &r7;
  memcpy(&r9, r8, 8);
#line 60 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r10 = (t66)r9;
#line 60 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r11 = f10;
#line 60 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r12 = r11();
#line 60 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  memcpy(r10, &r12, 8);
  memset(&r13, 0, 8);
#line 61 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r14 = f14;
#line 61 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r15 = r14(r13);
#line 61 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  memcpy(&r16, &r15, 8);
#line 61 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r17 = &r16;
  r18 = (t65)r17;
#line 62 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  memcpy(&r19, r8, 8);
#line 62 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  memcpy(&r20, &r19, 8);
#line 62 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  memcpy(r18, &r20, 8);
#line 58 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  memcpy(&r21, r17, 8);
#line 58 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  memcpy(&r22, &r21, 8);
#line 58 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  return r22;
}
#line 700 ".zig-cache/cshl-c/splitter.c"
static unsigned long long f7(void) {
  unsigned long long r0;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  memcpy(&r0, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 708 ".zig-cache/cshl-c/splitter.c"
static t13 f8(t11 a0) {
  t11 r0;
  t13 r1;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r1 = (t13)r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r1;
}
#line 719 ".zig-cache/cshl-c/splitter.c"
static t13 f9(t13 a0) {
  t13 r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 727 ".zig-cache/cshl-c/splitter.c"
static t12 f10(void) {
  t12 r0;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = f11;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 735 ".zig-cache/cshl-c/splitter.c"
static t11 f11(t13 a0, unsigned long long a1, unsigned long long a2, t11 a3) {
  t13 r0;
  unsigned long long r1;
  unsigned long long r2;
  t11 r3;
  t62 r4;
  unsigned long long r5;
  t69 r6;
  _Bool r7;
  t11 r8;
  t11 r9;
  t62 r10;
  unsigned long long r11;
  t69 r12;
  _Bool r13;
  t11 r15;
  t11 r16;
  t11 r17;
#line 51 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r0 = a0;
#line 51 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r1 = a1;
#line 51 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r2 = a2;
#line 51 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r3 = a3;
  r4 = f12;
#line 52 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r5 = r4();
#line 52 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r6 = f13;
#line 52 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r7 = r6(r1, r5);
#line 52 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  if (r7) {
#line 52 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r8 = (malloc(r2));
#line 52 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    memcpy(&r9, &r8, 8);
#line 52 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  } else {
    r10 = f12;
#line 53 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r11 = r10();
#line 53 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r12 = f13;
#line 53 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r13 = r12(r2, r11);
#line 53 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    if (r13) {
#line 53 "/home/user/Git/ccshl/test/lib/alloc.cshl"
      free(r3);
#line 53 "/home/user/Git/ccshl/test/lib/alloc.cshl"
      memset(&r15, 0, 8);
#line 53 "/home/user/Git/ccshl/test/lib/alloc.cshl"
      memcpy(&r16, &r15, 8);
#line 53 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    } else {
      r17 = (realloc(r3, r2));
#line 53 "/home/user/Git/ccshl/test/lib/alloc.cshl"
      memcpy(&r16, &r17, 8);
#line 53 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    }
#line 52 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    memcpy(&r9, &r16, 8);
#line 52 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  }
#line 51 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  return r9;
}
#line 806 ".zig-cache/cshl-c/splitter.c"
static unsigned long long f12(void) {
  unsigned long long r0;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  memset(&r0, 0, 8);
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 814 ".zig-cache/cshl-c/splitter.c"
static _Bool f13(unsigned long long a0, unsigned long long a1) {
  unsigned long long r0;
  unsigned long long r1;
  _Bool r2;
#line 28 "/home/user/Git/ccshl/test/lib/equality.cshl"
  r0 = a0;
#line 28 "/home/user/Git/ccshl/test/lib/equality.cshl"
  r1 = a1;
  r2 = r0 == r1;
#line 28 "/home/user/Git/ccshl/test/lib/equality.cshl"
  return r2;
}
#line 827 ".zig-cache/cshl-c/splitter.c"
static t9 f14(t9 a0) {
  t9 r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 835 ".zig-cache/cshl-c/splitter.c"
static void f15(void) {
#line 97 "/home/user/Git/ccshl/test/lib/errors.cshl"
  return;
}
#line 840 ".zig-cache/cshl-c/splitter.c"
static void f16(void) {
#line 189 "/home/user/Git/ccshl/test/lib/sum.cshl"
  return;
}
#line 845 ".zig-cache/cshl-c/splitter.c"
static t15 f17(t15 a0) {
  t15 r0;
  t18 r1;
  t15 r2;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r1 = f18;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r2 = r1(r0);
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r2;
}
#line 859 ".zig-cache/cshl-c/splitter.c"
static t15 f18(t15 a0) {
  t15 r0;
  t18 r1;
  t15 r2;
#line 180 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r0 = a0;
  r1 = f20;
#line 181 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r2 = r1(r0);
#line 180 "/home/user/Git/ccshl/test/lib/sum.cshl"
  return r2;
}
#line 872 ".zig-cache/cshl-c/splitter.c"
static void f19(void) {
#line 69 "/home/user/Git/ccshl/test/lib/sum.cshl"
  return;
}
#line 877 ".zig-cache/cshl-c/splitter.c"
static t15 f20(t15 a0) {
  t15 r0;
  t71 r1;
  t15 r2;
  t15 r3;
  t19 r4;
  t2 r5;
  t19 r6;
  t2 r7;
  t2 r8;
  unsigned char r9;
  unsigned long long r10;
  t2 r11;
  unsigned char r12;
  unsigned char r13;
  t2 r14;
  unsigned long long r15;
  t2 r16;
  t72 r17;
  t19 r18;
  t2 r19;
  unsigned long long r20;
  t2 r21;
  t72 r22;
  t17 r23;
  t17 r24;
  t72 r25;
  t17 r26;
  t17 r27;
  t15 r28;
  t15 r29;
#line 169 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r0 = a0;
#line 171 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r1, cshl_rom + 64, sizeof r1);
  memset(&r2, 0, 16);
#line 172 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r3, &r2, 16);
#line 172 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r4 = &r3;
  r5 = (t2)r4;
#line 173 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r6 = &r0;
#line 173 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r7 = (t2)r6;
#line 173 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r8 = (t2)r1;
#line 173 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r9, r7, 1);
#line 173 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r10 = (unsigned long long)r9;
#line 173 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r11 = r8 + r10;
#line 173 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r12, r11, 1);
#line 173 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r13, &r12, 1);
#line 173 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(r5, &r13, 1);
#line 177 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r14 = (t2)r4;
#line 177 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r15, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 177 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r16 = r14 + r15;
#line 177 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r17 = (t72)r16;
#line 177 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r18 = &r0;
#line 177 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r19 = (t2)r18;
#line 177 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r20, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 177 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r21 = r19 + r20;
#line 177 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r22 = (t72)r21;
#line 177 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r23, r22, 8);
#line 177 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r24, &r23, 8);
#line 177 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r25 = &r24;
#line 177 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r26, r25, 8);
#line 177 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r27, &r26, 8);
#line 177 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(r17, &r27, 8);
#line 169 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r28, r4, 16);
#line 169 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r29, &r28, 16);
#line 169 "/home/user/Git/ccshl/test/lib/sum.cshl"
  return r29;
}
#line 974 ".zig-cache/cshl-c/splitter.c"
static void f21(void) {
#line 28 "/home/user/Git/ccshl/test/lib/equality.cshl"
  return;
}
#line 979 ".zig-cache/cshl-c/splitter.c"
static _Bool f22(void) {
  _Bool r0;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  memset(&r0, 0, 1);
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 987 ".zig-cache/cshl-c/splitter.c"
static _Bool f23(_Bool a0) {
  _Bool r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 995 ".zig-cache/cshl-c/splitter.c"
static t27 f24(void) {
  t27 r0;
#line 12 "/home/user/Git/ccshl/AOC/lib.cshl"
  r0 = (stdin);
#line 12 "/home/user/Git/ccshl/AOC/lib.cshl"
  return r0;
}
#line 1003 ".zig-cache/cshl-c/splitter.c"
static t30 f25(t30 a0) {
  t30 r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 1011 ".zig-cache/cshl-c/splitter.c"
static t24 f26(t30 a0) {
  t30 r0;
  t24 r1;
  t73 r2;
  t24 r3;
  t24 r4;
  t74 r5;
  t2 r6;
  unsigned long long r7;
  t2 r8;
  t75 r9;
  t26 r10;
  t76 r11;
  unsigned long long r12;
  t24 r13;
  t24 r14;
#line 108 "/home/user/Git/ccshl/io.cshl"
  r0 = a0;
#line 20 "/home/user/Git/ccshl/test/lib/slice.cshl"
  memset(&r1, 0, 16);
#line 20 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r2 = f27;
#line 20 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r3 = r2(r1);
#line 20 "/home/user/Git/ccshl/test/lib/slice.cshl"
  memcpy(&r4, &r3, 16);
#line 20 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r5 = &r4;
#line 23 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r6 = (t2)r5;
#line 23 "/home/user/Git/ccshl/test/lib/slice.cshl"
  memcpy(&r7, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 23 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r8 = r6 + r7;
#line 23 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r9 = (t75)r8;
#line 23 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r10 = (t26)r0;
#line 23 "/home/user/Git/ccshl/test/lib/slice.cshl"
  memcpy(r9, &r10, 8);
  r11 = (t76)r5;
#line 24 "/home/user/Git/ccshl/test/lib/slice.cshl"
  memcpy(&r12, "\x00\x04\x00\x00\x00\x00\x00\x00", 8);
#line 24 "/home/user/Git/ccshl/test/lib/slice.cshl"
  memcpy(r11, &r12, 8);
#line 108 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r13, r5, 16);
#line 108 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r14, &r13, 16);
#line 108 "/home/user/Git/ccshl/io.cshl"
  return r14;
}
#line 1064 ".zig-cache/cshl-c/splitter.c"
static t24 f27(t24 a0) {
  t24 r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 1072 ".zig-cache/cshl-c/splitter.c"
static void f28(void) {
#line 30 "/home/user/Git/ccshl/test/lib/equality.cshl"
  return;
}
#line 1077 ".zig-cache/cshl-c/splitter.c"
static t23 f29(t27 a0, t24 a1) {
  t27 r0;
  t24 r1;
  t23 r2;
  t34 r3;
  t23 r4;
  t23 r5;
  t35 r6;
  t2 r7;
  unsigned long long r8;
  t2 r9;
  t74 r10;
  t2 r11;
  unsigned long long r12;
  t2 r13;
  t77 r14;
  t23 r15;
  t23 r16;
#line 206 "/home/user/Git/ccshl/io.cshl"
  r0 = a0;
#line 206 "/home/user/Git/ccshl/io.cshl"
  r1 = a1;
  memset(&r2, 0, 40);
#line 207 "/home/user/Git/ccshl/io.cshl"
  r3 = f30;
#line 207 "/home/user/Git/ccshl/io.cshl"
  r4 = r3(r2);
#line 207 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r5, &r4, 40);
#line 207 "/home/user/Git/ccshl/io.cshl"
  r6 = &r5;
  r7 = (t2)r6;
#line 208 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r8, "\x10\x00\x00\x00\x00\x00\x00\x00", 8);
#line 208 "/home/user/Git/ccshl/io.cshl"
  r9 = r7 + r8;
#line 208 "/home/user/Git/ccshl/io.cshl"
  r10 = (t74)r9;
#line 208 "/home/user/Git/ccshl/io.cshl"
  memcpy(r10, &r1, 16);
  r11 = (t2)r6;
#line 209 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r12, "\x20\x00\x00\x00\x00\x00\x00\x00", 8);
#line 209 "/home/user/Git/ccshl/io.cshl"
  r13 = r11 + r12;
#line 209 "/home/user/Git/ccshl/io.cshl"
  r14 = (t77)r13;
#line 209 "/home/user/Git/ccshl/io.cshl"
  memcpy(r14, &r0, 8);
#line 206 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r15, r6, 40);
#line 206 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r16, &r15, 40);
#line 206 "/home/user/Git/ccshl/io.cshl"
  return r16;
}
#line 1134 ".zig-cache/cshl-c/splitter.c"
static t23 f30(t23 a0) {
  t23 r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 1142 ".zig-cache/cshl-c/splitter.c"
static t36 f31(t35 a0) {
  t35 r0;
  t79 r1;
  t78 r2;
  t35 r3;
  t80 r4;
  t35 r5;
  t35 r6;
  t57 r7;
  t37 r8;
  t81 r9;
  t37 r10;
  t37 r11;
  t82 r12;
  _Bool r13;
  t21 r14;
  _Bool r15;
  t21 r16;
  _Bool r17;
  _Bool r18;
  t22 r19;
  t78 r20;
  t83 r21;
  t78 r22;
  t78 r23;
  t84 r24;
  t35 r25;
  t80 r26;
  t35 r27;
  t35 r28;
  t57 r29;
  t37 r30;
  t81 r31;
  t37 r32;
  t37 r33;
  t82 r34;
  _Bool r35;
  t21 r36;
  _Bool r37;
  t21 r38;
  _Bool r39;
  _Bool r40;
  t22 r41;
  t78 r42;
  t83 r43;
  t78 r44;
  t78 r45;
  t84 r46;
  t36 r47;
  t36 r48;
  t41 r49;
  t57 r50;
  t35 r51;
  t35 r52;
  t41 r53;
  t2 r54;
  unsigned long long r55;
  t2 r56;
  t82 r57;
  t37 r58;
  t37 r59;
  t41 r60;
  t2 r61;
  unsigned long long r62;
  t2 r63;
  t22 r64;
  _Bool r65;
  _Bool r66;
  t40 r67;
  t36 r68;
  t36 r69;
  t41 r70;
  t57 r71;
  t2 r72;
  unsigned long long r73;
  t2 r74;
  t84 r75;
  t36 r76;
  t36 r77;
#line 147 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r0 = a0;
  r1 = f32;
#line 148 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r2 = r1();
#line 156 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memset(&r3, 0, 8);
#line 156 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r4 = f44;
#line 156 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r5 = r4(r3);
#line 156 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r6, &r5, 8);
#line 156 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r7 = &r6;
  memset(&r8, 0, 24);
#line 157 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r9 = f37;
#line 157 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r10 = r9(r8);
#line 157 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r11, &r10, 24);
#line 157 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r12 = &r11;
  memset(&r13, 0, 1);
#line 158 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r14 = f23;
#line 158 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r15 = r14(r13);
#line 158 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r16 = f23;
#line 158 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r17 = r16(r15);
#line 158 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r18, &r17, 1);
#line 158 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r19 = &r18;
  r21 = f45;
#line 159 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r22 = r21(r20);
#line 159 "/home/user/Git/ccshl/test/lib/iter.cshl"
  ;
#line 159 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r24 = &r23;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memset(&r25, 0, 8);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r26 = f44;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r27 = r26(r25);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r28, &r27, 8);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r29 = &r28;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memset(&r30, 0, 24);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r31 = f37;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r32 = r31(r30);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r33, &r32, 24);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r34 = &r33;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memset(&r35, 0, 1);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r36 = f23;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r37 = r36(r35);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r38 = f23;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r39 = r38(r37);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r40, &r39, 1);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r41 = &r40;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r43 = f45;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r44 = r43(r42);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  ;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r46 = &r45;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memset(&r47, 0, 40);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r48, &r47, 40);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r49 = &r48;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r50 = (t57)r49;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r51, r29, 8);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r52, &r51, 8);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(r50, &r52, 8);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r53 = &r48;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r54 = (t2)r53;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r55, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r56 = r54 + r55;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r57 = (t82)r56;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r58, r34, 24);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r59, &r58, 24);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(r57, &r59, 24);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r60 = &r48;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r61 = (t2)r60;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r62, "\x20\x00\x00\x00\x00\x00\x00\x00", 8);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r63 = r61 + r62;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r64 = (t22)r63;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r65, r41, 1);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r66, &r65, 1);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(r64, &r66, 1);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r67 = f48;
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r68 = r67(r48);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r69, &r68, 40);
#line 188 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r70 = &r69;
  r71 = (t57)r70;
#line 189 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(r71, &r0, 8);
  r72 = (t2)r70;
#line 190 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r73, "\x21\x00\x00\x00\x00\x00\x00\x00", 8);
#line 190 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r74 = r72 + r73;
#line 190 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r75 = (t84)r74;
#line 190 "/home/user/Git/ccshl/test/lib/iter.cshl"
  ;
#line 147 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r76, r70, 40);
#line 147 "/home/user/Git/ccshl/test/lib/iter.cshl"
  memcpy(&r77, &r76, 40);
#line 147 "/home/user/Git/ccshl/test/lib/iter.cshl"
  return r77;
}
#line 1381 ".zig-cache/cshl-c/splitter.c"
static t78 f32(void) {
  t78 r0;
#line 50 "/home/user/Git/ccshl/test/lib/iter.cshl"
  return r0;
}
#line 1387 ".zig-cache/cshl-c/splitter.c"
static void f33(void) {
#line 28 "/home/user/Git/ccshl/test/lib/equality.cshl"
  return;
}
#line 1392 ".zig-cache/cshl-c/splitter.c"
static t37 f34(t78 a0, t24 a1) {
  t78 r0;
  t24 r1;
  t85 r2;
  t37 r3;
#line 47 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r0 = a0;
#line 47 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r1 = a1;
#line 47 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r2 = f35;
#line 47 "/home/user/Git/ccshl/test/lib/iter.cshl"
  r3 = r2(r1);
#line 47 "/home/user/Git/ccshl/test/lib/iter.cshl"
  return r3;
}
#line 1409 ".zig-cache/cshl-c/splitter.c"
static t37 f35(t24 a0) {
  t24 r0;
  t85 r1;
  t37 r2;
#line 30 "splitter.cshl"
  r0 = a0;
#line 30 "splitter.cshl"
  r1 = f36;
#line 30 "splitter.cshl"
  r2 = r1(r0);
#line 30 "splitter.cshl"
  return r2;
}
#line 1423 ".zig-cache/cshl-c/splitter.c"
static t37 f36(t24 a0) {
  t24 r0;
  t37 r1;
  t81 r2;
  t37 r3;
  t37 r4;
  t82 r5;
  t2 r6;
  unsigned long long r7;
  t2 r8;
  t86 r9;
  t76 r10;
  t74 r11;
  t76 r12;
  unsigned long long r13;
  t2 r14;
  unsigned long long r15;
  t2 r16;
  t86 r17;
  t2 r18;
  unsigned long long r19;
  t2 r20;
  t75 r21;
  t74 r22;
  t2 r23;
  unsigned long long r24;
  t2 r25;
  t75 r26;
  t26 r27;
  t37 r28;
  t37 r29;
#line 108 "/home/user/Git/ccshl/io.cshl"
  r0 = a0;
#line 84 "/home/user/Git/ccshl/test/lib/slice.cshl"
  memset(&r1, 0, 24);
#line 84 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r2 = f37;
#line 84 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r3 = r2(r1);
#line 84 "/home/user/Git/ccshl/test/lib/slice.cshl"
  memcpy(&r4, &r3, 24);
#line 84 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r5 = &r4;
  r6 = (t2)r5;
#line 85 "/home/user/Git/ccshl/test/lib/slice.cshl"
  memcpy(&r7, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 85 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r8 = r6 + r7;
#line 85 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r9 = (t86)r8;
#line 85 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r10 = (t76)r9;
#line 85 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r11 = &r0;
#line 85 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r12 = (t76)r11;
#line 85 "/home/user/Git/ccshl/test/lib/slice.cshl"
  memcpy(&r13, r12, 8);
#line 85 "/home/user/Git/ccshl/test/lib/slice.cshl"
  memcpy(r10, &r13, 8);
  r14 = (t2)r5;
#line 86 "/home/user/Git/ccshl/test/lib/slice.cshl"
  memcpy(&r15, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 86 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r16 = r14 + r15;
#line 86 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r17 = (t86)r16;
#line 86 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r18 = (t2)r17;
#line 86 "/home/user/Git/ccshl/test/lib/slice.cshl"
  memcpy(&r19, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 86 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r20 = r18 + r19;
#line 86 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r21 = (t75)r20;
#line 86 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r22 = &r0;
#line 86 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r23 = (t2)r22;
#line 86 "/home/user/Git/ccshl/test/lib/slice.cshl"
  memcpy(&r24, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 86 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r25 = r23 + r24;
#line 86 "/home/user/Git/ccshl/test/lib/slice.cshl"
  r26 = (t75)r25;
#line 86 "/home/user/Git/ccshl/test/lib/slice.cshl"
  memcpy(&r27, r26, 8);
#line 86 "/home/user/Git/ccshl/test/lib/slice.cshl"
  memcpy(r21, &r27, 8);
#line 108 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r28, r5, 24);
#line 108 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r29, &r28, 24);
#line 108 "/home/user/Git/ccshl/io.cshl"
  return r29;
}
#line 1520 ".zig-cache/cshl-c/splitter.c"
static t37 f37(t37 a0) {
  t37 r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 1528 ".zig-cache/cshl-c/splitter.c"
static void f38(void) {
#line 7 "/home/user/Git/ccshl/test/lib/iter.cshl"
  return;
}
#line 1533 ".zig-cache/cshl-c/splitter.c"
static void f39(void) {
#line 28 "/home/user/Git/ccshl/test/lib/equality.cshl"
  return;
}
#line 1538 ".zig-cache/cshl-c/splitter.c"
static void f40(void) {
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return;
}
#line 1543 ".zig-cache/cshl-c/splitter.c"
static void f41(void) {
#line 7 "/home/user/Git/ccshl/test/lib/iter.cshl"
  return;
}
#line 1548 ".zig-cache/cshl-c/splitter.c"
static void f42(void) {
#line 28 "/home/user/Git/ccshl/test/lib/equality.cshl"
  return;
}
#line 1553 ".zig-cache/cshl-c/splitter.c"
static void f43(void) {
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return;
}
#line 1558 ".zig-cache/cshl-c/splitter.c"
static t35 f44(t35 a0) {
  t35 r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 1566 ".zig-cache/cshl-c/splitter.c"
static t78 f45(t78 a0) {
  t78 r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 1574 ".zig-cache/cshl-c/splitter.c"
static void f46(void) {
#line 7 "/home/user/Git/ccshl/test/lib/iter.cshl"
  return;
}
#line 1579 ".zig-cache/cshl-c/splitter.c"
static void f47(void) {
#line 28 "/home/user/Git/ccshl/test/lib/equality.cshl"
  return;
}
#line 1584 ".zig-cache/cshl-c/splitter.c"
static t36 f48(t36 a0) {
  t36 r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 1592 ".zig-cache/cshl-c/splitter.c"
static t42 f49(t42 a0) {
  t42 r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 1600 ".zig-cache/cshl-c/splitter.c"
static t27 f50(void) {
  t27 r0;
#line 11 "/home/user/Git/ccshl/AOC/lib.cshl"
  r0 = (stdout);
#line 11 "/home/user/Git/ccshl/AOC/lib.cshl"
  return r0;
}
#line 1608 ".zig-cache/cshl-c/splitter.c"
static t45 f51(t27 a0) {
  t27 r0;
  t45 r1;
  t53 r2;
  t45 r3;
  t45 r4;
  t54 r5;
  t47 r6;
  t87 r7;
  t88 r8;
  t51 r9;
  t2 r10;
  unsigned long long r11;
  t2 r12;
  t77 r13;
  t45 r14;
  t45 r15;
#line 160 "/home/user/Git/ccshl/io.cshl"
  r0 = a0;
  memset(&r1, 0, 16);
#line 161 "/home/user/Git/ccshl/io.cshl"
  r2 = f52;
#line 161 "/home/user/Git/ccshl/io.cshl"
  r3 = r2(r1);
#line 161 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r4, &r3, 16);
#line 161 "/home/user/Git/ccshl/io.cshl"
  r5 = &r4;
  r6 = (t47)r5;
#line 162 "/home/user/Git/ccshl/io.cshl"
  r7 = (t87)r6;
#line 162 "/home/user/Git/ccshl/io.cshl"
  r8 = f53;
#line 162 "/home/user/Git/ccshl/io.cshl"
  r9 = r8();
#line 162 "/home/user/Git/ccshl/io.cshl"
  memcpy(r7, &r9, 8);
  r10 = (t2)r5;
#line 163 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r11, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 163 "/home/user/Git/ccshl/io.cshl"
  r12 = r10 + r11;
#line 163 "/home/user/Git/ccshl/io.cshl"
  r13 = (t77)r12;
#line 163 "/home/user/Git/ccshl/io.cshl"
  memcpy(r13, &r0, 8);
#line 160 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r14, r5, 16);
#line 160 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r15, &r14, 16);
#line 160 "/home/user/Git/ccshl/io.cshl"
  return r15;
}
#line 1662 ".zig-cache/cshl-c/splitter.c"
static t45 f52(t45 a0) {
  t45 r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 1670 ".zig-cache/cshl-c/splitter.c"
static t51 f53(void) {
  t51 r0;
  t51 r1;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = f54;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  memcpy(&r1, &r0, 8);
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r1;
}
#line 1681 ".zig-cache/cshl-c/splitter.c"
static t15 f54(t47 a0, t48 a1, _Bool a2) {
  t47 r0;
  t48 r1;
  _Bool r2;
  t89 r3;
  t54 r4;
  t2 r5;
  unsigned long long r6;
  t2 r7;
  t77 r8;
  t27 r9;
  int r10;
  t90 r11;
  _Bool r12;
  t91 r13;
  t16 r14;
  t92 r15;
  t15 r16;
  t15 r17;
  t58 r18;
  t15 r19;
  t15 r20;
  t2 r21;
  unsigned long long r22;
  t2 r23;
  t77 r24;
  t27 r25;
  t27 r26;
  t93 r27;
  t24 r28;
  t96 r29;
  t94 r30;
  t97 r31;
  _Bool r32;
  t98 r33;
  t16 r34;
  t92 r35;
  t15 r36;
  t15 r37;
  t58 r38;
  t15 r39;
#line 149 "/home/user/Git/ccshl/io.cshl"
  r0 = a0;
#line 149 "/home/user/Git/ccshl/io.cshl"
  r1 = a1;
#line 149 "/home/user/Git/ccshl/io.cshl"
  r2 = a2;
  r3 = f55;
#line 150 "/home/user/Git/ccshl/io.cshl"
  r4 = r3(r0);
  if (r2) {
    r5 = (t2)r4;
#line 152 "/home/user/Git/ccshl/io.cshl"
    memcpy(&r6, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 152 "/home/user/Git/ccshl/io.cshl"
    r7 = r5 + r6;
#line 152 "/home/user/Git/ccshl/io.cshl"
    r8 = (t77)r7;
#line 152 "/home/user/Git/ccshl/io.cshl"
    memcpy(&r9, r8, 8);
#line 152 "/home/user/Git/ccshl/io.cshl"
    r10 = (fflush(r9));
#line 152 "/home/user/Git/ccshl/io.cshl"
    r11 = f56;
#line 152 "/home/user/Git/ccshl/io.cshl"
    r12 = r11(r10);
#line 152 "/home/user/Git/ccshl/io.cshl"
    if (r12) {
      r13 = f57;
#line 153 "/home/user/Git/ccshl/io.cshl"
      r14 = r13();
#line 153 "/home/user/Git/ccshl/io.cshl"
      r15 = f58;
#line 153 "/home/user/Git/ccshl/io.cshl"
      r16 = r15(r14);
#line 152 "/home/user/Git/ccshl/io.cshl"
      memcpy(&r17, &r16, 16);
#line 152 "/home/user/Git/ccshl/io.cshl"
    } else {
#line 154 "/home/user/Git/ccshl/io.cshl"
      r18 = f59;
#line 154 "/home/user/Git/ccshl/io.cshl"
      r19 = r18();
#line 152 "/home/user/Git/ccshl/io.cshl"
      memcpy(&r17, &r19, 16);
#line 152 "/home/user/Git/ccshl/io.cshl"
    }
#line 151 "/home/user/Git/ccshl/io.cshl"
    memcpy(&r20, &r17, 16);
#line 151 "/home/user/Git/ccshl/io.cshl"
  } else {
#line 156 "/home/user/Git/ccshl/io.cshl"
    r21 = (t2)r4;
#line 156 "/home/user/Git/ccshl/io.cshl"
    memcpy(&r22, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 156 "/home/user/Git/ccshl/io.cshl"
    r23 = r21 + r22;
#line 156 "/home/user/Git/ccshl/io.cshl"
    r24 = (t77)r23;
#line 156 "/home/user/Git/ccshl/io.cshl"
    memcpy(&r25, r24, 8);
#line 156 "/home/user/Git/ccshl/io.cshl"
    memcpy(&r26, &r25, 8);
#line 156 "/home/user/Git/ccshl/io.cshl"
    r27 = f61;
#line 156 "/home/user/Git/ccshl/io.cshl"
    r28 = r27(r1);
#line 156 "/home/user/Git/ccshl/io.cshl"
    r29 = f65;
#line 156 "/home/user/Git/ccshl/io.cshl"
    r30 = r29(r26, r28);
    r31 = f70;
#line 157 "/home/user/Git/ccshl/io.cshl"
    r32 = r31(r30);
#line 157 "/home/user/Git/ccshl/io.cshl"
    if (r32) {
#line 157 "/home/user/Git/ccshl/io.cshl"
      r33 = f71;
#line 157 "/home/user/Git/ccshl/io.cshl"
      r34 = r33(r30);
#line 157 "/home/user/Git/ccshl/io.cshl"
      r35 = f58;
#line 157 "/home/user/Git/ccshl/io.cshl"
      r36 = r35(r34);
#line 157 "/home/user/Git/ccshl/io.cshl"
      memcpy(&r37, &r36, 16);
#line 157 "/home/user/Git/ccshl/io.cshl"
    } else {
#line 157 "/home/user/Git/ccshl/io.cshl"
      r38 = f59;
#line 157 "/home/user/Git/ccshl/io.cshl"
      r39 = r38();
#line 157 "/home/user/Git/ccshl/io.cshl"
      memcpy(&r37, &r39, 16);
#line 157 "/home/user/Git/ccshl/io.cshl"
    }
#line 151 "/home/user/Git/ccshl/io.cshl"
    memcpy(&r20, &r37, 16);
#line 151 "/home/user/Git/ccshl/io.cshl"
  }
#line 149 "/home/user/Git/ccshl/io.cshl"
  return r20;
}
#line 1825 ".zig-cache/cshl-c/splitter.c"
static t54 f55(t47 a0) {
  t47 r0;
  t54 r1;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r1 = (t54)r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r1;
}
#line 1836 ".zig-cache/cshl-c/splitter.c"
static _Bool f56(int a0) {
  int r0;
  int r1;
  _Bool r2;
#line 30 "/home/user/Git/ccshl/test/lib/equality.cshl"
  r0 = a0;
  memset(&r1, 0, 4);
#line 31 "/home/user/Git/ccshl/test/lib/equality.cshl"
  r2 = r0 != r1;
#line 30 "/home/user/Git/ccshl/test/lib/equality.cshl"
  return r2;
}
#line 1849 ".zig-cache/cshl-c/splitter.c"
static t16 f57(void) {
  t16 r0;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  memcpy(&r0, "\x01\x00\x00\x00\x00\x00\x00\x00", 8);
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 1857 ".zig-cache/cshl-c/splitter.c"
static t15 f58(t16 a0) {
  t16 r0;
  t15 r1;
  t15 r2;
  t19 r3;
  t2 r4;
  unsigned char r5;
  t2 r6;
  unsigned long long r7;
  t2 r8;
  t72 r9;
  t100 r10;
  t16 r11;
  t101 r12;
  t100 r13;
  t99 r14;
  t99 r15;
  t15 r16;
  t15 r17;
#line 102 "/home/user/Git/ccshl/io.cshl"
  r0 = a0;
#line 49 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memset(&r1, 0, 16);
#line 49 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r2, &r1, 16);
#line 49 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r3 = &r2;
#line 51 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r4 = (t2)r3;
#line 51 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r5, "\x01", 1);
#line 51 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(r4, &r5, 1);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r6 = (t2)r3;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r7, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r8 = r6 + r7;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r9 = (t72)r8;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r10 = (t100)r9;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r11, &r0, 8);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r12 = &r11;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r13 = (t100)r12;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r14, r13, 8);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r15, &r14, 8);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(r10, &r15, 8);
#line 102 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r16, r3, 16);
#line 102 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r17, &r16, 16);
#line 102 "/home/user/Git/ccshl/io.cshl"
  return r17;
}
#line 1920 ".zig-cache/cshl-c/splitter.c"
static t15 f59(void) {
  t15 r0;
  t15 r1;
  t19 r2;
  t2 r3;
  unsigned char r4;
  t2 r5;
  unsigned long long r6;
  t2 r7;
  t72 r8;
  t26 r9;
  unsigned long long r10;
  t11 r11;
  t26 r12;
  t25 r13;
  t25 r14;
  t15 r15;
  t15 r16;
#line 49 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memset(&r0, 0, 16);
#line 49 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r1, &r0, 16);
#line 49 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r2 = &r1;
#line 51 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r3 = (t2)r2;
#line 51 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memset(&r4, 0, 1);
#line 51 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(r3, &r4, 1);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r5 = (t2)r2;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r6, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r7 = r5 + r6;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r8 = (t72)r7;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r9 = (t26)r8;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memset(&r10, 0, 8);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r11 = (t11)r10;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r12 = (t26)r11;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  ;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  ;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  ;
#line 102 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r15, r2, 16);
#line 102 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r16, &r15, 16);
#line 102 "/home/user/Git/ccshl/io.cshl"
  return r16;
}
#line 1980 ".zig-cache/cshl-c/splitter.c"
static void f60(void) {
#line 20 "/home/user/Git/ccshl/test/lib/meta.cshl"
  return;
}
#line 1985 ".zig-cache/cshl-c/splitter.c"
static t24 f61(t48 a0) {
  t48 r0;
  t48 r1;
  t102 r2;
  t105 r3;
  t104 r4;
  t106 r5;
  t74 r6;
  t24 r7;
  t24 r8;
#line 20 "/home/user/Git/ccshl/test/lib/meta.cshl"
  r0 = a0;
#line 23 "/home/user/Git/ccshl/test/lib/meta.cshl"
  memcpy(&r1, &r0, 16);
#line 23 "/home/user/Git/ccshl/test/lib/meta.cshl"
  r2 = &r1;
#line 23 "/home/user/Git/ccshl/test/lib/meta.cshl"
  r3 = f63;
#line 23 "/home/user/Git/ccshl/test/lib/meta.cshl"
  r4 = r3(r2);
#line 23 "/home/user/Git/ccshl/test/lib/meta.cshl"
  r5 = f64;
#line 23 "/home/user/Git/ccshl/test/lib/meta.cshl"
  r6 = r5(r4);
#line 20 "/home/user/Git/ccshl/test/lib/meta.cshl"
  memcpy(&r7, r6, 16);
#line 20 "/home/user/Git/ccshl/test/lib/meta.cshl"
  memcpy(&r8, &r7, 16);
#line 20 "/home/user/Git/ccshl/test/lib/meta.cshl"
  return r8;
}
#line 2017 ".zig-cache/cshl-c/splitter.c"
static void f62(void) {
#line 30 "/home/user/Git/ccshl/test/lib/equality.cshl"
  return;
}
#line 2022 ".zig-cache/cshl-c/splitter.c"
static t104 f63(t102 a0) {
  t102 r0;
  t104 r1;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r1 = (t104)r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r1;
}
#line 2033 ".zig-cache/cshl-c/splitter.c"
static t74 f64(t104 a0) {
  t104 r0;
  t74 r1;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r1 = (t74)r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r1;
}
#line 2044 ".zig-cache/cshl-c/splitter.c"
static t94 f65(t27 a0, t24 a1) {
  t27 r0;
  t24 r1;
  t107 r2;
  unsigned long long r3;
  t74 r4;
  t76 r5;
  unsigned long long r6;
  t69 r7;
  _Bool r8;
  t108 r9;
  t94 r10;
  t94 r11;
  t91 r12;
  t16 r13;
  t109 r14;
  t94 r15;
#line 29 "/home/user/Git/ccshl/io.cshl"
  r0 = a0;
#line 29 "/home/user/Git/ccshl/io.cshl"
  r1 = a1;
  r2 = f66;
#line 30 "/home/user/Git/ccshl/io.cshl"
  r3 = r2(r0, r1);
  r4 = &r1;
#line 31 "/home/user/Git/ccshl/io.cshl"
  r5 = (t76)r4;
#line 31 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r6, r5, 8);
#line 31 "/home/user/Git/ccshl/io.cshl"
  r7 = f13;
#line 31 "/home/user/Git/ccshl/io.cshl"
  r8 = r7(r3, r6);
#line 31 "/home/user/Git/ccshl/io.cshl"
  if (r8) {
    r9 = f68;
#line 32 "/home/user/Git/ccshl/io.cshl"
    r10 = r9(r3);
#line 31 "/home/user/Git/ccshl/io.cshl"
    memcpy(&r11, &r10, 16);
#line 31 "/home/user/Git/ccshl/io.cshl"
  } else {
#line 33 "/home/user/Git/ccshl/io.cshl"
    r12 = f57;
#line 33 "/home/user/Git/ccshl/io.cshl"
    r13 = r12();
#line 33 "/home/user/Git/ccshl/io.cshl"
    r14 = f69;
#line 33 "/home/user/Git/ccshl/io.cshl"
    r15 = r14(r13);
#line 31 "/home/user/Git/ccshl/io.cshl"
    memcpy(&r11, &r15, 16);
#line 31 "/home/user/Git/ccshl/io.cshl"
  }
#line 29 "/home/user/Git/ccshl/io.cshl"
  return r11;
}
#line 2102 ".zig-cache/cshl-c/splitter.c"
static unsigned long long f66(t27 a0, t24 a1) {
  t27 r0;
  t24 r1;
  t74 r2;
  t2 r3;
  unsigned long long r4;
  t2 r5;
  t75 r6;
  t62 r7;
  unsigned long long r8;
  t74 r9;
  t76 r10;
  t26 r11;
  unsigned long long r12;
  unsigned long long r13;
#line 18 "/home/user/Git/ccshl/io.cshl"
  r0 = a0;
#line 18 "/home/user/Git/ccshl/io.cshl"
  r1 = a1;
  r2 = &r1;
#line 19 "/home/user/Git/ccshl/io.cshl"
  r3 = (t2)r2;
#line 19 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r4, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 19 "/home/user/Git/ccshl/io.cshl"
  r5 = r3 + r4;
#line 19 "/home/user/Git/ccshl/io.cshl"
  r6 = (t75)r5;
#line 19 "/home/user/Git/ccshl/io.cshl"
  r7 = f67;
#line 19 "/home/user/Git/ccshl/io.cshl"
  r8 = r7();
#line 19 "/home/user/Git/ccshl/io.cshl"
  r9 = &r1;
#line 19 "/home/user/Git/ccshl/io.cshl"
  r10 = (t76)r9;
#line 19 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r11, r6, 8);
#line 19 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r12, r10, 8);
#line 19 "/home/user/Git/ccshl/io.cshl"
  r13 = ((fwrite)(r11, r8, r12, r0));
#line 18 "/home/user/Git/ccshl/io.cshl"
  return r13;
}
#line 2148 ".zig-cache/cshl-c/splitter.c"
static unsigned long long f67(void) {
  unsigned long long r0;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  memcpy(&r0, "\x01\x00\x00\x00\x00\x00\x00\x00", 8);
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 2156 ".zig-cache/cshl-c/splitter.c"
static t94 f68(unsigned long long a0) {
  unsigned long long r0;
  t94 r1;
  t94 r2;
  t110 r3;
  t2 r4;
  unsigned char r5;
  t2 r6;
  unsigned long long r7;
  t2 r8;
  t111 r9;
  t100 r10;
  unsigned long long r11;
  t76 r12;
  t100 r13;
  t99 r14;
  t99 r15;
  t94 r16;
  t94 r17;
#line 108 "/home/user/Git/ccshl/io.cshl"
  r0 = a0;
#line 49 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memset(&r1, 0, 16);
#line 49 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r2, &r1, 16);
#line 49 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r3 = &r2;
#line 51 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r4 = (t2)r3;
#line 51 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memset(&r5, 0, 1);
#line 51 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(r4, &r5, 1);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r6 = (t2)r3;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r7, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r8 = r6 + r7;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r9 = (t111)r8;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r10 = (t100)r9;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r11, &r0, 8);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r12 = &r11;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r13 = (t100)r12;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r14, r13, 8);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r15, &r14, 8);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(r10, &r15, 8);
#line 108 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r16, r3, 16);
#line 108 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r17, &r16, 16);
#line 108 "/home/user/Git/ccshl/io.cshl"
  return r17;
}
#line 2219 ".zig-cache/cshl-c/splitter.c"
static t94 f69(t16 a0) {
  t16 r0;
  t94 r1;
  t94 r2;
  t110 r3;
  t2 r4;
  unsigned char r5;
  t2 r6;
  unsigned long long r7;
  t2 r8;
  t111 r9;
  t100 r10;
  t16 r11;
  t101 r12;
  t100 r13;
  t99 r14;
  t99 r15;
  t94 r16;
  t94 r17;
#line 108 "/home/user/Git/ccshl/io.cshl"
  r0 = a0;
#line 49 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memset(&r1, 0, 16);
#line 49 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r2, &r1, 16);
#line 49 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r3 = &r2;
#line 51 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r4 = (t2)r3;
#line 51 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r5, "\x01", 1);
#line 51 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(r4, &r5, 1);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r6 = (t2)r3;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r7, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r8 = r6 + r7;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r9 = (t111)r8;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r10 = (t100)r9;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r11, &r0, 8);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r12 = &r11;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r13 = (t100)r12;
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r14, r13, 8);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r15, &r14, 8);
#line 54 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(r10, &r15, 8);
#line 108 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r16, r3, 16);
#line 108 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r17, &r16, 16);
#line 108 "/home/user/Git/ccshl/io.cshl"
  return r17;
}
#line 2282 ".zig-cache/cshl-c/splitter.c"
static _Bool f70(t94 a0) {
  t94 r0;
  t110 r1;
  t2 r2;
  unsigned char r3;
  unsigned char r4;
  _Bool r5;
#line 108 "/home/user/Git/ccshl/io.cshl"
  r0 = a0;
#line 57 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r1 = &r0;
#line 57 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r2 = (t2)r1;
#line 57 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r3, "\x01", 1);
#line 57 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r4, r2, 1);
#line 57 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r5 = r4 == r3;
#line 108 "/home/user/Git/ccshl/io.cshl"
  return r5;
}
#line 2305 ".zig-cache/cshl-c/splitter.c"
static t16 f71(t94 a0) {
  t94 r0;
  t110 r1;
  t2 r2;
  unsigned long long r3;
  t2 r4;
  t111 r5;
  t95 r6;
  t95 r7;
  t111 r8;
  t101 r9;
  t16 r10;
  t16 r11;
#line 108 "/home/user/Git/ccshl/io.cshl"
  r0 = a0;
#line 61 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r1 = &r0;
#line 61 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r2 = (t2)r1;
#line 61 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r3, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 61 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r4 = r2 + r3;
#line 61 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r5 = (t111)r4;
#line 61 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r6, r5, 8);
#line 61 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r7, &r6, 8);
#line 61 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r8 = &r7;
#line 61 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r9 = (t101)r8;
#line 108 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r10, r9, 8);
#line 108 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r11, &r10, 8);
#line 108 "/home/user/Git/ccshl/io.cshl"
  return r11;
}
#line 2346 ".zig-cache/cshl-c/splitter.c"
static t55 f72(t54 a0) {
  t54 r0;
  t55 r1;
  t112 r2;
  t55 r3;
  t55 r4;
  t113 r5;
  t114 r6;
  t47 r7;
  t115 r8;
  t47 r9;
  t55 r10;
  t55 r11;
#line 166 "/home/user/Git/ccshl/io.cshl"
  r0 = a0;
  memset(&r1, 0, 8);
#line 167 "/home/user/Git/ccshl/io.cshl"
  r2 = f74;
#line 167 "/home/user/Git/ccshl/io.cshl"
  r3 = r2(r1);
#line 167 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r4, &r3, 8);
#line 167 "/home/user/Git/ccshl/io.cshl"
  r5 = &r4;
#line 167 "/home/user/Git/ccshl/io.cshl"
  r6 = (t114)r5;
#line 167 "/home/user/Git/ccshl/io.cshl"
  r7 = (t47)r0;
#line 167 "/home/user/Git/ccshl/io.cshl"
  r8 = f75;
#line 167 "/home/user/Git/ccshl/io.cshl"
  r9 = r8(r7);
#line 167 "/home/user/Git/ccshl/io.cshl"
  memcpy(r6, &r9, 8);
#line 166 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r10, r5, 8);
#line 166 "/home/user/Git/ccshl/io.cshl"
  memcpy(&r11, &r10, 8);
#line 166 "/home/user/Git/ccshl/io.cshl"
  return r11;
}
#line 2388 ".zig-cache/cshl-c/splitter.c"
static void f73(void) {
#line 87 "/home/user/Git/ccshl/test/lib/meta.cshl"
  return;
}
#line 2393 ".zig-cache/cshl-c/splitter.c"
static t55 f74(t55 a0) {
  t55 r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 2401 ".zig-cache/cshl-c/splitter.c"
static t47 f75(t47 a0) {
  t47 r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 2409 ".zig-cache/cshl-c/splitter.c"
static t15 f76(void) {
  t58 r0;
  t15 r1;
#line 71 "/home/user/Git/ccshl/test/lib/errors.cshl"
  r0 = f59;
#line 71 "/home/user/Git/ccshl/test/lib/errors.cshl"
  r1 = r0();
#line 28 "splitter.cshl"
  return r1;
}
#line 2420 ".zig-cache/cshl-c/splitter.c"
static void f77(void) {
#line 28 "/home/user/Git/ccshl/test/lib/equality.cshl"
  return;
}
#line 2425 ".zig-cache/cshl-c/splitter.c"
static void f78(t44 a0, t59 a1) {
  t44 r0;
  t59 r1;
  t9 r2;
  t9 r3;
  t74 r4;
  t116 r5;
  t2 r7;
  unsigned long long r8;
  t2 r9;
  t76 r10;
  t62 r11;
  unsigned long long r12;
#line 55 "/home/user/Git/ccshl/test/lib/list.cshl"
  r0 = a0;
#line 55 "/home/user/Git/ccshl/test/lib/list.cshl"
  r1 = a1;
  memcpy(&r2, r1, 8);
#line 56 "/home/user/Git/ccshl/test/lib/list.cshl"
  memcpy(&r3, &r2, 8);
#line 56 "/home/user/Git/ccshl/test/lib/list.cshl"
  r4 = (t74)r0;
#line 56 "/home/user/Git/ccshl/test/lib/list.cshl"
  r5 = f79;
#line 56 "/home/user/Git/ccshl/test/lib/list.cshl"
  r5(r3, r4);
  r7 = (t2)r0;
#line 57 "/home/user/Git/ccshl/test/lib/list.cshl"
  memcpy(&r8, "\x10\x00\x00\x00\x00\x00\x00\x00", 8);
#line 57 "/home/user/Git/ccshl/test/lib/list.cshl"
  r9 = r7 + r8;
#line 57 "/home/user/Git/ccshl/test/lib/list.cshl"
  r10 = (t76)r9;
#line 57 "/home/user/Git/ccshl/test/lib/list.cshl"
  r11 = f12;
#line 57 "/home/user/Git/ccshl/test/lib/list.cshl"
  r12 = r11();
#line 57 "/home/user/Git/ccshl/test/lib/list.cshl"
  memcpy(r10, &r12, 8);
#line 55 "/home/user/Git/ccshl/test/lib/list.cshl"
  return;
}
#line 2468 ".zig-cache/cshl-c/splitter.c"
static void f79(t9 a0, t74 a1) {
  t9 r0;
  t74 r1;
  t62 r2;
  unsigned long long r3;
  t117 r4;
#line 42 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r0 = a0;
#line 42 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r1 = a1;
#line 46 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r2 = f12;
#line 46 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r3 = r2();
#line 46 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r4 = f80;
#line 46 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r4(r0, r1, r3);
#line 42 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  return;
}
#line 2490 ".zig-cache/cshl-c/splitter.c"
static void f80(t9 a0, t74 a1, unsigned long long a2) {
  t9 r0;
  t74 r1;
  unsigned long long r2;
  t76 r3;
  unsigned long long r4;
  unsigned long long r5;
  t62 r6;
  unsigned long long r7;
  t69 r8;
  _Bool r9;
  t62 r10;
  unsigned long long r11;
  t69 r12;
  _Bool r13;
  _Bool r14;
  t2 r15;
  unsigned long long r16;
  t2 r17;
  t75 r18;
  t76 r19;
  unsigned long long r20;
  unsigned long long r21;
  unsigned long long r22;
  unsigned long long r23;
  unsigned long long r24;
  t2 r25;
  unsigned long long r26;
  t2 r27;
  t75 r28;
  t26 r29;
  t26 r30;
  t118 r31;
  t11 r32;
  t119 r33;
  t11 r34;
  t120 r35;
  t26 r36;
  t76 r37;
#line 28 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r0 = a0;
#line 28 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r1 = a1;
#line 28 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r2 = a2;
#line 36 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r3 = (t76)r1;
#line 36 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  memcpy(&r4, r3, 8);
#line 36 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  memcpy(&r5, &r4, 8);
#line 36 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r6 = f12;
#line 36 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r7 = r6();
#line 36 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r8 = f13;
#line 36 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r9 = r8(r5, r7);
#line 36 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r10 = f12;
#line 36 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r11 = r10();
#line 36 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r12 = f13;
#line 36 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r13 = r12(r2, r11);
#line 36 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r14 = r9 && r13;
#line 36 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  if (r14) {
#line 36 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  } else {
    r15 = (t2)r1;
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    memcpy(&r16, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r17 = r15 + r16;
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r18 = (t75)r17;
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r19 = (t76)r1;
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    memcpy(&r20, r19, 8);
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    memcpy(&r21, "\x01\x00\x00\x00\x00\x00\x00\x00", 8);
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r22 = r20 * r21;
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    memcpy(&r23, "\x01\x00\x00\x00\x00\x00\x00\x00", 8);
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r24 = r2 * r23;
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r25 = (t2)r1;
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    memcpy(&r26, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r27 = r25 + r26;
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r28 = (t75)r27;
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    memcpy(&r29, r28, 8);
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    memcpy(&r30, &r29, 8);
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r31 = f82;
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r32 = r31(r30);
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r33 = f83;
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r34 = r33(r0, r22, r24, r32);
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r35 = f84;
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    r36 = r35(r34);
#line 37 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    memcpy(r18, &r36, 8);
    r37 = (t76)r1;
#line 38 "/home/user/Git/ccshl/test/lib/alloc.cshl"
    memcpy(r37, &r2, 8);
#line 36 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  }
#line 28 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  return;
}
#line 2617 ".zig-cache/cshl-c/splitter.c"
static void f81(void) {
#line 28 "/home/user/Git/ccshl/test/lib/equality.cshl"
  return;
}
#line 2622 ".zig-cache/cshl-c/splitter.c"
static t11 f82(t26 a0) {
  t26 r0;
  t11 r1;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r1 = (t11)r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r1;
}
#line 2633 ".zig-cache/cshl-c/splitter.c"
static t11 f83(t9 a0, unsigned long long a1, unsigned long long a2, t11 a3) {
  t9 r0;
  unsigned long long r1;
  unsigned long long r2;
  t11 r3;
  t59 r4;
  t65 r5;
  t13 r6;
  t66 r7;
  t11 r8;
  t12 r9;
#line 13 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r0 = a0;
#line 13 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r1 = a1;
#line 13 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r2 = a2;
#line 13 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r3 = a3;
  r4 = &r0;
#line 14 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r5 = (t65)r4;
#line 14 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  memcpy(&r6, r5, 8);
#line 14 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r7 = (t66)r6;
#line 14 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  memcpy(&r9, r7, 8);
#line 14 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  r8 = r9(r6, r1, r2, r3);
#line 13 "/home/user/Git/ccshl/test/lib/alloc.cshl"
  return r8;
}
#line 2667 ".zig-cache/cshl-c/splitter.c"
static t26 f84(t11 a0) {
  t11 r0;
  t26 r1;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r0 = a0;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  r1 = (t26)r0;
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r1;
}
#line 2678 ".zig-cache/cshl-c/splitter.c"
static _Bool f85(t15 a0) {
  t15 r0;
  t19 r1;
  t2 r2;
  unsigned char r3;
  unsigned char r4;
  _Bool r5;
#line 102 "/home/user/Git/ccshl/io.cshl"
  r0 = a0;
#line 57 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r1 = &r0;
#line 57 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r2 = (t2)r1;
#line 57 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r3, "\x01", 1);
#line 57 "/home/user/Git/ccshl/test/lib/sum.cshl"
  memcpy(&r4, r2, 1);
#line 57 "/home/user/Git/ccshl/test/lib/sum.cshl"
  r5 = r4 == r3;
#line 102 "/home/user/Git/ccshl/io.cshl"
  return r5;
}
#line 2701 ".zig-cache/cshl-c/splitter.c"
static int f86(void) {
  int r0;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  memcpy(&r0, "\x01\x00\x00\x00", 4);
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 2709 ".zig-cache/cshl-c/splitter.c"
static int f87(void) {
  int r0;
#line 106 "/home/user/Git/ccshl/test/lib/convert.cshl"
  memset(&r0, 0, 4);
#line 101 "/home/user/Git/ccshl/test/lib/convert.cshl"
  return r0;
}
#line 2717 ".zig-cache/cshl-c/splitter.c"
static void cshl_init(void) {
#line 22 "splitter.cshl"
  return;
}
#line 2722 ".zig-cache/cshl-c/splitter.c"
int main(int argc, char **argv) {
  (void)argc; (void)argv;
  cshl_init();
  return f1(argc, (void *)argv);
}
