#include "module.h"

/* Uses stdint types itself, but only gets them through module.h. */
static uint8_t call_count;

uint32_t module_add(uint32_t a, uint32_t b)
{
    call_count++;
    return a + b;
}
