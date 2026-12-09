/^[^ \t.#][^ \t]*:/ { inside = index($1, "0B5Build") && $1 ~ /yyXEfU_SiTf3pSi1000000_n:$/ }
inside && $0 == "\tmovq\t%rdx, (%rbx)" { print "\tmovq\t%rdx, 80(%rax)"; print "edit: c-cursor-direct" > "/dev/stderr"; next }
{ print }
