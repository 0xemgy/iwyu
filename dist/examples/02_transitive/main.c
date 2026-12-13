#include "sensor.h"

/* uint32_t and millivolt_t only arrive indirectly through sensor.h. */
int main(void)
{
    millivolt_t sample = sensor_read();
    uint32_t sum = sample;
    return (int)sum;
}
