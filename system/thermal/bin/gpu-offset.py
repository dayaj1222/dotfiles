#!/usr/bin/env python3
# Set the NVIDIA GPU core clock offset (MHz) through NVML. Needs root.
# Usage: sudo python3 gpu-offset.py -200   (throttle)   |   sudo python3 gpu-offset.py 0   (reset)
#        add --force to try a value outside the range the driver reports (the driver may still refuse it)
# The offset resets on reboot or when the NVIDIA driver reloads.
import ctypes as C, sys

n = C.CDLL("libnvidia-ml.so.1")
n.nvmlInit_v2()
h = C.c_void_p()
n.nvmlDeviceGetHandleByIndex_v2(0, C.byref(h))

lo, hi = C.c_int(), C.c_int()
n.nvmlDeviceGetGpcClkMinMaxVfOffset(h, C.byref(lo), C.byref(hi))

args = [a for a in sys.argv[1:] if a != "--force"]
force = "--force" in sys.argv
if args:
    want = int(args[0])
    if not force and not lo.value <= want <= hi.value:
        sys.exit(f"offset must be between {lo.value} and {hi.value} MHz")
    r = n.nvmlDeviceSetGpcClkVfOffset(h, want)
    if r != 0:
        sys.exit(f"setting failed (NVML error {r}; 2 = value refused, 3 = not supported, 4 = needs root)")

cur = C.c_int()
n.nvmlDeviceGetGpcClkVfOffset(h, C.byref(cur))
print(f"GPU core clock offset: {cur.value} MHz (allowed {lo.value}..{hi.value})")
n.nvmlShutdown()
