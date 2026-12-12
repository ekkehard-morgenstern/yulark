\ assignment statements
99
TRUE YU-SHOW-CODE !
YU-CALC
a, b = 1, "two"
END
FALSE YU-SHOW-CODE !
: T YU-LEX-BEGIN YU-NEXT-TOKEN YU-PARSE-STATEMENT DUP YU-TREE-PRINT LF YU-TREE-FREE ;
T
LET x, y.z = 1 + 2, ::w.v
YU-CALC
x = 5
x
X = x + 1
x
LET y = x = 6
y
# several targets, and swapping
a, b = 1, 2
a, b = b, a
a * 10 + b
# strings
s = "ab"
s = s + s
s
s = s
s
s = 1.5
s
# qualified names
obj.value = 3
obj . value
::g.h = obj.value + 1
::g . h
# comparisons at the start of a line
(x) = 6
x + 0 = 6
x <= 5
x mod 2 = 0
-x = -6
# nothing is assigned after an error
a, b = 10, 1 / 0
a * 10 + b
new1 = nothing
new1
# syntax errors
a, b = 1
a = 1, 2
a, = 1
a, 1 = 2, 3
LET 1 = 2
LET a
LET f(1) = 2
a =
a = 1 2
let = 3
# the same name twice gets the leftmost value
c, C = 1, 2
c
END
." stack: " . LF
