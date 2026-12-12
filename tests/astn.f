\ the branch array must grow with the number of branches
VARIABLE P
VARIABLE I
0 0 YU-ASTN-CREATE P !
: FILL 0 I ! BEGIN P @ 1 I @ YU-ASTN-CREATE YU-ASTN-ADDBR I INCR I @ 45 = UNTIL ;
: SHOW 0 I ! BEGIN P @ YU-ASTN-PTR-BR + @ I @ CELLS + @ YU-ASTN-DATA + @ . I INCR I @ 45 = UNTIL LF ;
FILL
P @ YU-ASTN-NUM-BR + @ .
P @ YU-ASTN-ALO-BR + @ . LF
SHOW
P @ YU-ASTN-DELETE
." done" LF
