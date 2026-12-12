\ a definition is hidden until ";", so X calls the previous X
: X 1 . ;
: X X 2 . ;
X LF
\ a system word can be wrapped in the same way
: DUP DUP DUP ;
5 DUP . . . LF
\ UNHIDE enables recursion
: COUNTDOWN UNHIDE DUP . 1- DUP IF COUNTDOWN ELSE DROP THEN ;
3 COUNTDOWN LF
