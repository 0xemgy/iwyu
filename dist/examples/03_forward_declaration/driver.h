#ifndef DRIVER_H
#define DRIVER_H

#include "device.h" /* only a pointer is used: forward declaration is enough */

int driver_start(struct device *dev);

#endif
