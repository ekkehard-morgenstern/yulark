\ tabs and newlines are skipped, words starting with t, r, n stay whole
: T BEGIN YU-EAT-IDENT DUP WHILE DUP Z. ." |" XFREE REPEAT DROP LF ;
T
  	test1	rat now

	
  tab
