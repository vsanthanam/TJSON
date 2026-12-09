import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import objadd

objadd.at_header(sys.argv[1], ["\t.byte\t0x0f, 0x1f, 0x40, 0x00"], "swift-objadd-nop4")
