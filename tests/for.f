\ FOR, FOREVER, BREAK and CONTINUE
98 99
YU-CALC
# counting
FOR i = 1 TO 3
    i
END
i
FOR i = 3 DOWNTO 1
    i
END FOR
FOR i = 0 TO 10 STEP 4
    i
END
FOR i = 10 DOWNTO 1 STEP 4
    i
END
FOR i = 3 TO 1 STEP -1
    i
END
FOR i = 5 TO 1
    "never"
END
i
FOR x = 0.0 TO 1 STEP 0.25
    x
END
# start, limit and step are computed once, from the old values
n = 3
FOR n = 1 TO n + 1
    n
END
m = 2
FOR i = 1 TO m
    m = m + 1
    "m"
END
# the body may change the variable
FOR i = 1 TO 10
    i
    i = i * 3
END
# BREAK and CONTINUE apply to the innermost loop
FOR i = 1 TO 4
    IF i = 2
        CONTINUE
    ENDIF
    FOR j = 1 TO 9
        IF j > i
            BREAK
        ENDIF
        IF j = 2
            CONTINUE
        ENDIF
        i * 10 + j
    END
    IF i = 3
        BREAK
    ENDIF
END
i
# loops without a counter
k = 0
FOR EVER
    k = k + 1
    IF k = 3
        BREAK
    ENDIF
END
k
FOR FOREVER
    BREAK
END FOR
FOREVER
    k = k - 1
    IF k > 0
        CONTINUE
    ENDIF
    BREAK
END
k
# in WHILE too
WHILE k < 10
    k = k + 1
    IF k < 8
        CONTINUE
    ENDIF
    IF k = 9
        BREAK
    ENDIF
    k
WEND
k
t = 0
FOR i = 1 TO 100000
    t = t + i
END
t
# AGAIN repeats the body, without stepping the counter or testing
tries = 0
FOR i = 1 TO 2
    tries = tries + 1
    i * 10 + tries
    IF tries = 2
        AGAIN
    ENDIF
END
i
w = 0
WHILE w < 1
    w = w + 1
    w
    IF w < 3
        AGAIN
    ENDIF
WEND
c, n = 0, 0
FOREVER
    c = c + 1
    IF c < 3
        AGAIN
    ENDIF
    BREAK
END
c
FOR i = 1 TO 2
    FOR j = 1 TO 1
        n = n + 1
        IF n MOD 2 = 1
            AGAIN
        ENDIF
        i * 100 + n
    END
END
# an error ends the loop even where AGAIN follows
FOR i = 1 TO 3
    1 / 0
    AGAIN
END
WHILE 1
    IF 1 / 0
        "not run"
    ELSE
        AGAIN
    ENDIF
WEND
# runtime errors
FOR i = 1 TO 3 STEP 0
    "never"
END
FOR i = 1 TO "x"
    "never"
END
FOR i = 1 TO 3
    i
    i = "text"
END
FOR i = 1 TO 3
    FOR j = 1 TO 3
        1 / (j - 2)
    END
END
FOREVER
    1 / 0
END
# syntax and compile errors: nothing runs
BREAK
IF 1
    "not run"
    CONTINUE
ENDIF
FOR x IN a
    "not run"
END
FOR i = 1
    "not run"
END
FOR 1 = 1 TO 2
    "not run"
END
FOREVER
    "not run"
    BREAK now
END
FOR i = 1 TO 2
    "not run"
WEND
AGAIN
IF 1
    AGAIN
ENDIF
AGAIN 2
"still working"
END
TRUE YU-SHOW-CODE !
YU-CALC
FOR i = 1 TO 2
    BREAK
END
END
FALSE YU-SHOW-CODE !
: T YU-LEX-BEGIN YU-NEXT-TOKEN YU-PARSE-STATEMENT DUP YU-TREE-PRINT LF YU-TREE-FREE ;
T
FOR a.b = 1 DOWNTO n STEP 2
    FOREVER
        CONTINUE
        BREAK
        AGAIN
    END
END
." stack: " . . LF
