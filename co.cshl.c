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
static const cshl_rom_word cshl_rom_w[74] __attribute__((aligned(16))) = {{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {8,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {1,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {1,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.p = (const unsigned char *)cshl_rom_w + 512},{.b = {0,0,0,0,0,0,0,0}},{.b = {9,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {5,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {24,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {25,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.p = (const unsigned char *)cshl_rom_w + 528},{.b = {0,0,0,0,0,0,0,0}},{.p = (const unsigned char *)cshl_rom_w + 544},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {20,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {48,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {10,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.p = (const unsigned char *)cshl_rom_w + 560},{.b = {0,0,0,0,0,0,0,0}},{.p = (const unsigned char *)cshl_rom_w + 576},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {1,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {105,116,101,114,97,116,111,114}},{.b = {10,0,0,0,0,0,0,0}},{.b = {0,1,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {0,1,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {10,0,0,0,0,0,0,0}},{.b = {0,0,0,0,0,0,0,0}},{.b = {99,111,114,111,117,116,105,110}},{.b = {101,10,0,0,0,0,0,0}}};
#define cshl_rom ((const unsigned char *)cshl_rom_w)
typedef int (*t0)(void);
typedef FILE *t1;
typedef t1 (*t2)(void);
typedef struct t3 t3;
typedef struct t4 t4;
typedef t4 *t5;
typedef struct t6 t6;
typedef struct { const unsigned char v[0]; } t7;
typedef t7 *t8;
struct t6 { unsigned long long f0; t8 f1; };
typedef struct t9 t9;
typedef struct t10 t10;
struct t10 { unsigned long long f0; };
typedef struct { t10 v[1]; } t11;
struct t9 { unsigned char f2; t11 f3; };
typedef t9 (*t12)(t5, t6, _Bool);
struct t4 { t12 f0; };
struct t3 { t4 f0; t1 f1; };
typedef t3 (*t13)(t1);
typedef t3 *t14;
typedef struct t15 t15;
struct t15 { t5 f0; };
typedef t15 (*t16)(t14);
typedef t15 (*t17)(t15);
typedef t15 *t18;
typedef t9 (*t19)(t15);
typedef unsigned long long (*t20)(void);
typedef struct t21 t21;
struct t21 { unsigned long long f1; unsigned long long f2; };
typedef t21 (*t22)(unsigned long long, unsigned long long);
typedef t21 *t23;
typedef struct t24 t24;
struct t24 { t23 f1; t21 f2; _Bool f3; };
typedef t24 (*t25)(t23);
typedef t24 (*t26)(t24);
typedef t24 *t27;
typedef struct t28 t28;
typedef struct { unsigned long long v[1]; } t29;
struct t28 { unsigned char f2; t29 f3; };
typedef t28 (*t30)(t27);
typedef _Bool (*t31)(t28);
typedef unsigned long long (*t32)(t28);
typedef unsigned long long (*t33)(unsigned long long);
typedef unsigned long long *t34;
typedef struct t35 t35;
struct t35 { unsigned long long f0; };
typedef t35 *t36;
typedef t35 (*t37)(t35);
typedef t9 (*t38)(t15, t35);
typedef struct t39 t39;
typedef struct t40 t40;
struct t40 { unsigned f0; t21 f1; t21 f2; t21 f3; };
struct t39 { unsigned long long f2; t40 f3; };
typedef t39 (*t41)(t21);
typedef t39 (*t42)(t39);
typedef t39 *t43;
typedef t28 (*t44)(t43);
typedef struct t45 t45;
struct t45 { unsigned long long f0; };
typedef t45 *t46;
typedef t45 (*t47)(t45);
typedef t9 (*t48)(t15, t45);
typedef t3 (*t49)(t3);
typedef t12 *t50;
typedef t12 (*t51)(void);
typedef unsigned char *t52;
typedef t1 *t53;
typedef t14 (*t54)(t5);
typedef t1 (*t55)(t1);
typedef _Bool (*t56)(int);
typedef t10 (*t57)(void);
typedef t9 (*t58)(t10);
typedef t9 (*t59)(void);
typedef struct t60 t60;
typedef struct { unsigned char v[0]; } t61;
typedef t61 *t62;
struct t60 { unsigned long long f0; t62 f1; };
typedef t60 (*t63)(t6);
typedef struct t64 t64;
struct t64 { unsigned char f2; t29 f3; };
typedef t64 (*t65)(t1, t60);
typedef _Bool (*t66)(t64);
typedef t10 (*t67)(t64);
typedef t9 *t68;
typedef t11 *t69;
typedef struct { unsigned char v[8]; } t70;
typedef t70 *t71;
typedef t10 *t72;
typedef void *t73;
typedef t6 *t74;
typedef struct { unsigned char v[16]; } t75;
typedef t75 *t76;
typedef t76 (*t77)(t74);
typedef t60 *t78;
typedef t78 (*t79)(t76);
typedef unsigned long long (*t80)(t1, t60);
typedef _Bool (*t81)(unsigned long long, unsigned long long);
typedef t64 (*t82)(unsigned long long);
typedef t64 (*t83)(t10);
typedef t62 *t84;
typedef t52 (*t85)(t62);
typedef t64 *t86;
typedef t29 *t87;
typedef t5 *t88;
typedef t5 (*t89)(t5);
typedef t6 (*t90)(void);
typedef struct { unsigned char v[9]; } t91;
typedef t91 *t92;
typedef t92 (*t93)(t92);
typedef t60 (*t94)(t92);
typedef t6 (*t95)(t60);
typedef t60 (*t96)(t60);
typedef t76 (*t97)(t78);
typedef t74 (*t98)(t76);
typedef t21 (*t99)(t21);
typedef struct t100 t100;
struct t100 { };
typedef t100 (*t101)(void);
typedef t23 (*t102)(t23);
typedef t23 *t103;
typedef _Bool (*t104)(_Bool);
typedef _Bool *t105;
typedef t100 (*t106)(t100);
typedef t100 *t107;
typedef t21 (*t108)(unsigned long long);
typedef struct t109 t109;
struct t109 { };
typedef t28 (*t110)(t109);
typedef t28 (*t111)(t28);
typedef t28 *t112;
typedef _Bool (*t113)(_Bool, _Bool);
typedef t28 (*t114)(t23);
typedef t21 (*t115)(t100, unsigned long long);
typedef t109 *t116;
typedef struct { unsigned char v[2]; } t117;
typedef t117 *t118;
typedef t28 (*t119)(unsigned long long);
typedef t9 (*t120)(t9);
typedef _Bool (*t121)(void);
typedef t9 (*t122)(unsigned long long, t15);
typedef _Bool (*t123)(t9);
typedef t10 (*t124)(t9);
typedef void (*t125)(t9);
typedef struct { unsigned char v[20]; } t126;
typedef t126 *t127;
typedef t127 (*t128)(t127);
typedef t60 (*t129)(t127);
typedef _Bool (*t130)(unsigned long long);
typedef t52 (*t131)(t60, unsigned long long);
typedef struct { unsigned char v[1]; } t132;
typedef unsigned char (*t133)(t132);
typedef unsigned char (*t134)(unsigned long long);
typedef t60 (*t135)(t60, unsigned long long, unsigned long long);
typedef t9 (*t136)(t15, t60);
typedef t132 *t137;
typedef unsigned long long (*t138)(t62);
typedef t62 (*t139)(unsigned long long);
typedef t6 (*t140)(t78);
typedef t137 (*t141)(t137);
typedef t60 (*t142)(t137);
typedef struct { unsigned char v[10]; } t143;
typedef t143 *t144;
typedef t144 (*t145)(t144);
typedef t60 (*t146)(t144);
typedef t40 *t147;
typedef t40 (*t148)(t40);
typedef _Bool (*t149)(t43);
typedef unsigned long long (*t150)(t40 *);
typedef unsigned *t151;
typedef _Bool (*t152)(unsigned);
static int f1(void);
static int f2(void);
static t1 f3(void);
static t3 f4(t1 a0);
static t3 f5(t3 a0);
static t12 f6(void);
static t9 f7(t5 a0, t6 a1, _Bool a2);
static t14 f8(t5 a0);
static t1 f9(t1 a0);
static _Bool f10(int a0);
static t10 f11(void);
static t9 f12(t10 a0);
static t9 f13(void);
static void f14(void);
static t60 f15(t6 a0);
static void f16(void);
static t76 f17(t74 a0);
static t78 f18(t76 a0);
static t64 f19(t1 a0, t60 a1);
static unsigned long long f20(t1 a0, t60 a1);
static t52 f21(t62 a0);
static unsigned long long f22(void);
static unsigned long long f23(unsigned long long a0);
static _Bool f24(unsigned long long a0, unsigned long long a1);
static t64 f25(unsigned long long a0);
static t64 f26(t10 a0);
static _Bool f27(t64 a0);
static t10 f28(t64 a0);
static t15 f29(t14 a0);
static void f30(void);
static t15 f31(t15 a0);
static t5 f32(t5 a0);
static t9 f33(t15 a0);
static t6 f34(void);
static void f35(void);
static void f36(void);
static void f37(void);
static void f38(void);
static t92 f39(t92 a0);
static t60 f40(t92 a0);
static t60 f41(t60 a0);
static void f42(void);
static t6 f43(t60 a0);
static t76 f44(t78 a0);
static t74 f45(t76 a0);
static unsigned long long f46(void);
static t21 f47(unsigned long long a0, unsigned long long a1);
static void f48(void);
static void f49(void);
static void f50(void);
static t21 f51(t21 a0);
static t24 f52(t23 a0);
static t100 f53(void);
static void f54(void);
static t21 f55(t100 a0, unsigned long long a1);
static t21 f56(unsigned long long a0);
static void f57(void);
static void f58(void);
static void f59(void);
static void f60(void);
static t23 f61(t23 a0);
static _Bool f62(_Bool a0);
static t100 f63(t100 a0);
static void f64(void);
static t24 f65(t24 a0);
static void f66(void);
static void f67(void);
static void f68(void);
static t28 f69(t27 a0);
static t28 f70(t109 a0);
static t28 f71(t109 a0);
static void f72(void);
static t28 f73(t109 a0);
static t28 f74(t28 a0);
static t28 f75(t28 a0);
static t28 f76(t28 a0);
static _Bool f77(_Bool a0, _Bool a1);
static t28 f78(t23 a0);
static unsigned long long f79(unsigned long long a0);
static t28 f80(unsigned long long a0);
static _Bool f81(t28 a0);
static unsigned long long f82(t28 a0);
static unsigned long long f83(t28 a0);
static t35 f84(t35 a0);
static t9 f85(t15 a0, t35 a1);
static void f86(void);
static void f87(void);
static t9 f88(t9 a0);
static t9 f89(t9 a0);
static void f90(void);
static t9 f91(t9 a0);
static void f92(void);
static _Bool f93(void);
static void f94(void);
static void f95(void);
static void f96(void);
static void f97(void);
static t9 f98(unsigned long long a0, t15 a1);
static t127 f99(t127 a0);
static t60 f100(t127 a0);
static unsigned long long f101(void);
static void f102(void);
static _Bool f103(unsigned long long a0);
static _Bool f104(_Bool a0, _Bool a1);
static t52 f105(t60 a0, unsigned long long a1);
static unsigned char f106(t132 a0);
static unsigned char f107(unsigned long long a0);
static t60 f108(t60 a0, unsigned long long a1, unsigned long long a2);
static unsigned long long f109(t62 a0);
static t62 f110(unsigned long long a0);
static t9 f111(t15 a0, t60 a1);
static t6 f112(t78 a0);
static void f113(void);
static void f114(void);
static _Bool f115(t9 a0);
static t10 f116(t9 a0);
static void f117(void);
static void f118(t9 a0);
static void f119(t9 a0);
static t9 f120(void);
static void f121(void);
static t9 f122(t15 a0);
static t6 f123(void);
static void f124(void);
static void f125(void);
static void f126(void);
static t137 f127(t137 a0);
static t60 f128(t137 a0);
static t9 f129(void);
static t9 f130(t15 a0);
static t6 f131(void);
static void f132(void);
static void f133(void);
static void f134(void);
static t144 f135(t144 a0);
static t60 f136(t144 a0);
static t39 f137(t21 a0);
static t21 f138(unsigned long long a0);
static t39 f139(t21 a0);
static unsigned long long f140(t147 a0);
static void f141(void);
static void f142(void);
static t40 f143(t40 a0);
static void f144(void);
static t39 f145(t39 a0);
static void f146(void);
static void f147(void);
static void f148(void);
static t28 f149(t43 a0);
static _Bool f150(t43 a0);
static _Bool f151(unsigned a0);
static t45 f152(t45 a0);
static t9 f153(t15 a0, t45 a1);
static void f154(void);
static void f155(void);
static t9 f156(void);
static t24 f157(t24 a0);
static t39 f158(t39 a0);
static int f1(void) {
  t0 r0;
  int r1;
  r0 = f2;
  r1 = r0();
  return r1;
}

static int f2(void) {
  t2 r0;
  t1 r1;
  t13 r2;
  t3 r3;
  t3 r4;
  t14 r5;
  t16 r6;
  t15 r7;
  t17 r8;
  t15 r9;
  t15 r10;
  t18 r11;
  t15 r12;
  t15 r13;
  t19 r14;
  t9 r15;
  unsigned long long r16;
  t20 r17;
  unsigned long long r18;
  t22 r19;
  t21 r20;
  t21 r21;
  t23 r22;
  t25 r23;
  t24 r24;
  t26 r25;
  t24 r26;
  t24 r27;
  t27 r28;
  t24 r29;
  t24 r30;
  t26 r31;
  t24 r32;
  t24 r33;
  t27 r34;
  t30 r35;
  t28 r36;
  t31 r37;
  _Bool r38;
  t32 r39;
  unsigned long long r40;
  t15 r41;
  t15 r42;
  t33 r43;
  unsigned long long r44;
  unsigned long long r45;
  t34 r46;
  unsigned long long r47;
  t33 r48;
  unsigned long long r49;
  unsigned long long r50;
  t34 r51;
  unsigned long long r52;
  t33 r53;
  unsigned long long r54;
  unsigned long long r55;
  t34 r56;
  t35 r57;
  t35 r58;
  t36 r59;
  t34 r60;
  t37 r61;
  t35 r62;
  t35 r63;
  t36 r64;
  t34 r65;
  unsigned long long r66;
  unsigned long long r67;
  t35 r68;
  t35 r69;
  t37 r70;
  t35 r71;
  t38 r72;
  t9 r73;
  t15 r74;
  t15 r75;
  t19 r76;
  t9 r77;
  unsigned long long r78;
  t20 r79;
  unsigned long long r80;
  t22 r81;
  t21 r82;
  t41 r83;
  t39 r84;
  t42 r85;
  t39 r86;
  t39 r87;
  t43 r88;
  t39 r89;
  t39 r90;
  t42 r91;
  t39 r92;
  t39 r93;
  t43 r94;
  t44 r95;
  t28 r96;
  t31 r97;
  _Bool r98;
  t32 r99;
  unsigned long long r100;
  t15 r101;
  t15 r102;
  t33 r103;
  unsigned long long r104;
  unsigned long long r105;
  t34 r106;
  unsigned long long r107;
  t33 r108;
  unsigned long long r109;
  unsigned long long r110;
  t34 r111;
  unsigned long long r112;
  t33 r113;
  unsigned long long r114;
  unsigned long long r115;
  t34 r116;
  t45 r117;
  t45 r118;
  t46 r119;
  t34 r120;
  t47 r121;
  t45 r122;
  t45 r123;
  t46 r124;
  t34 r125;
  unsigned long long r126;
  unsigned long long r127;
  t45 r128;
  t45 r129;
  t47 r130;
  t45 r131;
  t48 r132;
  t9 r133;
  t24 r134;
  t24 r135;
  t26 r136;
  t24 r137;
  t39 r138;
  t39 r139;
  t42 r140;
  t39 r141;
  int r142;
  r0 = f3;
  r1 = r0();
  r2 = f4;
  { t3 cshl_v = r2(r1); memcpy(&r3, &cshl_v, sizeof r3); }
  memcpy(&r4, &r3, 16);
  r5 = &r4;
  r6 = f29;
  { t15 cshl_v = r6(r5); memcpy(&r7, &cshl_v, sizeof r7); }
  r8 = f31;
  { t15 cshl_v = r8(r7); memcpy(&r9, &cshl_v, sizeof r9); }
  memcpy(&r10, &r9, 8);
  r11 = &r10;
  memcpy(&r12, r11, 8);
  memcpy(&r13, &r12, 8);
  r14 = f33;
  { t9 cshl_v = r14(r13); memcpy(&r15, &cshl_v, sizeof r15); }
  memset(&r16, 0, 8);
  r17 = f46;
  r18 = r17();
  r19 = f47;
  { t21 cshl_v = r19(r16, r18); memcpy(&r20, &cshl_v, sizeof r20); }
  memcpy(&r21, &r20, 16);
  r22 = &r21;
  r23 = f52;
  { t24 cshl_v = r23(r22); memcpy(&r24, &cshl_v, sizeof r24); }
  r25 = f65;
  { t24 cshl_v = r25(r24); memcpy(&r26, &cshl_v, sizeof r26); }
  memcpy(&r27, &r26, 32);
  r28 = &r27;
  memcpy(&r29, r28, 32);
  memcpy(&r30, &r29, 32);
  r31 = f65;
  { t24 cshl_v = r31(r30); memcpy(&r32, &cshl_v, sizeof r32); }
  memcpy(&r33, &r32, 32);
  r34 = &r33;
  for (;;) { L0:;
    r35 = f69;
    { t28 cshl_v = r35(r34); memcpy(&r36, &cshl_v, sizeof r36); }
    r37 = f81;
    r38 = r37(r36);
    if (r38) {
    } else {
      r39 = f83;
      r40 = r39(r36);
      memcpy(&r41, r11, 8);
      memcpy(&r42, &r41, 8);
      r43 = f23;
      r44 = r43(r40);
      memcpy(&r45, &r44, 8);
      r46 = &r45;
      memset(&r47, 0, 8);
      r48 = f23;
      r49 = r48(r47);
      memcpy(&r50, &r49, 8);
      r51 = &r50;
      memset(&r52, 0, 8);
      r53 = f23;
      r54 = r53(r52);
      memcpy(&r55, &r54, 8);
      r56 = &r55;
      memset(&r57, 0, 8);
      memcpy(&r58, &r57, 8);
      r59 = &r58;
      r60 = (t34)r59;
      memcpy(r60, &r55, 8);
      r61 = f84;
      { t35 cshl_v = r61(r58); memcpy(&r62, &cshl_v, sizeof r62); }
      memcpy(&r63, &r62, 8);
      r64 = &r63;
      r65 = (t34)r64;
      memcpy(&r66, r46, 8);
      memcpy(&r67, &r66, 8);
      memcpy(r65, &r67, 8);
      memcpy(&r68, r64, 8);
      memcpy(&r69, &r68, 8);
      r70 = f84;
      { t35 cshl_v = r70(r69); memcpy(&r71, &cshl_v, sizeof r71); }
      r72 = f85;
      { t9 cshl_v = r72(r42, r71); memcpy(&r73, &cshl_v, sizeof r73); }
      goto L0;
    }
  break; }
  memcpy(&r74, r11, 8);
  memcpy(&r75, &r74, 8);
  r76 = f130;
  { t9 cshl_v = r76(r75); memcpy(&r77, &cshl_v, sizeof r77); }
  memset(&r78, 0, 8);
  r79 = f46;
  r80 = r79();
  r81 = f47;
  { t21 cshl_v = r81(r78, r80); memcpy(&r82, &cshl_v, sizeof r82); }
  r83 = f137;
  { t39 cshl_v = r83(r82); memcpy(&r84, &cshl_v, sizeof r84); }
  r85 = f145;
  { t39 cshl_v = r85(r84); memcpy(&r86, &cshl_v, sizeof r86); }
  memcpy(&r87, &r86, 64);
  r88 = &r87;
  memcpy(&r89, r88, 64);
  memcpy(&r90, &r89, 64);
  r91 = f145;
  { t39 cshl_v = r91(r90); memcpy(&r92, &cshl_v, sizeof r92); }
  memcpy(&r93, &r92, 64);
  r94 = &r93;
  for (;;) { L1:;
    r95 = f149;
    { t28 cshl_v = r95(r94); memcpy(&r96, &cshl_v, sizeof r96); }
    r97 = f81;
    r98 = r97(r96);
    if (r98) {
    } else {
      r99 = f83;
      r100 = r99(r96);
      memcpy(&r101, r11, 8);
      memcpy(&r102, &r101, 8);
      r103 = f23;
      r104 = r103(r100);
      memcpy(&r105, &r104, 8);
      r106 = &r105;
      memset(&r107, 0, 8);
      r108 = f23;
      r109 = r108(r107);
      memcpy(&r110, &r109, 8);
      r111 = &r110;
      memset(&r112, 0, 8);
      r113 = f23;
      r114 = r113(r112);
      memcpy(&r115, &r114, 8);
      r116 = &r115;
      memset(&r117, 0, 8);
      memcpy(&r118, &r117, 8);
      r119 = &r118;
      r120 = (t34)r119;
      memcpy(r120, &r115, 8);
      r121 = f152;
      { t45 cshl_v = r121(r118); memcpy(&r122, &cshl_v, sizeof r122); }
      memcpy(&r123, &r122, 8);
      r124 = &r123;
      r125 = (t34)r124;
      memcpy(&r126, r106, 8);
      memcpy(&r127, &r126, 8);
      memcpy(r125, &r127, 8);
      memcpy(&r128, r124, 8);
      memcpy(&r129, &r128, 8);
      r130 = f152;
      { t45 cshl_v = r130(r129); memcpy(&r131, &cshl_v, sizeof r131); }
      r132 = f153;
      { t9 cshl_v = r132(r102, r131); memcpy(&r133, &cshl_v, sizeof r133); }
      goto L1;
    }
  break; }
  memcpy(&r134, r28, 32);
  memcpy(&r135, &r134, 32);
  r136 = f157;
  { t24 cshl_v = r136(r135); memcpy(&r137, &cshl_v, sizeof r137); }
  memcpy(&r138, r88, 64);
  memcpy(&r139, &r138, 64);
  r140 = f158;
  { t39 cshl_v = r140(r139); memcpy(&r141, &cshl_v, sizeof r141); }
  memset(&r142, 0, 4);
  return r142;
}

static t1 f3(void) {
  t1 r0;
  r0 = (stdout);
  return r0;
}

static t3 f4(t1 a0) {
  t1 r0;
  t3 r1;
  t49 r2;
  t3 r3;
  t3 r4;
  t14 r5;
  t5 r6;
  t50 r7;
  t51 r8;
  t12 r9;
  t52 r10;
  unsigned long long r11;
  t52 r12;
  t53 r13;
  t3 r14;
  t3 r15;
  r0 = a0;
  memset(&r1, 0, 16);
  r2 = f5;
  { t3 cshl_v = r2(r1); memcpy(&r3, &cshl_v, sizeof r3); }
  memcpy(&r4, &r3, 16);
  r5 = &r4;
  r6 = (t5)r5;
  r7 = (t50)r6;
  r8 = f6;
  { t12 cshl_v = r8(); memcpy(&r9, &cshl_v, sizeof r9); }
  memcpy(r7, &r9, 8);
  r10 = (t52)r5;
  memcpy(&r11, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r12 = r10 + r11;
  r13 = (t53)r12;
  memcpy(r13, &r0, 8);
  memcpy(&r14, r5, 16);
  memcpy(&r15, &r14, 16);
  return r15;
}

static t3 f5(t3 a0) {
  t3 r0;
  { t3 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  return r0;
}

static t12 f6(void) {
  t12 r0;
  t12 r1;
  r0 = f7;
  memcpy(&r1, &r0, 8);
  return r1;
}

static t9 f7(t5 a0, t6 a1, _Bool a2) {
  t5 r0;
  t6 r1;
  _Bool r2;
  t54 r3;
  t14 r4;
  t52 r5;
  unsigned long long r6;
  t52 r7;
  t53 r8;
  t1 r9;
  t1 r10;
  t55 r11;
  t1 r12;
  int r13;
  t56 r14;
  _Bool r15;
  t57 r16;
  t10 r17;
  t58 r18;
  t9 r19;
  t9 r20;
  t59 r21;
  t9 r22;
  t9 r23;
  t52 r24;
  unsigned long long r25;
  t52 r26;
  t53 r27;
  t1 r28;
  t1 r29;
  t63 r30;
  t60 r31;
  t65 r32;
  t64 r33;
  t66 r34;
  _Bool r35;
  t67 r36;
  t10 r37;
  t58 r38;
  t9 r39;
  t9 r40;
  t59 r41;
  t9 r42;
  r0 = a0;
  { t6 cshl_v = a1; memcpy(&r1, &cshl_v, sizeof r1); }
  r2 = a2;
  r3 = f8;
  r4 = r3(r0);
  if (r2) {
    r5 = (t52)r4;
    memcpy(&r6, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
    r7 = r5 + r6;
    r8 = (t53)r7;
    memcpy(&r9, r8, 8);
    memcpy(&r10, &r9, 8);
    r11 = f9;
    r12 = r11(r10);
    r13 = (fflush(r12));
    r14 = f10;
    r15 = r14(r13);
    if (r15) {
      r16 = f11;
      { t10 cshl_v = r16(); memcpy(&r17, &cshl_v, sizeof r17); }
      r18 = f12;
      { t9 cshl_v = r18(r17); memcpy(&r19, &cshl_v, sizeof r19); }
      memcpy(&r20, &r19, 16);
    } else {
      r21 = f13;
      { t9 cshl_v = r21(); memcpy(&r22, &cshl_v, sizeof r22); }
      memcpy(&r20, &r22, 16);
    }
    memcpy(&r23, &r20, 16);
  } else {
    r24 = (t52)r4;
    memcpy(&r25, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
    r26 = r24 + r25;
    r27 = (t53)r26;
    memcpy(&r28, r27, 8);
    memcpy(&r29, &r28, 8);
    r30 = f15;
    { t60 cshl_v = r30(r1); memcpy(&r31, &cshl_v, sizeof r31); }
    r32 = f19;
    { t64 cshl_v = r32(r29, r31); memcpy(&r33, &cshl_v, sizeof r33); }
    r34 = f27;
    r35 = r34(r33);
    if (r35) {
      r36 = f28;
      { t10 cshl_v = r36(r33); memcpy(&r37, &cshl_v, sizeof r37); }
      r38 = f12;
      { t9 cshl_v = r38(r37); memcpy(&r39, &cshl_v, sizeof r39); }
      memcpy(&r40, &r39, 16);
    } else {
      r41 = f13;
      { t9 cshl_v = r41(); memcpy(&r42, &cshl_v, sizeof r42); }
      memcpy(&r40, &r42, 16);
    }
    memcpy(&r23, &r40, 16);
  }
  return r23;
}

static t14 f8(t5 a0) {
  t5 r0;
  t14 r1;
  r0 = a0;
  r1 = (t14)r0;
  return r1;
}

static t1 f9(t1 a0) {
  t1 r0;
  r0 = a0;
  return r0;
}

static _Bool f10(int a0) {
  int r0;
  int r1;
  _Bool r2;
  r0 = a0;
  memset(&r1, 0, 4);
  r2 = r0 != r1;
  return r2;
}

static t10 f11(void) {
  t10 r0;
  memcpy(&r0, "\x01\x00\x00\x00\x00\x00\x00\x00", 8);
  return r0;
}

static t9 f12(t10 a0) {
  t10 r0;
  t9 r1;
  t9 r2;
  t68 r3;
  t52 r4;
  unsigned char r5;
  t52 r6;
  unsigned long long r7;
  t52 r8;
  t69 r9;
  t71 r10;
  t10 r11;
  t72 r12;
  t71 r13;
  t70 r14;
  t70 r15;
  t9 r16;
  t9 r17;
  { t10 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  memset(&r1, 0, 16);
  memcpy(&r2, &r1, 16);
  r3 = &r2;
  r4 = (t52)r3;
  memcpy(&r5, "\x01", 1);
  memcpy(r4, &r5, 1);
  r6 = (t52)r3;
  memcpy(&r7, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r8 = r6 + r7;
  r9 = (t69)r8;
  r10 = (t71)r9;
  memcpy(&r11, &r0, 8);
  r12 = &r11;
  r13 = (t71)r12;
  memcpy(&r14, r13, 8);
  memcpy(&r15, &r14, 8);
  memcpy(r10, &r15, 8);
  memcpy(&r16, r3, 16);
  memcpy(&r17, &r16, 16);
  return r17;
}

static t9 f13(void) {
  t9 r0;
  t9 r1;
  t68 r2;
  t52 r3;
  unsigned char r4;
  t52 r5;
  unsigned long long r6;
  t52 r7;
  t69 r8;
  t62 r9;
  unsigned long long r10;
  t73 r11;
  t62 r12;
  t61 r13;
  t61 r14;
  t9 r15;
  t9 r16;
  memset(&r0, 0, 16);
  memcpy(&r1, &r0, 16);
  r2 = &r1;
  r3 = (t52)r2;
  memset(&r4, 0, 1);
  memcpy(r3, &r4, 1);
  r5 = (t52)r2;
  memcpy(&r6, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r7 = r5 + r6;
  r8 = (t69)r7;
  r9 = (t62)r8;
  memset(&r10, 0, 8);
  r11 = (t73)r10;
  r12 = (t62)r11;
  ;
  ;
  ;
  memcpy(&r15, r2, 16);
  memcpy(&r16, &r15, 16);
  return r16;
}

static void f14(void) {
  return;
}

static t60 f15(t6 a0) {
  t6 r0;
  t6 r1;
  t74 r2;
  t77 r3;
  t76 r4;
  t79 r5;
  t78 r6;
  t60 r7;
  t60 r8;
  { t6 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  memcpy(&r1, &r0, 16);
  r2 = &r1;
  r3 = f17;
  r4 = r3(r2);
  r5 = f18;
  r6 = r5(r4);
  memcpy(&r7, r6, 16);
  memcpy(&r8, &r7, 16);
  return r8;
}

static void f16(void) {
  return;
}

static t76 f17(t74 a0) {
  t74 r0;
  t76 r1;
  r0 = a0;
  r1 = (t76)r0;
  return r1;
}

static t78 f18(t76 a0) {
  t76 r0;
  t78 r1;
  r0 = a0;
  r1 = (t78)r0;
  return r1;
}

static t64 f19(t1 a0, t60 a1) {
  t1 r0;
  t60 r1;
  t80 r2;
  unsigned long long r3;
  t78 r4;
  t34 r5;
  unsigned long long r6;
  t81 r7;
  _Bool r8;
  t82 r9;
  t64 r10;
  t64 r11;
  t57 r12;
  t10 r13;
  t83 r14;
  t64 r15;
  r0 = a0;
  { t60 cshl_v = a1; memcpy(&r1, &cshl_v, sizeof r1); }
  r2 = f20;
  r3 = r2(r0, r1);
  r4 = &r1;
  r5 = (t34)r4;
  memcpy(&r6, r5, 8);
  r7 = f24;
  r8 = r7(r3, r6);
  if (r8) {
    r9 = f25;
    { t64 cshl_v = r9(r3); memcpy(&r10, &cshl_v, sizeof r10); }
    memcpy(&r11, &r10, 16);
  } else {
    r12 = f11;
    { t10 cshl_v = r12(); memcpy(&r13, &cshl_v, sizeof r13); }
    r14 = f26;
    { t64 cshl_v = r14(r13); memcpy(&r15, &cshl_v, sizeof r15); }
    memcpy(&r11, &r15, 16);
  }
  return r11;
}

static unsigned long long f20(t1 a0, t60 a1) {
  t1 r0;
  t60 r1;
  t78 r2;
  t52 r3;
  unsigned long long r4;
  t52 r5;
  t84 r6;
  t62 r7;
  t85 r8;
  t52 r9;
  t20 r10;
  unsigned long long r11;
  t78 r12;
  t34 r13;
  unsigned long long r14;
  t33 r15;
  unsigned long long r16;
  unsigned long long r17;
  r0 = a0;
  { t60 cshl_v = a1; memcpy(&r1, &cshl_v, sizeof r1); }
  r2 = &r1;
  r3 = (t52)r2;
  memcpy(&r4, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r5 = r3 + r4;
  r6 = (t84)r5;
  memcpy(&r7, r6, 8);
  r8 = f21;
  r9 = r8(r7);
  r10 = f22;
  r11 = r10();
  r12 = &r1;
  r13 = (t34)r12;
  memcpy(&r14, r13, 8);
  r15 = f23;
  r16 = r15(r14);
  r17 = (fwrite(r9, r11, r16, r0));
  return r17;
}

static t52 f21(t62 a0) {
  t62 r0;
  t52 r1;
  r0 = a0;
  r1 = (t52)r0;
  return r1;
}

static unsigned long long f22(void) {
  unsigned long long r0;
  memcpy(&r0, "\x01\x00\x00\x00\x00\x00\x00\x00", 8);
  return r0;
}

static unsigned long long f23(unsigned long long a0) {
  unsigned long long r0;
  r0 = a0;
  return r0;
}

static _Bool f24(unsigned long long a0, unsigned long long a1) {
  unsigned long long r0;
  unsigned long long r1;
  _Bool r2;
  r0 = a0;
  r1 = a1;
  r2 = r0 == r1;
  return r2;
}

static t64 f25(unsigned long long a0) {
  unsigned long long r0;
  t64 r1;
  t64 r2;
  t86 r3;
  t52 r4;
  unsigned char r5;
  t52 r6;
  unsigned long long r7;
  t52 r8;
  t87 r9;
  t71 r10;
  unsigned long long r11;
  t34 r12;
  t71 r13;
  t70 r14;
  t70 r15;
  t64 r16;
  t64 r17;
  r0 = a0;
  memset(&r1, 0, 16);
  memcpy(&r2, &r1, 16);
  r3 = &r2;
  r4 = (t52)r3;
  memset(&r5, 0, 1);
  memcpy(r4, &r5, 1);
  r6 = (t52)r3;
  memcpy(&r7, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r8 = r6 + r7;
  r9 = (t87)r8;
  r10 = (t71)r9;
  memcpy(&r11, &r0, 8);
  r12 = &r11;
  r13 = (t71)r12;
  memcpy(&r14, r13, 8);
  memcpy(&r15, &r14, 8);
  memcpy(r10, &r15, 8);
  memcpy(&r16, r3, 16);
  memcpy(&r17, &r16, 16);
  return r17;
}

static t64 f26(t10 a0) {
  t10 r0;
  t64 r1;
  t64 r2;
  t86 r3;
  t52 r4;
  unsigned char r5;
  t52 r6;
  unsigned long long r7;
  t52 r8;
  t87 r9;
  t71 r10;
  t10 r11;
  t72 r12;
  t71 r13;
  t70 r14;
  t70 r15;
  t64 r16;
  t64 r17;
  { t10 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  memset(&r1, 0, 16);
  memcpy(&r2, &r1, 16);
  r3 = &r2;
  r4 = (t52)r3;
  memcpy(&r5, "\x01", 1);
  memcpy(r4, &r5, 1);
  r6 = (t52)r3;
  memcpy(&r7, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r8 = r6 + r7;
  r9 = (t87)r8;
  r10 = (t71)r9;
  memcpy(&r11, &r0, 8);
  r12 = &r11;
  r13 = (t71)r12;
  memcpy(&r14, r13, 8);
  memcpy(&r15, &r14, 8);
  memcpy(r10, &r15, 8);
  memcpy(&r16, r3, 16);
  memcpy(&r17, &r16, 16);
  return r17;
}

static _Bool f27(t64 a0) {
  t64 r0;
  t86 r1;
  t52 r2;
  unsigned char r3;
  unsigned char r4;
  _Bool r5;
  { t64 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = &r0;
  r2 = (t52)r1;
  memcpy(&r3, "\x01", 1);
  memcpy(&r4, r2, 1);
  r5 = r4 == r3;
  return r5;
}

static t10 f28(t64 a0) {
  t64 r0;
  t86 r1;
  t52 r2;
  unsigned long long r3;
  t52 r4;
  t87 r5;
  t29 r6;
  t29 r7;
  t87 r8;
  t72 r9;
  t10 r10;
  t10 r11;
  { t64 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = &r0;
  r2 = (t52)r1;
  memcpy(&r3, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r4 = r2 + r3;
  r5 = (t87)r4;
  memcpy(&r6, r5, 8);
  memcpy(&r7, &r6, 8);
  r8 = &r7;
  r9 = (t72)r8;
  memcpy(&r10, r9, 8);
  memcpy(&r11, &r10, 8);
  return r11;
}

static t15 f29(t14 a0) {
  t14 r0;
  t15 r1;
  t17 r2;
  t15 r3;
  t15 r4;
  t18 r5;
  t88 r6;
  t5 r7;
  t89 r8;
  t5 r9;
  t15 r10;
  t15 r11;
  t17 r12;
  t15 r13;
  r0 = a0;
  memset(&r1, 0, 8);
  r2 = f31;
  { t15 cshl_v = r2(r1); memcpy(&r3, &cshl_v, sizeof r3); }
  memcpy(&r4, &r3, 8);
  r5 = &r4;
  r6 = (t88)r5;
  r7 = (t5)r0;
  r8 = f32;
  r9 = r8(r7);
  memcpy(r6, &r9, 8);
  memcpy(&r10, r5, 8);
  memcpy(&r11, &r10, 8);
  r12 = f31;
  { t15 cshl_v = r12(r11); memcpy(&r13, &cshl_v, sizeof r13); }
  return r13;
}

static void f30(void) {
  return;
}

static t15 f31(t15 a0) {
  t15 r0;
  { t15 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  return r0;
}

static t5 f32(t5 a0) {
  t5 r0;
  r0 = a0;
  return r0;
}

static t9 f33(t15 a0) {
  t15 r0;
  t18 r1;
  t88 r2;
  t5 r3;
  t50 r4;
  t18 r5;
  t88 r6;
  t90 r7;
  t6 r8;
  _Bool r9;
  t5 r10;
  t9 r11;
  t12 r12;
  { t15 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = &r0;
  r2 = (t88)r1;
  memcpy(&r3, r2, 8);
  r4 = (t50)r3;
  r5 = &r0;
  r6 = (t88)r5;
  r7 = f34;
  { t6 cshl_v = r7(); memcpy(&r8, &cshl_v, sizeof r8); }
  memset(&r9, 0, 1);
  memcpy(&r10, r6, 8);
  memcpy(&r12, r4, 8);
  { t9 cshl_v = r12(r10, r8, r9); memcpy(&r11, &cshl_v, sizeof r11); }
  return r11;
}

static t6 f34(void) {
  t92 r0;
  t93 r1;
  t92 r2;
  t94 r3;
  t60 r4;
  t95 r5;
  t6 r6;
  memcpy(&r0, cshl_rom + 112, sizeof r0);
  r1 = f39;
  r2 = r1(r0);
  r3 = f40;
  { t60 cshl_v = r3(r2); memcpy(&r4, &cshl_v, sizeof r4); }
  r5 = f43;
  { t6 cshl_v = r5(r4); memcpy(&r6, &cshl_v, sizeof r6); }
  return r6;
}

static void f35(void) {
  return;
}

static void f36(void) {
  return;
}

static void f37(void) {
  return;
}

static void f38(void) {
  return;
}

static t92 f39(t92 a0) {
  t92 r0;
  r0 = a0;
  return r0;
}

static t60 f40(t92 a0) {
  t92 r0;
  t60 r1;
  t96 r2;
  t60 r3;
  t60 r4;
  t78 r5;
  t52 r6;
  unsigned long long r7;
  t52 r8;
  t84 r9;
  t62 r10;
  t34 r11;
  unsigned long long r12;
  t60 r13;
  t60 r14;
  r0 = a0;
  memset(&r1, 0, 16);
  r2 = f41;
  { t60 cshl_v = r2(r1); memcpy(&r3, &cshl_v, sizeof r3); }
  memcpy(&r4, &r3, 16);
  r5 = &r4;
  r6 = (t52)r5;
  memcpy(&r7, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r8 = r6 + r7;
  r9 = (t84)r8;
  r10 = (t62)r0;
  memcpy(r9, &r10, 8);
  r11 = (t34)r5;
  memcpy(&r12, "\x09\x00\x00\x00\x00\x00\x00\x00", 8);
  memcpy(r11, &r12, 8);
  memcpy(&r13, r5, 16);
  memcpy(&r14, &r13, 16);
  return r14;
}

static t60 f41(t60 a0) {
  t60 r0;
  { t60 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  return r0;
}

static void f42(void) {
  return;
}

static t6 f43(t60 a0) {
  t60 r0;
  t60 r1;
  t78 r2;
  t97 r3;
  t76 r4;
  t98 r5;
  t74 r6;
  t6 r7;
  t6 r8;
  { t60 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  memcpy(&r1, &r0, 16);
  r2 = &r1;
  r3 = f44;
  r4 = r3(r2);
  r5 = f45;
  r6 = r5(r4);
  memcpy(&r7, r6, 16);
  memcpy(&r8, &r7, 16);
  return r8;
}

static t76 f44(t78 a0) {
  t78 r0;
  t76 r1;
  r0 = a0;
  r1 = (t76)r0;
  return r1;
}

static t74 f45(t76 a0) {
  t76 r0;
  t74 r1;
  r0 = a0;
  r1 = (t74)r0;
  return r1;
}

static unsigned long long f46(void) {
  unsigned long long r0;
  memcpy(&r0, "\x05\x00\x00\x00\x00\x00\x00\x00", 8);
  return r0;
}

static t21 f47(unsigned long long a0, unsigned long long a1) {
  unsigned long long r0;
  unsigned long long r1;
  unsigned long long r2;
  t33 r3;
  unsigned long long r4;
  unsigned long long r5;
  t34 r6;
  unsigned long long r7;
  t33 r8;
  unsigned long long r9;
  unsigned long long r10;
  t34 r11;
  unsigned long long r12;
  t33 r13;
  unsigned long long r14;
  unsigned long long r15;
  t34 r16;
  unsigned long long r17;
  t33 r18;
  unsigned long long r19;
  unsigned long long r20;
  t34 r21;
  t21 r22;
  t21 r23;
  t23 r24;
  t34 r25;
  t23 r26;
  t52 r27;
  unsigned long long r28;
  t52 r29;
  t34 r30;
  t99 r31;
  t21 r32;
  t21 r33;
  t23 r34;
  t34 r35;
  t33 r36;
  unsigned long long r37;
  t52 r38;
  unsigned long long r39;
  t52 r40;
  t34 r41;
  t33 r42;
  unsigned long long r43;
  t21 r44;
  t21 r45;
  t99 r46;
  t21 r47;
  r0 = a0;
  r1 = a1;
  memset(&r2, 0, 8);
  r3 = f23;
  r4 = r3(r2);
  memcpy(&r5, &r4, 8);
  r6 = &r5;
  memset(&r7, 0, 8);
  r8 = f23;
  r9 = r8(r7);
  memcpy(&r10, &r9, 8);
  r11 = &r10;
  memset(&r12, 0, 8);
  r13 = f23;
  r14 = r13(r12);
  memcpy(&r15, &r14, 8);
  r16 = &r15;
  memset(&r17, 0, 8);
  r18 = f23;
  r19 = r18(r17);
  memcpy(&r20, &r19, 8);
  r21 = &r20;
  memset(&r22, 0, 16);
  memcpy(&r23, &r22, 16);
  r24 = &r23;
  r25 = (t34)r24;
  memcpy(r25, &r15, 8);
  r26 = &r23;
  r27 = (t52)r26;
  memcpy(&r28, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r29 = r27 + r28;
  r30 = (t34)r29;
  memcpy(r30, &r20, 8);
  r31 = f51;
  { t21 cshl_v = r31(r23); memcpy(&r32, &cshl_v, sizeof r32); }
  memcpy(&r33, &r32, 16);
  r34 = &r33;
  r35 = (t34)r34;
  r36 = f23;
  r37 = r36(r0);
  memcpy(r35, &r37, 8);
  r38 = (t52)r34;
  memcpy(&r39, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r40 = r38 + r39;
  r41 = (t34)r40;
  r42 = f23;
  r43 = r42(r1);
  memcpy(r41, &r43, 8);
  memcpy(&r44, r34, 16);
  memcpy(&r45, &r44, 16);
  r46 = f51;
  { t21 cshl_v = r46(r45); memcpy(&r47, &cshl_v, sizeof r47); }
  return r47;
}

static void f48(void) {
  return;
}

static void f49(void) {
  return;
}

static void f50(void) {
  return;
}

static t21 f51(t21 a0) {
  t21 r0;
  { t21 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  return r0;
}

static t24 f52(t23 a0) {
  t23 r0;
  t101 r1;
  t100 r2;
  t23 r3;
  t102 r4;
  t23 r5;
  t23 r6;
  t103 r7;
  unsigned long long r8;
  t33 r9;
  unsigned long long r10;
  unsigned long long r11;
  t34 r12;
  unsigned long long r13;
  t33 r14;
  unsigned long long r15;
  unsigned long long r16;
  t34 r17;
  t21 r18;
  t21 r19;
  t23 r20;
  t34 r21;
  t23 r22;
  t52 r23;
  unsigned long long r24;
  t52 r25;
  t34 r26;
  t99 r27;
  t21 r28;
  t21 r29;
  t23 r30;
  _Bool r31;
  t104 r32;
  _Bool r33;
  t104 r34;
  _Bool r35;
  _Bool r36;
  t105 r37;
  t100 r38;
  t106 r39;
  t100 r40;
  t100 r41;
  t107 r42;
  t23 r43;
  t102 r44;
  t23 r45;
  t23 r46;
  t103 r47;
  unsigned long long r48;
  t33 r49;
  unsigned long long r50;
  unsigned long long r51;
  t34 r52;
  unsigned long long r53;
  t33 r54;
  unsigned long long r55;
  unsigned long long r56;
  t34 r57;
  t21 r58;
  t21 r59;
  t23 r60;
  t34 r61;
  t23 r62;
  t52 r63;
  unsigned long long r64;
  t52 r65;
  t34 r66;
  t99 r67;
  t21 r68;
  t21 r69;
  t23 r70;
  _Bool r71;
  t104 r72;
  _Bool r73;
  t104 r74;
  _Bool r75;
  _Bool r76;
  t105 r77;
  t100 r78;
  t106 r79;
  t100 r80;
  t100 r81;
  t107 r82;
  t24 r83;
  t24 r84;
  t27 r85;
  t103 r86;
  t27 r87;
  t52 r88;
  unsigned long long r89;
  t52 r90;
  t23 r91;
  t27 r92;
  t52 r93;
  unsigned long long r94;
  t52 r95;
  t105 r96;
  t27 r97;
  t52 r98;
  unsigned long long r99;
  t52 r100;
  t107 r101;
  t26 r102;
  t24 r103;
  t24 r104;
  t27 r105;
  t103 r106;
  t52 r107;
  unsigned long long r108;
  t52 r109;
  t107 r110;
  t24 r111;
  t24 r112;
  r0 = a0;
  r1 = f53;
  { t100 cshl_v = r1(); memcpy(&r2, &cshl_v, sizeof r2); }
  memset(&r3, 0, 8);
  r4 = f61;
  r5 = r4(r3);
  memcpy(&r6, &r5, 8);
  r7 = &r6;
  memset(&r8, 0, 8);
  r9 = f23;
  r10 = r9(r8);
  memcpy(&r11, &r10, 8);
  r12 = &r11;
  memset(&r13, 0, 8);
  r14 = f23;
  r15 = r14(r13);
  memcpy(&r16, &r15, 8);
  r17 = &r16;
  memset(&r18, 0, 16);
  memcpy(&r19, &r18, 16);
  r20 = &r19;
  r21 = (t34)r20;
  memcpy(r21, &r11, 8);
  r22 = &r19;
  r23 = (t52)r22;
  memcpy(&r24, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r25 = r23 + r24;
  r26 = (t34)r25;
  memcpy(r26, &r16, 8);
  r27 = f51;
  { t21 cshl_v = r27(r19); memcpy(&r28, &cshl_v, sizeof r28); }
  memcpy(&r29, &r28, 16);
  r30 = &r29;
  memset(&r31, 0, 1);
  r32 = f62;
  r33 = r32(r31);
  r34 = f62;
  r35 = r34(r33);
  memcpy(&r36, &r35, 1);
  r37 = &r36;
  r39 = f63;
  { t100 cshl_v = r39(r38); memcpy(&r40, &cshl_v, sizeof r40); }
  ;
  r42 = &r41;
  memset(&r43, 0, 8);
  r44 = f61;
  r45 = r44(r43);
  memcpy(&r46, &r45, 8);
  r47 = &r46;
  memset(&r48, 0, 8);
  r49 = f23;
  r50 = r49(r48);
  memcpy(&r51, &r50, 8);
  r52 = &r51;
  memset(&r53, 0, 8);
  r54 = f23;
  r55 = r54(r53);
  memcpy(&r56, &r55, 8);
  r57 = &r56;
  memset(&r58, 0, 16);
  memcpy(&r59, &r58, 16);
  r60 = &r59;
  r61 = (t34)r60;
  memcpy(r61, &r51, 8);
  r62 = &r59;
  r63 = (t52)r62;
  memcpy(&r64, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r65 = r63 + r64;
  r66 = (t34)r65;
  memcpy(r66, &r56, 8);
  r67 = f51;
  { t21 cshl_v = r67(r59); memcpy(&r68, &cshl_v, sizeof r68); }
  memcpy(&r69, &r68, 16);
  r70 = &r69;
  memset(&r71, 0, 1);
  r72 = f62;
  r73 = r72(r71);
  r74 = f62;
  r75 = r74(r73);
  memcpy(&r76, &r75, 1);
  r77 = &r76;
  r79 = f63;
  { t100 cshl_v = r79(r78); memcpy(&r80, &cshl_v, sizeof r80); }
  ;
  r82 = &r81;
  memset(&r83, 0, 32);
  memcpy(&r84, &r83, 32);
  r85 = &r84;
  r86 = (t103)r85;
  memcpy(r86, &r46, 8);
  r87 = &r84;
  r88 = (t52)r87;
  memcpy(&r89, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r90 = r88 + r89;
  r91 = (t23)r90;
  memcpy(r91, &r69, 16);
  r92 = &r84;
  r93 = (t52)r92;
  memcpy(&r94, "\x18\x00\x00\x00\x00\x00\x00\x00", 8);
  r95 = r93 + r94;
  r96 = (t105)r95;
  memcpy(r96, &r76, 1);
  r97 = &r84;
  r98 = (t52)r97;
  memcpy(&r99, "\x19\x00\x00\x00\x00\x00\x00\x00", 8);
  r100 = r98 + r99;
  r101 = (t107)r100;
  ;
  r102 = f65;
  { t24 cshl_v = r102(r84); memcpy(&r103, &cshl_v, sizeof r103); }
  memcpy(&r104, &r103, 32);
  r105 = &r104;
  r106 = (t103)r105;
  memcpy(r106, &r0, 8);
  r107 = (t52)r105;
  memcpy(&r108, "\x19\x00\x00\x00\x00\x00\x00\x00", 8);
  r109 = r107 + r108;
  r110 = (t107)r109;
  ;
  memcpy(&r111, r105, 32);
  memcpy(&r112, &r111, 32);
  return r112;
}

static t100 f53(void) {
  t100 r0;
  return r0;
}

static void f54(void) {
  return;
}

static t21 f55(t100 a0, unsigned long long a1) {
  t100 r0;
  unsigned long long r1;
  t108 r2;
  t21 r3;
  { t100 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = a1;
  r2 = f56;
  { t21 cshl_v = r2(r1); memcpy(&r3, &cshl_v, sizeof r3); }
  return r3;
}

static t21 f56(unsigned long long a0) {
  unsigned long long r0;
  unsigned long long r1;
  t22 r2;
  t21 r3;
  r0 = a0;
  memset(&r1, 0, 8);
  r2 = f47;
  { t21 cshl_v = r2(r1, r0); memcpy(&r3, &cshl_v, sizeof r3); }
  return r3;
}

static void f57(void) {
  return;
}

static void f58(void) {
  return;
}

static void f59(void) {
  return;
}

static void f60(void) {
  return;
}

static t23 f61(t23 a0) {
  t23 r0;
  r0 = a0;
  return r0;
}

static _Bool f62(_Bool a0) {
  _Bool r0;
  r0 = a0;
  return r0;
}

static t100 f63(t100 a0) {
  t100 r0;
  { t100 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  return r0;
}

static void f64(void) {
  return;
}

static t24 f65(t24 a0) {
  t24 r0;
  { t24 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  return r0;
}

static void f66(void) {
  return;
}

static void f67(void) {
  return;
}

static void f68(void) {
  return;
}

static t28 f69(t27 a0) {
  t27 r0;
  t109 r1;
  t110 r2;
  t28 r3;
  t111 r4;
  t28 r5;
  t28 r6;
  t112 r7;
  _Bool r8;
  t104 r9;
  _Bool r10;
  _Bool r11;
  t105 r12;
  t52 r13;
  unsigned long long r14;
  t52 r15;
  t105 r16;
  _Bool r17;
  _Bool r18;
  _Bool r19;
  t113 r20;
  _Bool r21;
  t103 r22;
  t23 r23;
  t114 r24;
  t28 r25;
  t31 r26;
  _Bool r27;
  _Bool r28;
  t52 r29;
  unsigned long long r30;
  t52 r31;
  t105 r32;
  _Bool r33;
  t52 r34;
  unsigned long long r35;
  t52 r36;
  t23 r37;
  t52 r38;
  unsigned long long r39;
  t52 r40;
  t107 r41;
  t100 r42;
  t100 r43;
  t103 r44;
  t23 r45;
  t32 r46;
  unsigned long long r47;
  t115 r48;
  t21 r49;
  _Bool r50;
  t109 r51;
  t109 r52;
  t52 r53;
  unsigned long long r54;
  t52 r55;
  t23 r56;
  t114 r57;
  t28 r58;
  t31 r59;
  _Bool r60;
  t52 r61;
  unsigned long long r62;
  t52 r63;
  t105 r64;
  _Bool r65;
  t28 r66;
  t28 r67;
  r0 = a0;
  r2 = f70;
  { t28 cshl_v = r2(r1); memcpy(&r3, &cshl_v, sizeof r3); }
  r4 = f74;
  { t28 cshl_v = r4(r3); memcpy(&r5, &cshl_v, sizeof r5); }
  memcpy(&r6, &r5, 16);
  r7 = &r6;
  for (;;) { L0:;
    memset(&r8, 0, 1);
    r9 = f62;
    r10 = r9(r8);
    memcpy(&r11, &r10, 1);
    r12 = &r11;
    r13 = (t52)r0;
    memcpy(&r14, "\x18\x00\x00\x00\x00\x00\x00\x00", 8);
    r15 = r13 + r14;
    r16 = (t105)r15;
    memcpy(&r17, r16, 1);
    memcpy(&r18, &r17, 1);
    memset(&r19, 0, 1);
    r20 = f77;
    r21 = r20(r18, r19);
    if (r21) {
      r22 = (t103)r0;
      memcpy(&r23, r22, 8);
      r24 = f78;
      { t28 cshl_v = r24(r23); memcpy(&r25, &cshl_v, sizeof r25); }
      r26 = f81;
      r27 = r26(r25);
      if (r27) {
        memcpy(&r28, "\x01", 1);
        memcpy(r12, &r28, 1);
      } else {
        r29 = (t52)r0;
        memcpy(&r30, "\x18\x00\x00\x00\x00\x00\x00\x00", 8);
        r31 = r29 + r30;
        r32 = (t105)r31;
        memcpy(&r33, "\x01", 1);
        memcpy(r32, &r33, 1);
        r34 = (t52)r0;
        memcpy(&r35, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
        r36 = r34 + r35;
        r37 = (t23)r36;
        r38 = (t52)r0;
        memcpy(&r39, "\x19\x00\x00\x00\x00\x00\x00\x00", 8);
        r40 = r38 + r39;
        r41 = (t107)r40;
        ;
        ;
        r44 = (t103)r0;
        memcpy(&r45, r44, 8);
        r46 = f82;
        r47 = r46(r25);
        r48 = f55;
        { t21 cshl_v = r48(r43, r47); memcpy(&r49, &cshl_v, sizeof r49); }
        memcpy(r37, &r49, 16);
      }
    } else {
    }
    memcpy(&r50, r12, 1);
    if (r50) {
      ;
    } else {
      r53 = (t52)r0;
      memcpy(&r54, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
      r55 = r53 + r54;
      r56 = (t23)r55;
      r57 = f78;
      { t28 cshl_v = r57(r56); memcpy(&r58, &cshl_v, sizeof r58); }
      r59 = f81;
      r60 = r59(r58);
      if (r60) {
        r61 = (t52)r0;
        memcpy(&r62, "\x18\x00\x00\x00\x00\x00\x00\x00", 8);
        r63 = r61 + r62;
        r64 = (t105)r63;
        memset(&r65, 0, 1);
        memcpy(r64, &r65, 1);
        goto L0;
      } else {
        memcpy(r7, &r58, 16);
      }
    }
  break; }
  memcpy(&r66, r7, 16);
  memcpy(&r67, &r66, 16);
  return r67;
}

static t28 f70(t109 a0) {
  t109 r0;
  t110 r1;
  t28 r2;
  { t109 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = f71;
  { t28 cshl_v = r1(r0); memcpy(&r2, &cshl_v, sizeof r2); }
  return r2;
}

static t28 f71(t109 a0) {
  t109 r0;
  t110 r1;
  t28 r2;
  { t109 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = f73;
  { t28 cshl_v = r1(r0); memcpy(&r2, &cshl_v, sizeof r2); }
  return r2;
}

static void f72(void) {
  return;
}

static t28 f73(t109 a0) {
  t109 r0;
  t28 r1;
  t28 r2;
  t112 r3;
  t52 r4;
  unsigned char r5;
  t52 r6;
  unsigned long long r7;
  t52 r8;
  t87 r9;
  t62 r10;
  t109 r11;
  t116 r12;
  t62 r13;
  t61 r14;
  t61 r15;
  t28 r16;
  t28 r17;
  { t109 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  memset(&r1, 0, 16);
  memcpy(&r2, &r1, 16);
  r3 = &r2;
  r4 = (t52)r3;
  memset(&r5, 0, 1);
  memcpy(r4, &r5, 1);
  r6 = (t52)r3;
  memcpy(&r7, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r8 = r6 + r7;
  r9 = (t87)r8;
  r10 = (t62)r9;
  ;
  r12 = &r11;
  r13 = (t62)r12;
  ;
  ;
  ;
  memcpy(&r16, r3, 16);
  memcpy(&r17, &r16, 16);
  return r17;
}

static t28 f74(t28 a0) {
  t28 r0;
  t111 r1;
  t28 r2;
  { t28 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = f75;
  { t28 cshl_v = r1(r0); memcpy(&r2, &cshl_v, sizeof r2); }
  return r2;
}

static t28 f75(t28 a0) {
  t28 r0;
  t111 r1;
  t28 r2;
  { t28 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = f76;
  { t28 cshl_v = r1(r0); memcpy(&r2, &cshl_v, sizeof r2); }
  return r2;
}

static t28 f76(t28 a0) {
  t28 r0;
  t118 r1;
  t28 r2;
  t28 r3;
  t112 r4;
  t52 r5;
  t112 r6;
  t52 r7;
  t52 r8;
  unsigned char r9;
  unsigned long long r10;
  t52 r11;
  unsigned char r12;
  unsigned char r13;
  t52 r14;
  unsigned long long r15;
  t52 r16;
  t87 r17;
  t112 r18;
  t52 r19;
  unsigned long long r20;
  t52 r21;
  t87 r22;
  t29 r23;
  t29 r24;
  t87 r25;
  t29 r26;
  t29 r27;
  t28 r28;
  t28 r29;
  { t28 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  memcpy(&r1, cshl_rom + 224, sizeof r1);
  memset(&r2, 0, 16);
  memcpy(&r3, &r2, 16);
  r4 = &r3;
  r5 = (t52)r4;
  r6 = &r0;
  r7 = (t52)r6;
  r8 = (t52)r1;
  memcpy(&r9, r7, 1);
  r10 = (unsigned long long)r9;
  r11 = r8 + r10;
  memcpy(&r12, r11, 1);
  memcpy(&r13, &r12, 1);
  memcpy(r5, &r13, 1);
  r14 = (t52)r4;
  memcpy(&r15, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r16 = r14 + r15;
  r17 = (t87)r16;
  r18 = &r0;
  r19 = (t52)r18;
  memcpy(&r20, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r21 = r19 + r20;
  r22 = (t87)r21;
  memcpy(&r23, r22, 8);
  memcpy(&r24, &r23, 8);
  r25 = &r24;
  memcpy(&r26, r25, 8);
  memcpy(&r27, &r26, 8);
  memcpy(r17, &r27, 8);
  memcpy(&r28, r4, 16);
  memcpy(&r29, &r28, 16);
  return r29;
}

static _Bool f77(_Bool a0, _Bool a1) {
  _Bool r0;
  _Bool r1;
  _Bool r2;
  r0 = a0;
  r1 = a1;
  r2 = r0 == r1;
  return r2;
}

static t28 f78(t23 a0) {
  t23 r0;
  t34 r1;
  t52 r2;
  unsigned long long r3;
  t52 r4;
  t34 r5;
  unsigned long long r6;
  unsigned long long r7;
  _Bool r8;
  t34 r9;
  unsigned long long r10;
  unsigned long long r11;
  t33 r12;
  unsigned long long r13;
  unsigned long long r14;
  unsigned long long r15;
  t119 r16;
  t28 r17;
  t28 r18;
  t109 r19;
  t110 r20;
  t28 r21;
  r0 = a0;
  r1 = (t34)r0;
  r2 = (t52)r0;
  memcpy(&r3, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r4 = r2 + r3;
  r5 = (t34)r4;
  memcpy(&r6, r1, 8);
  memcpy(&r7, r5, 8);
  r8 = r6 < r7;
  if (r8) {
    r9 = (t34)r0;
    memcpy(&r10, r9, 8);
    memcpy(&r11, &r10, 8);
    r12 = f79;
    r13 = r12(r11);
    memcpy(&r14, "\x01\x00\x00\x00\x00\x00\x00\x00", 8);
    r15 = r13 + r14;
    memcpy(r9, &r15, 8);
    r16 = f80;
    { t28 cshl_v = r16(r13); memcpy(&r17, &cshl_v, sizeof r17); }
    memcpy(&r18, &r17, 16);
  } else {
    r20 = f73;
    { t28 cshl_v = r20(r19); memcpy(&r21, &cshl_v, sizeof r21); }
    memcpy(&r18, &r21, 16);
  }
  return r18;
}

static unsigned long long f79(unsigned long long a0) {
  unsigned long long r0;
  r0 = a0;
  return r0;
}

static t28 f80(unsigned long long a0) {
  unsigned long long r0;
  t28 r1;
  t28 r2;
  t112 r3;
  t52 r4;
  unsigned char r5;
  t52 r6;
  unsigned long long r7;
  t52 r8;
  t87 r9;
  t71 r10;
  unsigned long long r11;
  t34 r12;
  t71 r13;
  t70 r14;
  t70 r15;
  t28 r16;
  t28 r17;
  r0 = a0;
  memset(&r1, 0, 16);
  memcpy(&r2, &r1, 16);
  r3 = &r2;
  r4 = (t52)r3;
  memcpy(&r5, "\x01", 1);
  memcpy(r4, &r5, 1);
  r6 = (t52)r3;
  memcpy(&r7, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r8 = r6 + r7;
  r9 = (t87)r8;
  r10 = (t71)r9;
  memcpy(&r11, &r0, 8);
  r12 = &r11;
  r13 = (t71)r12;
  memcpy(&r14, r13, 8);
  memcpy(&r15, &r14, 8);
  memcpy(r10, &r15, 8);
  memcpy(&r16, r3, 16);
  memcpy(&r17, &r16, 16);
  return r17;
}

static _Bool f81(t28 a0) {
  t28 r0;
  t112 r1;
  t52 r2;
  unsigned char r3;
  unsigned char r4;
  _Bool r5;
  { t28 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = &r0;
  r2 = (t52)r1;
  memset(&r3, 0, 1);
  memcpy(&r4, r2, 1);
  r5 = r4 == r3;
  return r5;
}

static unsigned long long f82(t28 a0) {
  t28 r0;
  t112 r1;
  t52 r2;
  unsigned long long r3;
  t52 r4;
  t87 r5;
  t29 r6;
  t29 r7;
  t87 r8;
  t34 r9;
  unsigned long long r10;
  unsigned long long r11;
  { t28 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = &r0;
  r2 = (t52)r1;
  memcpy(&r3, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r4 = r2 + r3;
  r5 = (t87)r4;
  memcpy(&r6, r5, 8);
  memcpy(&r7, &r6, 8);
  r8 = &r7;
  r9 = (t34)r8;
  memcpy(&r10, r9, 8);
  memcpy(&r11, &r10, 8);
  return r11;
}

static unsigned long long f83(t28 a0) {
  t28 r0;
  t32 r1;
  unsigned long long r2;
  { t28 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = f82;
  r2 = r1(r0);
  return r2;
}

static t35 f84(t35 a0) {
  t35 r0;
  { t35 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  return r0;
}

static t9 f85(t15 a0, t35 a1) {
  t15 r0;
  t35 r1;
  t9 r2;
  t120 r3;
  t9 r4;
  t9 r5;
  t68 r6;
  t121 r7;
  _Bool r8;
  t104 r9;
  _Bool r10;
  _Bool r11;
  t105 r12;
  _Bool r13;
  t36 r14;
  t34 r15;
  unsigned long long r16;
  t122 r17;
  t9 r18;
  t120 r19;
  t9 r20;
  t123 r21;
  _Bool r22;
  t124 r23;
  t10 r24;
  t58 r25;
  t9 r26;
  _Bool r27;
  t125 r28;
  t19 r30;
  t9 r31;
  t120 r32;
  t9 r33;
  t123 r34;
  _Bool r35;
  t124 r36;
  t10 r37;
  t58 r38;
  t9 r39;
  _Bool r40;
  t125 r41;
  _Bool r43;
  t59 r44;
  t9 r45;
  t9 r46;
  t9 r47;
  { t15 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  { t35 cshl_v = a1; memcpy(&r1, &cshl_v, sizeof r1); }
  memset(&r2, 0, 16);
  r3 = f88;
  { t9 cshl_v = r3(r2); memcpy(&r4, &cshl_v, sizeof r4); }
  memcpy(&r5, &r4, 16);
  r6 = &r5;
  r7 = f93;
  r8 = r7();
  r9 = f62;
  r10 = r9(r8);
  memcpy(&r11, &r10, 1);
  r12 = &r11;
  memcpy(&r13, r12, 1);
  if (r13) {
  } else {
    r14 = &r1;
    r15 = (t34)r14;
    memcpy(&r16, r15, 8);
    r17 = f98;
    { t9 cshl_v = r17(r16, r0); memcpy(&r18, &cshl_v, sizeof r18); }
    r19 = f88;
    { t9 cshl_v = r19(r18); memcpy(&r20, &cshl_v, sizeof r20); }
    r21 = f115;
    r22 = r21(r20);
    if (r22) {
      r23 = f116;
      { t10 cshl_v = r23(r20); memcpy(&r24, &cshl_v, sizeof r24); }
      r25 = f12;
      { t9 cshl_v = r25(r24); memcpy(&r26, &cshl_v, sizeof r26); }
      memcpy(r6, &r26, 16);
      memcpy(&r27, "\x01", 1);
      memcpy(r12, &r27, 1);
    } else {
    }
    r28 = f118;
    r28(r20);
    r30 = f122;
    { t9 cshl_v = r30(r0); memcpy(&r31, &cshl_v, sizeof r31); }
    r32 = f88;
    { t9 cshl_v = r32(r31); memcpy(&r33, &cshl_v, sizeof r33); }
    r34 = f115;
    r35 = r34(r33);
    if (r35) {
      r36 = f116;
      { t10 cshl_v = r36(r33); memcpy(&r37, &cshl_v, sizeof r37); }
      r38 = f12;
      { t9 cshl_v = r38(r37); memcpy(&r39, &cshl_v, sizeof r39); }
      memcpy(r6, &r39, 16);
      memcpy(&r40, "\x01", 1);
      memcpy(r12, &r40, 1);
    } else {
    }
    r41 = f118;
    r41(r33);
    memcpy(&r43, r12, 1);
    if (r43) {
    } else {
      r44 = f129;
      { t9 cshl_v = r44(); memcpy(&r45, &cshl_v, sizeof r45); }
      memcpy(r6, &r45, 16);
    }
  }
  memcpy(&r46, r6, 16);
  memcpy(&r47, &r46, 16);
  return r47;
}

static void f86(void) {
  return;
}

static void f87(void) {
  return;
}

static t9 f88(t9 a0) {
  t9 r0;
  t120 r1;
  t9 r2;
  { t9 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = f89;
  { t9 cshl_v = r1(r0); memcpy(&r2, &cshl_v, sizeof r2); }
  return r2;
}

static t9 f89(t9 a0) {
  t9 r0;
  t120 r1;
  t9 r2;
  { t9 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = f91;
  { t9 cshl_v = r1(r0); memcpy(&r2, &cshl_v, sizeof r2); }
  return r2;
}

static void f90(void) {
  return;
}

static t9 f91(t9 a0) {
  t9 r0;
  t118 r1;
  t9 r2;
  t9 r3;
  t68 r4;
  t52 r5;
  t68 r6;
  t52 r7;
  t52 r8;
  unsigned char r9;
  unsigned long long r10;
  t52 r11;
  unsigned char r12;
  unsigned char r13;
  t52 r14;
  unsigned long long r15;
  t52 r16;
  t69 r17;
  t68 r18;
  t52 r19;
  unsigned long long r20;
  t52 r21;
  t69 r22;
  t11 r23;
  t11 r24;
  t69 r25;
  t11 r26;
  t11 r27;
  t9 r28;
  t9 r29;
  { t9 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  memcpy(&r1, cshl_rom + 240, sizeof r1);
  memset(&r2, 0, 16);
  memcpy(&r3, &r2, 16);
  r4 = &r3;
  r5 = (t52)r4;
  r6 = &r0;
  r7 = (t52)r6;
  r8 = (t52)r1;
  memcpy(&r9, r7, 1);
  r10 = (unsigned long long)r9;
  r11 = r8 + r10;
  memcpy(&r12, r11, 1);
  memcpy(&r13, &r12, 1);
  memcpy(r5, &r13, 1);
  r14 = (t52)r4;
  memcpy(&r15, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r16 = r14 + r15;
  r17 = (t69)r16;
  r18 = &r0;
  r19 = (t52)r18;
  memcpy(&r20, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r21 = r19 + r20;
  r22 = (t69)r21;
  memcpy(&r23, r22, 8);
  memcpy(&r24, &r23, 8);
  r25 = &r24;
  memcpy(&r26, r25, 8);
  memcpy(&r27, &r26, 8);
  memcpy(r17, &r27, 8);
  memcpy(&r28, r4, 16);
  memcpy(&r29, &r28, 16);
  return r29;
}

static void f92(void) {
  return;
}

static _Bool f93(void) {
  _Bool r0;
  memset(&r0, 0, 1);
  return r0;
}

static void f94(void) {
  return;
}

static void f95(void) {
  return;
}

static void f96(void) {
  return;
}

static void f97(void) {
  return;
}

static t9 f98(unsigned long long a0, t15 a1) {
  unsigned long long r0;
  t15 r1;
  t9 r2;
  t120 r3;
  t9 r4;
  t9 r5;
  t68 r6;
  t121 r7;
  _Bool r8;
  t104 r9;
  _Bool r10;
  _Bool r11;
  t105 r12;
  t126 r13;
  t126 r14;
  t127 r15;
  t128 r16;
  t127 r17;
  t129 r18;
  t60 r19;
  t96 r20;
  t60 r21;
  t60 r22;
  t78 r23;
  _Bool r24;
  t20 r25;
  unsigned long long r26;
  t33 r27;
  unsigned long long r28;
  unsigned long long r29;
  t34 r30;
  _Bool r31;
  t33 r32;
  unsigned long long r33;
  unsigned long long r34;
  t34 r35;
  _Bool r36;
  unsigned long long r37;
  t20 r38;
  unsigned long long r39;
  t22 r40;
  t21 r41;
  t99 r42;
  t21 r43;
  t21 r44;
  t23 r45;
  t114 r46;
  t28 r47;
  t31 r48;
  _Bool r49;
  t32 r50;
  unsigned long long r51;
  unsigned long long r52;
  unsigned long long r53;
  t130 r54;
  _Bool r55;
  unsigned long long r56;
  unsigned long long r57;
  t20 r58;
  unsigned long long r59;
  t81 r60;
  _Bool r61;
  t113 r62;
  _Bool r63;
  unsigned long long r64;
  unsigned long long r65;
  unsigned long long r66;
  t60 r67;
  t60 r68;
  unsigned long long r69;
  unsigned long long r70;
  t131 r71;
  t52 r72;
  t132 r73;
  t133 r74;
  unsigned char r75;
  unsigned long long r76;
  unsigned long long r77;
  unsigned long long r78;
  t134 r79;
  unsigned char r80;
  unsigned char r81;
  unsigned long long r82;
  unsigned long long r83;
  unsigned long long r84;
  _Bool r85;
  t60 r86;
  t60 r87;
  unsigned long long r88;
  unsigned long long r89;
  t20 r90;
  unsigned long long r91;
  t135 r92;
  t60 r93;
  t136 r94;
  t9 r95;
  t120 r96;
  t9 r97;
  t123 r98;
  _Bool r99;
  t124 r100;
  t10 r101;
  t58 r102;
  t9 r103;
  _Bool r104;
  t125 r105;
  _Bool r107;
  _Bool r108;
  t59 r109;
  t9 r110;
  t9 r111;
  t9 r112;
  r0 = a0;
  { t15 cshl_v = a1; memcpy(&r1, &cshl_v, sizeof r1); }
  memset(&r2, 0, 16);
  r3 = f88;
  { t9 cshl_v = r3(r2); memcpy(&r4, &cshl_v, sizeof r4); }
  memcpy(&r5, &r4, 16);
  r6 = &r5;
  r7 = f93;
  r8 = r7();
  r9 = f62;
  r10 = r9(r8);
  memcpy(&r11, &r10, 1);
  r12 = &r11;
  memset(&r13, 0, 20);
  memcpy(&r14, &r13, 20);
  r15 = &r14;
  r16 = f99;
  r17 = r16(r15);
  r18 = f100;
  { t60 cshl_v = r18(r17); memcpy(&r19, &cshl_v, sizeof r19); }
  r20 = f41;
  { t60 cshl_v = r20(r19); memcpy(&r21, &cshl_v, sizeof r21); }
  memcpy(&r22, &r21, 16);
  r23 = &r22;
  memcpy(&r24, r12, 1);
  if (r24) {
  } else {
    r25 = f101;
    r26 = r25();
    r27 = f23;
    r28 = r27(r26);
    memcpy(&r29, &r28, 8);
    r30 = &r29;
    memcpy(&r31, r12, 1);
    if (r31) {
    } else {
      r32 = f23;
      r33 = r32(r0);
      memcpy(&r34, &r33, 8);
      r35 = &r34;
      memcpy(&r36, r12, 1);
      if (r36) {
      } else {
        memset(&r37, 0, 8);
        r38 = f101;
        r39 = r38();
        r40 = f47;
        { t21 cshl_v = r40(r37, r39); memcpy(&r41, &cshl_v, sizeof r41); }
        r42 = f51;
        { t21 cshl_v = r42(r41); memcpy(&r43, &cshl_v, sizeof r43); }
        memcpy(&r44, &r43, 16);
        r45 = &r44;
        for (;;) { L0:;
          r46 = f78;
          { t28 cshl_v = r46(r45); memcpy(&r47, &cshl_v, sizeof r47); }
          r48 = f81;
          r49 = r48(r47);
          if (r49) {
          } else {
            r50 = f83;
            r51 = r50(r47);
            memcpy(&r52, r35, 8);
            memcpy(&r53, &r52, 8);
            r54 = f103;
            r55 = r54(r53);
            memcpy(&r56, r30, 8);
            memcpy(&r57, &r56, 8);
            r58 = f101;
            r59 = r58();
            r60 = f24;
            r61 = r60(r57, r59);
            r62 = f104;
            r63 = r62(r55, r61);
            if (r63) {
              memcpy(&r64, r30, 8);
              memcpy(&r65, "\x01\x00\x00\x00\x00\x00\x00\x00", 8);
              r66 = r64 - r65;
              memcpy(r30, &r66, 8);
              memcpy(&r67, r23, 16);
              memcpy(&r68, &r67, 16);
              memcpy(&r69, r30, 8);
              memcpy(&r70, &r69, 8);
              r71 = f105;
              r72 = r71(r68, r70);
              memcpy(&r73, "\x30", 1);
              r74 = f106;
              r75 = r74(r73);
              memcpy(&r76, r35, 8);
              memcpy(&r77, "\x0a\x00\x00\x00\x00\x00\x00\x00", 8);
              r78 = r76 % r77;
              r79 = f107;
              r80 = r79(r78);
              r81 = r75 + r80;
              memcpy(r72, &r81, 1);
              memcpy(&r82, r35, 8);
              memcpy(&r83, "\x0a\x00\x00\x00\x00\x00\x00\x00", 8);
              r84 = r82 / r83;
              memcpy(r35, &r84, 8);
            } else {
            }
            goto L0;
          }
        break; }
        memcpy(&r85, r12, 1);
        if (r85) {
        } else {
          memcpy(&r86, r23, 16);
          memcpy(&r87, &r86, 16);
          memcpy(&r88, r30, 8);
          memcpy(&r89, &r88, 8);
          r90 = f101;
          r91 = r90();
          r92 = f108;
          { t60 cshl_v = r92(r87, r89, r91); memcpy(&r93, &cshl_v, sizeof r93); }
          r94 = f111;
          { t9 cshl_v = r94(r1, r93); memcpy(&r95, &cshl_v, sizeof r95); }
          r96 = f88;
          { t9 cshl_v = r96(r95); memcpy(&r97, &cshl_v, sizeof r97); }
          r98 = f115;
          r99 = r98(r97);
          if (r99) {
            r100 = f116;
            { t10 cshl_v = r100(r97); memcpy(&r101, &cshl_v, sizeof r101); }
            r102 = f12;
            { t9 cshl_v = r102(r101); memcpy(&r103, &cshl_v, sizeof r103); }
            memcpy(r6, &r103, 16);
            memcpy(&r104, "\x01", 1);
            memcpy(r12, &r104, 1);
          } else {
          }
          r105 = f118;
          r105(r97);
          memcpy(&r107, r12, 1);
          if (r107) {
          } else {
            memcpy(&r108, r12, 1);
            if (r108) {
            } else {
              r109 = f120;
              { t9 cshl_v = r109(); memcpy(&r110, &cshl_v, sizeof r110); }
              memcpy(r6, &r110, 16);
            }
          }
        }
      }
    }
  }
  memcpy(&r111, r6, 16);
  memcpy(&r112, &r111, 16);
  return r112;
}

static t127 f99(t127 a0) {
  t127 r0;
  r0 = a0;
  return r0;
}

static t60 f100(t127 a0) {
  t127 r0;
  t60 r1;
  t96 r2;
  t60 r3;
  t60 r4;
  t78 r5;
  t52 r6;
  unsigned long long r7;
  t52 r8;
  t84 r9;
  t62 r10;
  t34 r11;
  unsigned long long r12;
  t60 r13;
  t60 r14;
  r0 = a0;
  memset(&r1, 0, 16);
  r2 = f41;
  { t60 cshl_v = r2(r1); memcpy(&r3, &cshl_v, sizeof r3); }
  memcpy(&r4, &r3, 16);
  r5 = &r4;
  r6 = (t52)r5;
  memcpy(&r7, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r8 = r6 + r7;
  r9 = (t84)r8;
  r10 = (t62)r0;
  memcpy(r9, &r10, 8);
  r11 = (t34)r5;
  memcpy(&r12, "\x14\x00\x00\x00\x00\x00\x00\x00", 8);
  memcpy(r11, &r12, 8);
  memcpy(&r13, r5, 16);
  memcpy(&r14, &r13, 16);
  return r14;
}

static unsigned long long f101(void) {
  unsigned long long r0;
  memcpy(&r0, "\x14\x00\x00\x00\x00\x00\x00\x00", 8);
  return r0;
}

static void f102(void) {
  return;
}

static _Bool f103(unsigned long long a0) {
  unsigned long long r0;
  unsigned long long r1;
  _Bool r2;
  r0 = a0;
  memset(&r1, 0, 8);
  r2 = r0 != r1;
  return r2;
}

static _Bool f104(_Bool a0, _Bool a1) {
  _Bool r0;
  _Bool r1;
  _Bool r2;
  r0 = a0;
  r1 = a1;
  r2 = r0 || r1;
  return r2;
}

static t52 f105(t60 a0, unsigned long long a1) {
  t60 r0;
  unsigned long long r1;
  t78 r2;
  t52 r3;
  unsigned long long r4;
  t52 r5;
  t84 r6;
  t62 r7;
  t52 r8;
  t52 r9;
  { t60 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = a1;
  r2 = &r0;
  r3 = (t52)r2;
  memcpy(&r4, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r5 = r3 + r4;
  r6 = (t84)r5;
  memcpy(&r7, r6, 8);
  r8 = (t52)r7;
  r9 = r8 + r1;
  return r9;
}

static unsigned char f106(t132 a0) {
  t132 r0;
  t137 r1;
  t52 r2;
  unsigned long long r3;
  t52 r4;
  unsigned char r5;
  { t132 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = &r0;
  r2 = (t52)r1;
  memset(&r3, 0, 8);
  r4 = r2 + r3;
  memcpy(&r5, r4, 1);
  return r5;
}

static unsigned char f107(unsigned long long a0) {
  unsigned long long r0;
  unsigned char r1;
  r0 = a0;
  r1 = (unsigned char)r0;
  return r1;
}

static t60 f108(t60 a0, unsigned long long a1, unsigned long long a2) {
  t60 r0;
  unsigned long long r1;
  unsigned long long r2;
  t60 r3;
  t96 r4;
  t60 r5;
  t60 r6;
  t78 r7;
  t52 r8;
  unsigned long long r9;
  t52 r10;
  t84 r11;
  t78 r12;
  t52 r13;
  unsigned long long r14;
  t52 r15;
  t84 r16;
  t62 r17;
  t138 r18;
  unsigned long long r19;
  unsigned long long r20;
  unsigned long long r21;
  unsigned long long r22;
  t139 r23;
  t62 r24;
  t34 r25;
  unsigned long long r26;
  t60 r27;
  t60 r28;
  { t60 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = a1;
  r2 = a2;
  memset(&r3, 0, 16);
  r4 = f41;
  { t60 cshl_v = r4(r3); memcpy(&r5, &cshl_v, sizeof r5); }
  memcpy(&r6, &r5, 16);
  r7 = &r6;
  r8 = (t52)r7;
  memcpy(&r9, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r10 = r8 + r9;
  r11 = (t84)r10;
  r12 = &r0;
  r13 = (t52)r12;
  memcpy(&r14, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r15 = r13 + r14;
  r16 = (t84)r15;
  memcpy(&r17, r16, 8);
  r18 = f109;
  r19 = r18(r17);
  memcpy(&r20, "\x01\x00\x00\x00\x00\x00\x00\x00", 8);
  r21 = r20 * r1;
  r22 = r19 + r21;
  r23 = f110;
  r24 = r23(r22);
  memcpy(r11, &r24, 8);
  r25 = (t34)r7;
  r26 = r2 - r1;
  memcpy(r25, &r26, 8);
  memcpy(&r27, r7, 16);
  memcpy(&r28, &r27, 16);
  return r28;
}

static unsigned long long f109(t62 a0) {
  t62 r0;
  unsigned long long r1;
  r0 = a0;
  r1 = (unsigned long long)r0;
  return r1;
}

static t62 f110(unsigned long long a0) {
  unsigned long long r0;
  t62 r1;
  r0 = a0;
  r1 = (t62)r0;
  return r1;
}

static t9 f111(t15 a0, t60 a1) {
  t15 r0;
  t60 r1;
  t18 r2;
  t88 r3;
  t5 r4;
  t50 r5;
  t18 r6;
  t88 r7;
  t60 r8;
  t78 r9;
  t140 r10;
  t6 r11;
  _Bool r12;
  t5 r13;
  t9 r14;
  t12 r15;
  { t15 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  { t60 cshl_v = a1; memcpy(&r1, &cshl_v, sizeof r1); }
  r2 = &r0;
  r3 = (t88)r2;
  memcpy(&r4, r3, 8);
  r5 = (t50)r4;
  r6 = &r0;
  r7 = (t88)r6;
  memcpy(&r8, &r1, 16);
  r9 = &r8;
  r10 = f112;
  { t6 cshl_v = r10(r9); memcpy(&r11, &cshl_v, sizeof r11); }
  memset(&r12, 0, 1);
  memcpy(&r13, r7, 8);
  memcpy(&r15, r5, 8);
  { t9 cshl_v = r15(r13, r11, r12); memcpy(&r14, &cshl_v, sizeof r14); }
  return r14;
}

static t6 f112(t78 a0) {
  t78 r0;
  t60 r1;
  t60 r2;
  t95 r3;
  t6 r4;
  r0 = a0;
  memcpy(&r1, r0, 16);
  memcpy(&r2, &r1, 16);
  r3 = f43;
  { t6 cshl_v = r3(r2); memcpy(&r4, &cshl_v, sizeof r4); }
  return r4;
}

static void f113(void) {
  return;
}

static void f114(void) {
  return;
}

static _Bool f115(t9 a0) {
  t9 r0;
  t68 r1;
  t52 r2;
  unsigned char r3;
  unsigned char r4;
  _Bool r5;
  { t9 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = &r0;
  r2 = (t52)r1;
  memcpy(&r3, "\x01", 1);
  memcpy(&r4, r2, 1);
  r5 = r4 == r3;
  return r5;
}

static t10 f116(t9 a0) {
  t9 r0;
  t68 r1;
  t52 r2;
  unsigned long long r3;
  t52 r4;
  t69 r5;
  t11 r6;
  t11 r7;
  t69 r8;
  t72 r9;
  t10 r10;
  t10 r11;
  { t9 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = &r0;
  r2 = (t52)r1;
  memcpy(&r3, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r4 = r2 + r3;
  r5 = (t69)r4;
  memcpy(&r6, r5, 8);
  memcpy(&r7, &r6, 8);
  r8 = &r7;
  r9 = (t72)r8;
  memcpy(&r10, r9, 8);
  memcpy(&r11, &r10, 8);
  return r11;
}

static void f117(void) {
  return;
}

static void f118(t9 a0) {
  t9 r0;
  t125 r1;
  { t9 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = f119;
  r1(r0);
  return;
}

static void f119(t9 a0) {
  t9 r0;
  t68 r1;
  t52 r2;
  unsigned long long r3;
  t52 r4;
  t69 r5;
  t11 r6;
  t11 r7;
  t69 r8;
  t73 r9;
  { t9 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = &r0;
  r2 = (t52)r1;
  memcpy(&r3, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r4 = r2 + r3;
  r5 = (t69)r4;
  memcpy(&r6, r5, 8);
  memcpy(&r7, &r6, 8);
  r8 = &r7;
  r9 = (t73)r8;
  return;
}

static t9 f120(void) {
  t59 r0;
  t9 r1;
  r0 = f13;
  { t9 cshl_v = r0(); memcpy(&r1, &cshl_v, sizeof r1); }
  return r1;
}

static void f121(void) {
  return;
}

static t9 f122(t15 a0) {
  t15 r0;
  t18 r1;
  t88 r2;
  t5 r3;
  t50 r4;
  t18 r5;
  t88 r6;
  t90 r7;
  t6 r8;
  _Bool r9;
  t5 r10;
  t9 r11;
  t12 r12;
  { t15 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = &r0;
  r2 = (t88)r1;
  memcpy(&r3, r2, 8);
  r4 = (t50)r3;
  r5 = &r0;
  r6 = (t88)r5;
  r7 = f123;
  { t6 cshl_v = r7(); memcpy(&r8, &cshl_v, sizeof r8); }
  memset(&r9, 0, 1);
  memcpy(&r10, r6, 8);
  memcpy(&r12, r4, 8);
  { t9 cshl_v = r12(r10, r8, r9); memcpy(&r11, &cshl_v, sizeof r11); }
  return r11;
}

static t6 f123(void) {
  t137 r0;
  t141 r1;
  t137 r2;
  t142 r3;
  t60 r4;
  t95 r5;
  t6 r6;
  memcpy(&r0, cshl_rom + 336, sizeof r0);
  r1 = f127;
  r2 = r1(r0);
  r3 = f128;
  { t60 cshl_v = r3(r2); memcpy(&r4, &cshl_v, sizeof r4); }
  r5 = f43;
  { t6 cshl_v = r5(r4); memcpy(&r6, &cshl_v, sizeof r6); }
  return r6;
}

static void f124(void) {
  return;
}

static void f125(void) {
  return;
}

static void f126(void) {
  return;
}

static t137 f127(t137 a0) {
  t137 r0;
  r0 = a0;
  return r0;
}

static t60 f128(t137 a0) {
  t137 r0;
  t60 r1;
  t96 r2;
  t60 r3;
  t60 r4;
  t78 r5;
  t52 r6;
  unsigned long long r7;
  t52 r8;
  t84 r9;
  t62 r10;
  t34 r11;
  unsigned long long r12;
  t60 r13;
  t60 r14;
  r0 = a0;
  memset(&r1, 0, 16);
  r2 = f41;
  { t60 cshl_v = r2(r1); memcpy(&r3, &cshl_v, sizeof r3); }
  memcpy(&r4, &r3, 16);
  r5 = &r4;
  r6 = (t52)r5;
  memcpy(&r7, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r8 = r6 + r7;
  r9 = (t84)r8;
  r10 = (t62)r0;
  memcpy(r9, &r10, 8);
  r11 = (t34)r5;
  memcpy(&r12, "\x01\x00\x00\x00\x00\x00\x00\x00", 8);
  memcpy(r11, &r12, 8);
  memcpy(&r13, r5, 16);
  memcpy(&r14, &r13, 16);
  return r14;
}

static t9 f129(void) {
  t59 r0;
  t9 r1;
  r0 = f13;
  { t9 cshl_v = r0(); memcpy(&r1, &cshl_v, sizeof r1); }
  return r1;
}

static t9 f130(t15 a0) {
  t15 r0;
  t18 r1;
  t88 r2;
  t5 r3;
  t50 r4;
  t18 r5;
  t88 r6;
  t90 r7;
  t6 r8;
  _Bool r9;
  t5 r10;
  t9 r11;
  t12 r12;
  { t15 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = &r0;
  r2 = (t88)r1;
  memcpy(&r3, r2, 8);
  r4 = (t50)r3;
  r5 = &r0;
  r6 = (t88)r5;
  r7 = f131;
  { t6 cshl_v = r7(); memcpy(&r8, &cshl_v, sizeof r8); }
  memset(&r9, 0, 1);
  memcpy(&r10, r6, 8);
  memcpy(&r12, r4, 8);
  { t9 cshl_v = r12(r10, r8, r9); memcpy(&r11, &cshl_v, sizeof r11); }
  return r11;
}

static t6 f131(void) {
  t144 r0;
  t145 r1;
  t144 r2;
  t146 r3;
  t60 r4;
  t95 r5;
  t6 r6;
  memcpy(&r0, cshl_rom + 352, sizeof r0);
  r1 = f135;
  r2 = r1(r0);
  r3 = f136;
  { t60 cshl_v = r3(r2); memcpy(&r4, &cshl_v, sizeof r4); }
  r5 = f43;
  { t6 cshl_v = r5(r4); memcpy(&r6, &cshl_v, sizeof r6); }
  return r6;
}

static void f132(void) {
  return;
}

static void f133(void) {
  return;
}

static void f134(void) {
  return;
}

static t144 f135(t144 a0) {
  t144 r0;
  r0 = a0;
  return r0;
}

static t60 f136(t144 a0) {
  t144 r0;
  t60 r1;
  t96 r2;
  t60 r3;
  t60 r4;
  t78 r5;
  t52 r6;
  unsigned long long r7;
  t52 r8;
  t84 r9;
  t62 r10;
  t34 r11;
  unsigned long long r12;
  t60 r13;
  t60 r14;
  r0 = a0;
  memset(&r1, 0, 16);
  r2 = f41;
  { t60 cshl_v = r2(r1); memcpy(&r3, &cshl_v, sizeof r3); }
  memcpy(&r4, &r3, 16);
  r5 = &r4;
  r6 = (t52)r5;
  memcpy(&r7, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r8 = r6 + r7;
  r9 = (t84)r8;
  r10 = (t62)r0;
  memcpy(r9, &r10, 8);
  r11 = (t34)r5;
  memcpy(&r12, "\x0a\x00\x00\x00\x00\x00\x00\x00", 8);
  memcpy(r11, &r12, 8);
  memcpy(&r13, r5, 16);
  memcpy(&r14, &r13, 16);
  return r14;
}

static t39 f137(t21 a0) {
  t21 r0;
  t41 r1;
  t39 r2;
  { t21 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  r1 = f139;
  { t39 cshl_v = r1(r0); memcpy(&r2, &cshl_v, sizeof r2); }
  return r2;
}

static t21 f138(unsigned long long a0) {
  unsigned long long r0;
  unsigned long long r1;
  t22 r2;
  t21 r3;
  r0 = a0;
  memset(&r1, 0, 8);
  r2 = f47;
  { t21 cshl_v = r2(r1, r0); memcpy(&r3, &cshl_v, sizeof r3); }
  return r3;
}

static t39 f139(t21 a0) {
  t21 r0;
  t40 r1;
  t147 r2;
  t52 r3;
  unsigned long long r4;
  t52 r5;
  t23 r6;
  unsigned long long r7;
  t33 r8;
  unsigned long long r9;
  unsigned long long r10;
  t34 r11;
  t40 r12;
  t148 r13;
  t40 r14;
  t40 r15;
  t147 r16;
  unsigned long long r17;
  t33 r18;
  unsigned long long r19;
  unsigned long long r20;
  t34 r21;
  t40 r22;
  t148 r23;
  t40 r24;
  t40 r25;
  t147 r26;
  t39 r27;
  t39 r28;
  t43 r29;
  t34 r30;
  t43 r31;
  t52 r32;
  unsigned long long r33;
  t52 r34;
  t147 r35;
  t42 r36;
  t39 r37;
  t39 r38;
  t43 r39;
  t52 r40;
  unsigned long long r41;
  t52 r42;
  t147 r43;
  t39 r44;
  t39 r45;
  { t21 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  memset(&r1, 0, 56);
  r2 = &r1;
  r3 = (t52)r2;
  memcpy(&r4, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r5 = r3 + r4;
  r6 = (t23)r5;
  memcpy(r6, &r0, 16);
  memset(&r7, 0, 8);
  r8 = f23;
  r9 = r8(r7);
  memcpy(&r10, &r9, 8);
  r11 = &r10;
  memset(&r12, 0, 56);
  r13 = f143;
  { t40 cshl_v = r13(r12); memcpy(&r14, &cshl_v, sizeof r14); }
  memcpy(&r15, &r14, 56);
  r16 = &r15;
  memset(&r17, 0, 8);
  r18 = f23;
  r19 = r18(r17);
  memcpy(&r20, &r19, 8);
  r21 = &r20;
  memset(&r22, 0, 56);
  r23 = f143;
  { t40 cshl_v = r23(r22); memcpy(&r24, &cshl_v, sizeof r24); }
  memcpy(&r25, &r24, 56);
  r26 = &r25;
  memset(&r27, 0, 64);
  memcpy(&r28, &r27, 64);
  r29 = &r28;
  r30 = (t34)r29;
  memcpy(r30, &r20, 8);
  r31 = &r28;
  r32 = (t52)r31;
  memcpy(&r33, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r34 = r32 + r33;
  r35 = (t147)r34;
  memcpy(r35, &r25, 56);
  r36 = f145;
  { t39 cshl_v = r36(r28); memcpy(&r37, &cshl_v, sizeof r37); }
  memcpy(&r38, &r37, 64);
  r39 = &r38;
  r40 = (t52)r39;
  memcpy(&r41, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r42 = r40 + r41;
  r43 = (t147)r42;
  memcpy(r43, &r1, 56);
  memcpy(&r44, r39, 64);
  memcpy(&r45, &r44, 64);
  return r45;
}

static unsigned long long f140(t147 a0) {
#define r0 (a0->f1)
  _Bool r1;
  unsigned long long r2;
  t99 r3;
  t21 r4;
#define r5 (a0->f2)
  t23 r6;
  t114 r7;
  t28 r8;
  t31 r9;
  t32 r11;
  unsigned long long r12;
  t108 r13;
  t21 r14;
  t99 r15;
  t21 r16;
#define r17 (a0->f3)
  t23 r18;
  t114 r19;
  t28 r20;
  t31 r21;
  _Bool r22;
  t32 r23;
  unsigned long long r24;
  r6 = &r5;
  r18 = &r17;
  if (a0->f0 == 1) return (unsigned long long){0};
  switch (a0->f0) {
    case 2: goto resume2;
    case 3: goto resume3;
  }
  memset(&r1, 0, 1);
  if (r1) {
    memcpy(&r2, "\x05\x00\x00\x00\x00\x00\x00\x00", 8);
    a0->f0 = 2; return r2; resume2:;
  } else {
  }
  r3 = f51;
  { t21 cshl_v = r3(r0); memcpy(&r4, &cshl_v, sizeof r4); }
  memcpy(&r5, &r4, 16);
  for (;;) { L0:;
    r7 = f78;
    { t28 cshl_v = r7(r6); memcpy(&r8, &cshl_v, sizeof r8); }
    r9 = f81;
    r1 = r9(r8);
    if (r1) {
    } else {
      r11 = f83;
      r12 = r11(r8);
      r13 = f138;
      { t21 cshl_v = r13(r12); memcpy(&r14, &cshl_v, sizeof r14); }
      r15 = f51;
      { t21 cshl_v = r15(r14); memcpy(&r16, &cshl_v, sizeof r16); }
      memcpy(&r17, &r16, 16);
      for (;;) { L1:;
        r19 = f78;
        { t28 cshl_v = r19(r18); memcpy(&r20, &cshl_v, sizeof r20); }
        r21 = f81;
        r22 = r21(r20);
        if (r22) {
        } else {
          r23 = f83;
          r24 = r23(r20);
          a0->f0 = 3; return r24; resume3:;
          goto L1;
        }
      break; }
      goto L0;
    }
  break; }
  memset(&r24, 0, 8);
  a0->f0 = 1; return r24;
#undef r0
#undef r5
#undef r17
}

static void f141(void) {
  return;
}

static void f142(void) {
  return;
}

static t40 f143(t40 a0) {
  t40 r0;
  { t40 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  return r0;
}

static void f144(void) {
  return;
}

static t39 f145(t39 a0) {
  t39 r0;
  { t39 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  return r0;
}

static void f146(void) {
  return;
}

static void f147(void) {
  return;
}

static void f148(void) {
  return;
}

static t28 f149(t43 a0) {
  t43 r0;
  t149 r1;
  _Bool r2;
  t34 r3;
  unsigned long long r4;
  unsigned long long r5;
  t119 r6;
  t28 r7;
  t28 r8;
  t28 r9;
  r0 = a0;
  r1 = f150;
  r2 = r1(r0);
  if (r2) {
    r3 = (t34)r0;
    memcpy(&r4, r3, 8);
    memcpy(&r5, &r4, 8);
    r6 = f80;
    { t28 cshl_v = r6(r5); memcpy(&r7, &cshl_v, sizeof r7); }
    memcpy(&r8, &r7, 16);
  } else {
    memset(&r9, 0, 16);
    memcpy(&r8, &r9, 16);
  }
  return r8;
}

static _Bool f150(t43 a0) {
  t43 r0;
  t52 r1;
  unsigned long long r2;
  t52 r3;
  t147 r4;
  t150 r5;
  unsigned long long r6;
  t52 r7;
  unsigned long long r8;
  t52 r9;
  t147 r10;
  t151 r11;
  unsigned r12;
  unsigned r13;
  t152 r14;
  _Bool r15;
  _Bool r16;
  _Bool r17;
  t34 r18;
  _Bool r19;
  r0 = a0;
  r1 = (t52)r0;
  memcpy(&r2, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r3 = r1 + r2;
  r4 = (t147)r3;
  r5 = f140;
  r6 = r5(r4);
  r7 = (t52)r0;
  memcpy(&r8, "\x08\x00\x00\x00\x00\x00\x00\x00", 8);
  r9 = r7 + r8;
  r10 = (t147)r9;
  r11 = (t151)r10;
  memcpy(&r12, r11, 4);
  memcpy(&r13, &r12, 4);
  r14 = f151;
  r15 = r14(r13);
  if (r15) {
    memset(&r16, 0, 1);
    memcpy(&r17, &r16, 1);
  } else {
    r18 = (t34)r0;
    memcpy(r18, &r6, 8);
    memcpy(&r19, "\x01", 1);
    memcpy(&r17, &r19, 1);
  }
  return r17;
}

static _Bool f151(unsigned a0) {
  unsigned r0;
  unsigned r1;
  _Bool r2;
  r0 = a0;
  memcpy(&r1, "\x01\x00\x00\x00", 4);
  r2 = r0 == r1;
  return r2;
}

static t45 f152(t45 a0) {
  t45 r0;
  { t45 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  return r0;
}

static t9 f153(t15 a0, t45 a1) {
  t15 r0;
  t45 r1;
  t9 r2;
  t120 r3;
  t9 r4;
  t9 r5;
  t68 r6;
  t121 r7;
  _Bool r8;
  t104 r9;
  _Bool r10;
  _Bool r11;
  t105 r12;
  _Bool r13;
  t46 r14;
  t34 r15;
  unsigned long long r16;
  t122 r17;
  t9 r18;
  t120 r19;
  t9 r20;
  t123 r21;
  _Bool r22;
  t124 r23;
  t10 r24;
  t58 r25;
  t9 r26;
  _Bool r27;
  t125 r28;
  t19 r30;
  t9 r31;
  t120 r32;
  t9 r33;
  t123 r34;
  _Bool r35;
  t124 r36;
  t10 r37;
  t58 r38;
  t9 r39;
  _Bool r40;
  t125 r41;
  _Bool r43;
  t59 r44;
  t9 r45;
  t9 r46;
  t9 r47;
  { t15 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  { t45 cshl_v = a1; memcpy(&r1, &cshl_v, sizeof r1); }
  memset(&r2, 0, 16);
  r3 = f88;
  { t9 cshl_v = r3(r2); memcpy(&r4, &cshl_v, sizeof r4); }
  memcpy(&r5, &r4, 16);
  r6 = &r5;
  r7 = f93;
  r8 = r7();
  r9 = f62;
  r10 = r9(r8);
  memcpy(&r11, &r10, 1);
  r12 = &r11;
  memcpy(&r13, r12, 1);
  if (r13) {
  } else {
    r14 = &r1;
    r15 = (t34)r14;
    memcpy(&r16, r15, 8);
    r17 = f98;
    { t9 cshl_v = r17(r16, r0); memcpy(&r18, &cshl_v, sizeof r18); }
    r19 = f88;
    { t9 cshl_v = r19(r18); memcpy(&r20, &cshl_v, sizeof r20); }
    r21 = f115;
    r22 = r21(r20);
    if (r22) {
      r23 = f116;
      { t10 cshl_v = r23(r20); memcpy(&r24, &cshl_v, sizeof r24); }
      r25 = f12;
      { t9 cshl_v = r25(r24); memcpy(&r26, &cshl_v, sizeof r26); }
      memcpy(r6, &r26, 16);
      memcpy(&r27, "\x01", 1);
      memcpy(r12, &r27, 1);
    } else {
    }
    r28 = f118;
    r28(r20);
    r30 = f122;
    { t9 cshl_v = r30(r0); memcpy(&r31, &cshl_v, sizeof r31); }
    r32 = f88;
    { t9 cshl_v = r32(r31); memcpy(&r33, &cshl_v, sizeof r33); }
    r34 = f115;
    r35 = r34(r33);
    if (r35) {
      r36 = f116;
      { t10 cshl_v = r36(r33); memcpy(&r37, &cshl_v, sizeof r37); }
      r38 = f12;
      { t9 cshl_v = r38(r37); memcpy(&r39, &cshl_v, sizeof r39); }
      memcpy(r6, &r39, 16);
      memcpy(&r40, "\x01", 1);
      memcpy(r12, &r40, 1);
    } else {
    }
    r41 = f118;
    r41(r33);
    memcpy(&r43, r12, 1);
    if (r43) {
    } else {
      r44 = f156;
      { t9 cshl_v = r44(); memcpy(&r45, &cshl_v, sizeof r45); }
      memcpy(r6, &r45, 16);
    }
  }
  memcpy(&r46, r6, 16);
  memcpy(&r47, &r46, 16);
  return r47;
}

static void f154(void) {
  return;
}

static void f155(void) {
  return;
}

static t9 f156(void) {
  t59 r0;
  t9 r1;
  r0 = f13;
  { t9 cshl_v = r0(); memcpy(&r1, &cshl_v, sizeof r1); }
  return r1;
}

static t24 f157(t24 a0) {
  t24 r0;
  { t24 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  return r0;
}

static t39 f158(t39 a0) {
  t39 r0;
  { t39 cshl_v = a0; memcpy(&r0, &cshl_v, sizeof r0); }
  return r0;
}

static void cshl_init(void) {
  return;
}

int main(int argc, char **argv) {
  (void)argc; (void)argv;
  cshl_init();
  return f1();
}
