\ IF and WHILE
99
YU-CALC
x = 3
IF x < 5
    "small"
ENDIF
IF x > 5
    "big"
ELSE
    "not big"
ENDIF
IF 0.0
    "wrong"
ENDIF
IF 0.5
    "a float other than zero is true"
ENDIF
# nesting, with comments and empty lines inside

i, sum = 1, 0
WHILE i <= 10
    # even and odd

    IF i MOD 2 = 0
        sum = sum + i
    ELSE
        IF i = 5
            "five"
        ENDIF
    ENDIF
    i = i + 1
WEND
sum
i
WHILE 0
    "never"
WEND
a = 1
WHILE a <= 3
    b = 1
    s = ""
    WHILE b <= a
        s, b = s + "*", b + 1
    WEND
    s
    a = a + 1
WEND
n = 0
WHILE n < 100000
    n, t = n + 1, "x" + "y"
WEND
n
# runtime errors end the loop, with the right line
k = 3
WHILE 1
    k = k - 1
    "k is " + "set"
    q = 10 / k
WEND
k
IF 1
    IF "yes"
        "wrong"
    ELSE
        "also not run"
    ENDIF
    "not run either"
ENDIF
WHILE k < 1 / k
WEND
# syntax errors: nothing of the statement runs
IF x = 3
    "not run"
    1 +
    "not run either"
    a b
ENDIF
WHILE )
    "not run"
WEND
IF x THEN
    "not run"
ENDIF
IF 1
    "not run"
ELSE x
ENDIF
IF 1
    "not run"
WEND
ENDIF
ELSE
"still working"
IF 1
    "not run"
END
"and here"
END
TRUE YU-SHOW-CODE !
YU-CALC
IF x
    y = 1
ELSE
    y = 2
ENDIF
WHILE y > 0
    y = y - 1
WEND
END
FALSE YU-SHOW-CODE !
: T YU-LEX-BEGIN YU-NEXT-TOKEN YU-PARSE-STATEMENT DUP YU-TREE-PRINT LF YU-TREE-FREE ;
T
WHILE a
    IF b
        c = 1
    ELSE
        d
    ENDIF
WEND
." stack: " . LF
YU-CALC
WHILE 1
    "the input ends inside the block"
