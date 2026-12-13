/* module.cshl's: what its one export is, for it and for module.c */
#ifndef CSHL_TEST_MODULE_H
#define CSHL_TEST_MODULE_H
struct module_pair { int a; int b; };
int module_combine(struct module_pair p, int add);
#endif
