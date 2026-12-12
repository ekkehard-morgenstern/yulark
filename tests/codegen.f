\ expressions are compiled to threaded code, run and printed
99
TRUE YU-SHOW-CODE !
10 YU-VT-INT Z" x" YU-SETVAR
2.5 YU-VT-FLOAT Z" Half" YU-SETVAR
S" abc" ZSTRCRT YU-VT-STRING Z" s" YU-SETVAR
YU-CALC
1 + 2 * X
-x + half
"a" + s
END
FALSE YU-SHOW-CODE !
YU-CALC
# integers
7 - 10
6 * 7
100 / 5
7 / 2
7 mod 3
-7 / -1
# the smallest integer divided by -1 must not crash
(-9223372036854775807 - 1) / -1
(-9223372036854775807 - 1) mod -1
2 ** 10
2 ** 62
3 ** 0
1 lsh 4
256 rsh 4
1 lsh 64
12 and 10
12 or 10
12 xor 10
12 nand 10
12 nor 10
12 xnor 10
not 0
# floats
1.5 + 1
1 / 8.0
2 ** -1
-2.0 ** 3
-2 ** -3
7.5 mod 2
12.5E-3 * 1000
1e3
-half
# comparisons
1 < 2
2 <= 1
2 >= 2.0
3 <> 3
(x) = 10
"abc" < "abd"
"ab" < "a"
(s) = 'abc'
(1 < 2) and (2 < 3)
# number forms
$ff + %101 + @17 + #36#ZZ
$1F.8'1
0 + #2#101.1
9223372036854775807
# strings
'tab\there'
"q\"uote \\ \x41\102\b1000011 \e[m|"
s + s + "!"
s
# runtime errors
1 / 0
1 mod 0
1.0 / 0.0
0 ** -1
-8.0 ** 0.5
1 + "a"
"a" - "b"
"a" < 1
not 1.5
1.5 and 1
-s
nothing + 1
# compile errors
f(1)
a[1]
addrof x
9223372036854775808
0 + #2#19
0 + #99#1
"\0"
# still working
x * x
END
." stack: " . LF
