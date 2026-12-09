import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import f32val

f32val.edit(sys.argv[1], r"write_root:", (r"\tcallq\twrite_f32_raw$", r"write_f32_raw:"), "%rbx", "xmm", "c-f32-val-xmm")
