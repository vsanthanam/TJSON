/^[^ \t.#][^ \t]*:/ { inside = index($1, "0B5Build") && $1 ~ /yyXEfU0_SiTf3pSi1000000_n:$/ }
inside && $0 == "\tmovq\t%rdx, 80(%rax)" { print "\tmovq\t%rdx, (%r8)"; print "edit: swift-cursor-register" > "/dev/stderr"; next }
{ print }
inside && ($0 == "\txorl\t%r14d, %r14d" || $0 == "\tmovq\t%r15, %rax") { print "\tleaq\t80(%rax), %r8" }
