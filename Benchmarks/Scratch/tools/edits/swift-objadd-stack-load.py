import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import objadd

objadd.at_header(sys.argv[1], ["\tmovd\t-44(%rbp), %xmm7"], "swift-objadd-stack-load", "%xmm7")
