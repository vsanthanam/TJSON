import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import f32reload

f32reload.edit(sys.argv[1], r"\$s5TJSON11writeF32Raw\S*:", "swift-f32-reload-lea")
