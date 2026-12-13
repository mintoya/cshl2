/* module.cshl's program: C's own main, calling the module's export down
 * both of its paths */
#include "module.h"

int main(void) {
  struct module_pair p = {7, 4};
  return (module_combine(p, 1) == 11 && module_combine(p, 0) == 3) ? 0 : 1;
}
