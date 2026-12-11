/* c_types.cshl's C: declared here, so the test means the same on every
 * platform's C library */
#ifndef CSHL_TEST_C_TYPES_H
#define CSHL_TEST_C_TYPES_H

struct cshl_point {
  int x;
  char tag; /* padding before y */
  int y;
};

/* a typedef of a struct with no other name */
typedef struct {
  int a;
  char b;
} cshl_anon_t;

typedef unsigned long cshl_ulong_t;

union cshl_val {
  int i;
  double d;
};

static inline int cshl_point_sum(const struct cshl_point *p) { return p->x + p->y; }

#endif
