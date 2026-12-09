import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import f32val

f32val.edit(sys.argv[1], r"\$s5TJSON15writeRootMinify\S*:", (r"\tcallq\t\(?\$s5TJSON11writeF32Raw", r"\$s5TJSON11writeF32Raw\S*:"), "%r15", "nop", "swift-f32-val-nop")
