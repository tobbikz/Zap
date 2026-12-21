import sys, os, time, select
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pywayland.client import Display
from pywayland.protocol.wayland import WlSeat
from wlr_virtual_pointer_unstable_v1 import ZwlrVirtualPointerManagerV1
W, H = 1400, 900
d = Display(os.environ["WAYLAND_DISPLAY"]); d.connect()
reg = d.get_registry()
g = {}
def on_global(r, name, iface, ver):
    if iface == "wl_seat" and "seat" not in g: g["seat"] = r.bind(name, WlSeat, min(ver, 5))
    if iface == "zwlr_virtual_pointer_manager_v1": g["mgr"] = r.bind(name, ZwlrVirtualPointerManagerV1, min(ver, 2))
reg.dispatcher["global"] = on_global
d.roundtrip()
vp = g["mgr"].create_virtual_pointer(g["seat"])
d.roundtrip()
def t(): return int(time.time() * 1000) & 0xffffffff
fifo = sys.argv[1]
print("ready", flush=True)
while True:
    with open(fifo) as f:
        for line in f:
            a = line.split()
            if not a: continue
            if a[0] == "move": vp.motion_absolute(t(), int(a[1]), int(a[2]), W, H); vp.frame()
            elif a[0] == "down": vp.button(t(), 272, 1); vp.frame()
            elif a[0] == "up": vp.button(t(), 272, 0); vp.frame()
            elif a[0] == "scroll": vp.axis_source(0); vp.axis(t(), 0, int(float(a[1]) * 256)); vp.frame()
            elif a[0] == "quit": d.flush(); sys.exit(0)
            d.flush(); d.roundtrip()
