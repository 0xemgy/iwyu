#include <stdio.h>
#include <string.h> /* unused */

#include "module.h"

int main(void)
{
    uint32_t sum = module_add(2, 3); /* uint32_t only arrives through module.h */
    printf("2 + 3 = %u\n", (unsigned)sum);
    return 0;
}
