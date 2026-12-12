\ one expression per line, printed as a tree
: T
    YU-LEX-BEGIN
    BEGIN
        YU-NEXT-TOKEN
        YU-TOK-TYPE @ YU-TT-EOF <>
    WHILE
        YU-TOK-TYPE @ YU-TT-NEWLINE <> IF
            YU-PARSE-LINE
            DUP <>0 IF
                DUP YU-TREE-PRINT LF YU-TREE-FREE
            ELSE
                DROP
            THEN
        THEN
    REPEAT
;
T
# precedence and associativity
1 + 2 * 3
(1 + 2) * 3
1 - 2 - 3
8 / 4 / 2 MOD 3
2 * 3 ** 2
-x + NOT y
addrof a.b - 1
a LSH 2 + 1
a + 1 < b * 2
a = 1 AND b <> 2 OR c >= 3 XOR d <= 4 nand e > 5
x nor y xnor z rsh 1
((((((((((deep))))))))))
"str" + 'ing' + $1F + %1011 + @17 + #36#ZZ + 1.5E-3
# names, calls and arrays
obj.prop.value
::global.x + this.y
f()
f(1, x + 2, name = 3 * 4, other=g(h(1)))
f(a.b = 1, (c = 2), 1..5)
a[] + b[1] + c[1..n, i + 1] + d["key"]
pkg.sub.fn(a[i], z[0])
net.of(HTTP("GET", url), insert(a), db.insert(b), TO_JSON(x), from_json(y))
STATUS + 1
obj.mod
http + insert
# syntax errors; the next line is parsed normally
1 +
* 2
(1 + 2
a[1, 2)
f(a b)
f(a,)
a < b < c
- - 1
1 2
::x
a.
IF
1 + ? + 2
"open
ok + 1
# the last line has no line break
(a