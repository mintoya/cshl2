/* extern.cshl's C: what kind of function each @extern is, and C that calls
 * them by name */
#ifndef CSHL_TEST_EXTERN_H
#define CSHL_TEST_EXTERN_H
#include <stdlib.h>

struct cshl_pair { int a; int b; };
int ext_add(int a, int b);
int ext_mul_pair(struct cshl_pair p);
_Noreturn void ext_quit(int code);

static inline int ext_use(void) {
  struct cshl_pair p = {3, 4};
  return ext_add(20, 22) + ext_mul_pair(p);
}
#endif
