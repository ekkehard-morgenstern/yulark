\ functions and calls
98 99
YU-CALC
# the example from language.txt
FUNCTION yank(a)
    RESULT a * 29
END
LET xy = 2.4 * 43 + yank(7)
xy
Yank(2) + YANK(yank(1))
# defaults and named arguments
FUNCTION f(a, b = 10, c = a + b)
    print("a", a, "b", b, "c", c)
END FUNCTION
f(1)
f(1, 2)
f(1, c = 3)
f(c = 3, b = 2, a = 1)
# recursion, and calling a function defined later
FUNCTION fact(n)
    IF n <= 1
        RESULT 1
    ENDIF
    RESULT n * fact(n - 1)
END
fact(20)
FUNCTION even(n)
    IF n = 0
        RESULT 1
    ENDIF
    RESULT odd(n - 1)
END
FUNCTION odd(n)
    IF n = 0
        RESULT 0
    ENDIF
    RESULT even(n - 1)
END
even(10) * 10 + odd(7)
# several results
FUNCTION two(x)
    RESULT x, x + 1
END
a, b = two(5)
a * 10 + b
a, b = b, a
a * 10 + b
two(7)
FUNCTION pass(x)
    RESULT two(x)
END
a, b = pass(1)
a * 10 + b
# no result
FUNCTION nothing()
END
nothing()
# print
print()
print(1, 2.5, "x", "y")
# local and global variables
g = 1
x = 2
g.count = 0
FUNCTION scope(x)
    y = x + g
    x = 100
    g = 50
    g.count = g.count + 1
    ::g.count = ::g.count + 1
    RESULT y * 1000 + x + g
END
scope(3)
x * 100 + g * 10 + g.count
y
# RESULT leaves loops
FUNCTION find(n)
    i = 0
    WHILE 1
        FOR j = 1 TO 10
            FOR k = 1 TO 10
                IF j * k = n
                    RESULT j, k
                ENDIF
            END
        END
        RESULT 0, 0
    WEND
END
FOR z = 1 TO 2
    p, q = find(12 * z)
    print(p, q)
END
# strings as arguments and results
FUNCTION rep(s, n = 2)
    r = ""
    FOR i = 1 TO n
        r = r + s
    END
    RESULT r
END
rep("ab") + rep("c", 3)
s = "long"
FOR i = 1 TO 200
    s = rep(s, 1)
END
s
# qualified names, and definitions replace older ones
FUNCTION bla.spurt(a, b)
    print("spurt", a, b)
END
bla.spurt(10 + 5, 20)
FUNCTION yank(a)
    RESULT a + 1
END
yank(7)
# runtime errors
none(1)
f()
f(1, 2, 3, 4)
f(1, d = 2)
f(1, a = 2)
nothing() + 1
two(1) + 1
a, b = yank(1)
a, b = nothing()
print(x = 1)
FUNCTION fail(n)
    q = 1 / n
    RESULT q
END
fail(0)
v = fail(0)
v
FUNCTION endless(n)
    RESULT endless(n + 1)
END
endless(0)
FUNCTION forever2(n)
    FOREVER
        forever2(n)
    END
END
forever2(1)
fact(5)
# compile errors: nothing is defined or run
f(a = 1, 2)
f(1..2)
RESULT 1
IF 1
    FUNCTION inner()
    END
ENDIF
FUNCTION dup(a, A)
END
dup(1, 2)
FUNCTION broken(a)
    RESULT a +
END
broken(1)
FUNCTION also(a)
    BREAK
END
also(1)
FUNCTION bad(1)
END
FUNCTION bad2(a = )
END
"still working"
END
: T YU-LEX-BEGIN YU-NEXT-TOKEN YU-PARSE-STATEMENT DUP YU-TREE-PRINT LF YU-TREE-FREE ;
T
FUNCTION a.f(x, y = 1)
    RESULT x, g(y, z = 2)
END
TRUE YU-SHOW-CODE !
YU-CALC
q = yank(a = 1)
END
." stack: " . . LF
