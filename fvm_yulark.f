\
\   YULARK - a virtual machine written in C++
\   Copyright (C) 2025  Ekkehard Morgenstern
\
\   This program is free software: you can redistribute it and/or modify
\   it under the terms of the GNU General Public License as published by
\   the Free Software Foundation, either version 3 of the License, or
\   (at your option) any later version.
\
\   This program is distributed in the hope that it will be useful,
\   but WITHOUT ANY WARRANTY; without even the implied warranty of
\   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
\   GNU General Public License for more details.
\
\   You should have received a copy of the GNU General Public License
\   along with this program.  If not, see <https://www.gnu.org/licenses/>.
\
\   NOTE: Programs created with YULARK do not fall under this license.
\
\   CONTACT INFO:
\       E-Mail: ekkehard@ekkehardmorgenstern.de
\       Mail: Ekkehard Morgenstern, Mozartstr. 1, D-76744 Woerth am Rhein,
\             Germany, Europe
\

\ Create variable to hold address of YU-EXPR definition (defined later).
\ After assignment using " 'CFA YU-EXPR YU-EXPR-CFA ! ", the variable (or
\ rather, its value) can be evaluated at runtime using " YU-EXPR-CFA RUNCODE ".
\ Thus, you cannot call a definition using the variable until its value has
\ been defined (which should be obvious).
VARIABLE YU-EXPR-CFA

\ Create variable to hold a single putback character, and set it to -1
VARIABLE YU-PUTBACK
-1 YU-PUTBACK !

\ Create variable to hold a line number (initially zero)
VARIABLE YU-LINE#

\ Create variable for name/identifier buffering and initialize it
32 ARRAY YU-NAMEBUF
0 YU-NAMEBUF C!

\ Create variables for ring buffer and initialize them
8 ARRAY YU-RINGBUF
VARIABLE YU-RB-RPOS
VARIABLE YU-RB-WPOS
0 YU-RB-RPOS !
0 YU-RB-WPOS !

\ Create variables for the trough to eat tokens from
128 ARRAY YU-TROUGH
0 YU-TROUGH C!
VARIABLE YU-TR-FILL
0 YU-TR-FILL !
1023 CONSTANT YU-TR-SIZE-UPB

\ Variable indicates whether the input channel is a TTY (terminal)
VARIABLE YU-IS-A-TTY
>INP @ SYSISATTY YU-IS-A-TTY !

\ Create regular expression for whitespace
: YU-RE-WHTSPC RE/ ^[[:space:]]*/ ;

\ Create regular expression for names
\ identifier := /[A-Z_][A-Z0-9_]*/i .
: YU-RE-IDENT RE/ ^[A-Z_][A-Z0-9_]*/I ;

\ Create regular expression for decimal numbers
\ dec-n := /[0-9]+(\.[0-9]+)?(E[+-]?[0-9]+)?/i .
: YU-RE-DEC RE/ ^[0-9]+(\.[0-9]+)?(E[+-]?[0-9]+)?/I ;

\ Create regular expression for octal numbers
\ oct-n := /@[0-7]+(\.[0-7]+)?(E[+-]?[0-7]+)?/i .
: YU-RE-OCT RE/ ^@[0-7]+(\.[0-7]+)?(E[+-]?[0-7]+)?/I ;

\ Create regular expression for binary numbers
\ bin-n := /\%[0-1]+(\.[0-1]+)?(E[+-]?[0-1]+)?/i .
: YU-RE-BIN RE/ ^\%[0-1]+(\.[0-1]+)?(E[+-]?[0-1]+)?/I ;

\ Create regular expression for hexadecimal numbers
\ hex-n := /\$[0-9A-F]+(\.[0-9A-F]+)?('[+-]?[0-9A-F]+)?/i .
: YU-RE-HEX RE/ ^\$[0-9A-F]+(\.[0-9A-F]+)?('[+-]?[0-9A-F]+)?/I ;

\ Create regular expression for numbers with specifed base
\ base-n := /#[0-9]+#[0-9A-Z]+(\.[0-9A-Z]+)?([E'][+-]?[0-9A-Z]+)?/i .
: YU-RE-BASE RE/ ^#[0-9]+#[0-9A-Z]+(\.[0-9A-Z]+)?([E'][+-]?[0-9A-Z]+)?/I ;

\ Create regular expression for double quoted string constants
\ str-seq1 := /"([^"\\]|\\(x[0-9a-fA-F]{1,2}|b[0-1]{1,8}|[0-7]{1,3}|[abetrn]|[\\"']))*"/ .
: YU-RE-STRSEQ1 RE/ ^"([^"\\]|\\(x[0-9a-fA-F]{1,2}|b[0-1]{1,8}|[0-7]{1,3}|[abetrn]|[\\"']))*"/ ;

\ Create regular expression for single quoted string constants
\ str-seq2 := /'([^'\\]|\\(x[0-9a-fA-F]{1,2}|b[0-1]{1,8}|[0-7]{1,3}|[abetrn]|[\\"']))*'/ .
: YU-RE-STRSEQ2 RE/ ^'([^'\\]|\\(x[0-9a-fA-F]{1,2}|b[0-1]{1,8}|[0-7]{1,3}|[abetrn]|[\\"']))*'/ ;

\ Allocate N cells.
( size -- memptr )
: YU-CELLS-ALLOC CELLS XALLOC ;

\ Allocate AST (abstract syntax tree) node
\ Each node contains the following fields:
\
\   +-------------------------+
\   |       node type         |
\   +-------------------------+
\   |   node-specific data    |
\   +-------------------------+
\   |    number of branches   |
\   +-------------------------+
\   | allocated number of br. |
\   +-------------------------+
\   |   pointer to branches   |
\   +-------------------------+
\
0 CELLS CONSTANT YU-ASTN-TYPE
1 CELLS CONSTANT YU-ASTN-DATA
2 CELLS CONSTANT YU-ASTN-NUM-BR
3 CELLS CONSTANT YU-ASTN-ALO-BR
4 CELLS CONSTANT YU-ASTN-PTR-BR

: YU-ASTN-ALLOC 5 YU-CELLS-ALLOC ;

( type data -- node )
: YU-ASTN-CREATE
    YU-ASTN-ALLOC
    ( type data node )
    3 PICK 2 PICK YU-ASTN-TYPE + !
    2 PICK 2 PICK YU-ASTN-DATA + !
    0 OVER YU-ASTN-NUM-BR + !
    0 OVER YU-ASTN-ALO-BR + !
    0 OVER YU-ASTN-PTR-BR + !
    -3 ROLL
    ( node type data )
    2DROP
    ( data )
;

( data -- )
: YU-ASTN-DELETE
    \ allow recursion
    UNHIDE
    \ check pointer
    DUP <>0 IF
        ( data )
        DUP YU-ASTN-NUM-BR + @ DUP 0 U> IF
            BEGIN
                ( data numbr )
                \ decrement and store branch count
                1- OVER YU-ASTN-NUM-BR + OVER SWAP !
                ( data numbr )
                \ load branch address
                OVER YU-ASTN-PTR-BR + @ OVER CELLS +
                ( data numbr brptr )
                DUP @
                ( data numbr brptr braddr )
                \ free branch by using recursion
                YU-ASTN-DELETE
                ( data numbr brptr )
                \ set branch pointer to 0
                0 SWAP !
                ( data numbr )
                \ loop until count equals 0
                DUP =0
            UNTIL
            ( data numbr )
            \ free the branch pointer
            OVER YU-ASTN-PTR-BR + @ XFREE
            \ store 0 in it
            OVER YU-ASTN-PTR-BR + 0 SWAP !
            ( data numbr )
        THEN
        ( data numbr )
        DROP
        XFREE
    THEN
;

\ add branch to AST
( astn br -- )
: YU-ASTN-ADDBR
    \ check if number of branches is equal or greater than number of allocated
    \ branches
    OVER YU-ASTN-NUM-BR + @
    ( astn br numbr )
    3 PICK YU-ASTN-ALO-BR + @
    ( astn br numbr alloc )
    2DUP >= IF
        \ number of branches is equal or greater than number of allocated
        \ branches: increase number of allocated branches
        \ if it was 0, make it 10
        ( astn br numbr alloc )
        DUP =0 IF
            DROP 10
        ELSE
            2 *
        THEN
        \ get the branch pointer then reallocate it to new size
        4 PICK YU-ASTN-PTR-BR + @
        OVER CELLS XREALLOC
        ( astn br numbr alloc newptr )
        5 PICK YU-ASTN-PTR-BR + !
        ( astn br numbr alloc )
        \ save new allocation size
        4 PICK YU-ASTN-ALO-BR + !
        ( astn br numbr )
    ELSE
        ( astn br numbr alloc )
        \ no, number of allocated branches not needed here
        DROP
        ( astn br numbr )
    THEN
    ( astn br numbr )
    \ store the branch at the current branch index (number of branches)
    2DUP 5 PICK YU-ASTN-PTR-BR + @ SWAP CELLS + !
    ( astn br numbr )
    \ increment number of branches
    1+ 3 PICK YU-ASTN-NUM-BR + !
    ( astn br )
    2DROP
;

\ Utility functions for ring buffer:
\ Place a character into the ring buffer
( char -- )
: YU-RB-PUTCH
    DUP -1 <> IF
        ( char )
        \ store character at current write position
        YU-RINGBUF YU-RB-WPOS @ + C!
        ( )
        \ increment write position
        YU-RB-WPOS DUP @ 1+ 63 AND SWAP !
        \ if write position equals read position, increment that too
        YU-RB-WPOS @ YU-RB-RPOS @ = IF
            YU-RB-RPOS DUP @ 1+ 63 AND SWAP !
        THEN
    ELSE
        ( char )
        DROP
    THEN
;

\ Utility functions for ring buffer:
\ Retrieve a character from the ring buffer
( char -- )
: YU-RB-GETCH
    \ if the read position equals the write position, return -1
    YU-RB-RPOS @ YU-RB-WPOS @ = IF
        -1
    ELSE
        \ otherwise, fetch the character at the read position
        YU-RINGBUF YU-RB-RPOS @ + C@
        ( char )
        \ increment read position
        YU-RB-RPOS DUP @ 1+ 63 AND SWAP !
        ( char )
    THEN
;

\ Utility functions for ring buffer:
\ Print the ring buffer content
: YU-RB-PRINT
    BEGIN
        \ get a character from the buffer
        YU-RB-GETCH
        ( char )
        \ check if character is -1
        DUP -1 <>
    WHILE
        \ not -1: emit character
        ( char )
        EMIT
        ( )
    REPEAT
    \ -1: stop output
    ( -1 )
    DROP
;

\ Define YU-RDCH, which reads a character from the input.
\ If there's a putback character, that is returned first.
\ If an EOF has been encountered, -1 is returned.
\ ( -- char )
: YU-RDCH
    YU-PUTBACK @
    DUP -1 <> IF
        ( putback-char )
        \ restore putback state to -1
        -1 YU-PUTBACK !
        \ return character that has been retrieved before
        ( putback-char )
    ELSE
        ( -1 )
        DROP
        \ read character from input stream
        INPGETCH
        ( char-or-eof )
        DUP 10 = IF
            \ line feed: increment line number
            YU-LINE# INCR
        THEN
        DUP ?EOF UNLESS
            \ non-EOF character: record in ring buffer
            DUP YU-RB-PUTCH
        THEN
    THEN
;

\ terminate the trough content with a NUL byte
: YU-TR-TERMINATE
    0 YU-TROUGH YU-TR-FILL @ + C!
;

\ function to fill the trough
\ At a terminal, it stops after a linefeed, otherwise when the trough is full.
\ It stops at the end of the input in either case.
: YU-FILL-TROUGH
    BEGIN
        YU-TR-FILL @ YU-TR-SIZE-UPB <
    WHILE
        \ read character
        YU-RDCH
        ( char )
        DUP ?EOF IF
            DROP
            YU-TR-TERMINATE
            EXIT
        THEN
        \ store character at trough position
        DUP YU-TROUGH YU-TR-FILL @ + C!
        YU-TR-FILL INCR
        ( char )
        10 = YU-IS-A-TTY @ AND IF
            YU-TR-TERMINATE
            EXIT
        THEN
    REPEAT
    YU-TR-TERMINATE
;

\ make sure that there is something in the trough
\ returns FALSE at the end of the input
( -- bool )
: YU-REFILL
    YU-TR-FILL @ =0 IF
        YU-RDCH
        ( char )
        DUP ?EOF IF
            DROP
        ELSE
            YU-PUTBACK !
            YU-FILL-TROUGH
        THEN
    THEN
    YU-TR-FILL @ <>0
;

\ take a bite from the trough
\ returns newly allocated zero-terminated string, use XFREE to free
( length -- zaddr )
: YU-CHOMP
    \ first, get the size of the trough content
    YU-TR-FILL @
    ( usrlen curlen )
    \ if the requested length is greater, use the current length
    2DUP U> IF
        ( usrlen curlen )
        SWAP DROP
        ( curlen )
    ELSE
        ( usrlen curlen )
        DROP
        ( usrlen )
    THEN
    ( length )
    \ create a copy
    DUP YU-TROUGH SWAP ZSTRCRT
    ( length zaddr )
    SWAP
    ( zaddr length )
    \ shift the remainder of YU-TROUGH down to the beginning
    YU-TR-FILL @
    ( zaddr length total )
    \ add one to total for the terminating NULL
    1+
    \ subtract length (that which has been eaten)
    OVER -
    ( zaddr length remain )
    \ use that to do CMOVE from beyond the end of the copied part
    OVER
    ( zaddr length remain length )
    YU-TROUGH +
    ( zaddr length remain source )
    YU-TROUGH
    ( zaddr length remain source target )
    ROT
    ( zaddr length source target remain )
    CMOVE
    ( zaddr length )
    \ subtract length from fill counter
    YU-TR-FILL @ SWAP - YU-TR-FILL !
    ( zaddr )
;

\ same as YU-CHOMP, but doesn't allocate memory and has no result
( length -- )
: YU-CHUCK
    \ first, get the size of the trough content
    YU-TR-FILL @
    ( usrlen curlen )
    \ if the requested length is greater, use the current length
    2DUP U> IF
        ( usrlen curlen )
        SWAP DROP
        ( curlen )
    ELSE
        ( usrlen curlen )
        DROP
        ( usrlen )
    THEN
    ( length )
    \ shift the remainder of YU-TROUGH down to the beginning
    YU-TR-FILL @
    ( length total )
    \ add one to total for the terminating NULL
    1+
    \ subtract length (that which has been eaten)
    OVER -
    ( length remain )
    \ use that to do CMOVE from beyond the end of the copied part
    OVER
    ( length remain length )
    YU-TROUGH +
    ( length remain source )
    YU-TROUGH
    ( length remain source target )
    ROT
    ( length source target remain )
    CMOVE
    ( length )
    \ subtract length from fill counter
    YU-TR-FILL @ SWAP - YU-TR-FILL !
;

\ remove the white space at the front of the trough, up to a linefeed
\ returns the number of characters removed
( -- length )
: YU-CHUCK-BLANKS
    YU-RE-WHTSPC YU-TROUGH YU-TR-FILL @ 1 0 REEXEC
    ( matches )
    DUP <>0 IF
        DUP 1 CELLS + @
        ( matches eo )
        SWAP XFREE
        ( eo )
        0
        ( eo length )
        BEGIN
            DUP YU-TROUGH + C@ 10 <>
            ( eo length bool )
            3 PICK 3 PICK > AND
        WHILE
            1+
        REPEAT
        SWAP DROP
        ( length )
        DUP YU-CHUCK
    THEN
    ( length )
;

\ skip white space within a line
\ Afterwards the trough starts with a token or a linefeed, and holds as much
\ of the input as fits. It's only empty at the end of the input.
: YU-EAT-BLANKS
    BEGIN
        YU-REFILL IF
            \ a terminal is read line by line, other input fills the trough
            YU-IS-A-TTY @ UNLESS
                YU-FILL-TROUGH
            THEN
            \ repeat as long as there was something to skip
            YU-CHUCK-BLANKS =0
        ELSE
            TRUE
        THEN
        ( done )
    UNTIL
;

\ skip white space, including linefeeds
: YU-EAT-WHTSPC
    BEGIN
        YU-EAT-BLANKS
        YU-TROUGH C@ 10 = IF
            1 YU-CHUCK
            FALSE
        ELSE
            TRUE
        THEN
        ( done )
    UNTIL
;

\ number of characters before the first linefeed in the trough
( -- length )
: YU-LINE-LENGTH
    0
    BEGIN
        DUP YU-TR-FILL @ <
        OVER YU-TROUGH + C@ 10 <> AND
    WHILE
        1+
    REPEAT
;

\ potentially eat token from trough
\ returns a pointer to a new string (that must later be freed using XFREE)
\ or 0 if token wasn't eaten
( regex -- caddr )
: YU-TROUGH-EAT?
    \ first, eat all leading whitespace in the trough
    YU-EAT-WHTSPC
    ( regex )
    \ attempt to match regex, within the current line only
    YU-TROUGH YU-LINE-LENGTH 1 0 REEXEC
    ( matches )
    DUP <>0 IF
        DUP 0 CELLS + @
        ( matches so )
        OVER 1 CELLS + @
        ( matches so eo )
        ROT
        ( so eo matches )
        XFREE
        ( so eo )
        SWAP
        ( eo so )
        DROP
        ( length )
        \ bite off that part and return it
        YU-CHOMP
        ( zaddr )
    THEN
    \ if there was no match, there'll be 0 on the stack just like we want
    \ in that case.
;

\ eat an identifier and return new NUL-terminated string containing it
\ if there's no match, 0 is returned.
\ if there's a match, the resulting string must be freed with XFREE after use.
( -- zaddr )
: YU-EAT-IDENT YU-RE-IDENT YU-TROUGH-EAT? ;

\ eat a decimal number and return new NUL-terminated string containing it
\ if there's no match, 0 is returned.
\ if there's a match, the resulting string must be freed with XFREE after use.
( -- zaddr )
: YU-EAT-DEC YU-RE-DEC YU-TROUGH-EAT? ;

\ eat an octal number and return new NUL-terminated string containing it
\ if there's no match, 0 is returned.
\ if there's a match, the resulting string must be freed with XFREE after use.
( -- zaddr )
: YU-EAT-OCT YU-RE-OCT YU-TROUGH-EAT? ;

\ eat a binary number and return new NUL-terminated string containing it
\ if there's no match, 0 is returned.
\ if there's a match, the resulting string must be freed with XFREE after use.
( -- zaddr )
: YU-EAT-BIN YU-RE-BIN YU-TROUGH-EAT? ;

\ eat a hexadecimal number and return new NUL-terminated string containing it
\ if there's no match, 0 is returned.
\ if there's a match, the resulting string must be freed with XFREE after use.
( -- zaddr )
: YU-EAT-HEX YU-RE-HEX YU-TROUGH-EAT? ;

\ eat a number with specified base and return new NUL-terminated string
\ containing it
\ if there's no match, 0 is returned.
\ if there's a match, the resulting string must be freed with XFREE after use.
( -- zaddr )
: YU-EAT-BASE YU-RE-BASE YU-TROUGH-EAT? ;

\ eat any kind of number
\ if there's no match, 0 is returned.
\ if there's a match, the resulting string must be freed with XFREE after use.
\ number := hex-n | bin-n | oct-n | dec-n | base-n .
( -- zaddr )
: YU-EAT-NUM
    YU-EAT-HEX DUP UNLESS
        DROP
        YU-EAT-BIN DUP UNLESS
            DROP
            YU-EAT-OCT DUP UNLESS
                DROP
                YU-EAT-DEC DUP UNLESS
                    DROP
                    YU-EAT-BASE
                THEN
            THEN
        THEN
    THEN
;

\ eat a double-quoted string sequence
\ if there's no match, 0 is returned.
\ if there's a match, the resulting string must be freed with XFREE after use.
( -- zaddr )
: YU-EAT-STRSEQ1 YU-RE-STRSEQ1 YU-TROUGH-EAT? ;

\ eat a single-quoted string sequence
\ if there's no match, 0 is returned.
\ if there's a match, the resulting string must be freed with XFREE after use.
( -- zaddr )
: YU-EAT-STRSEQ2 YU-RE-STRSEQ2 YU-TROUGH-EAT? ;

\ eat any kind of string sequence
\ if there's no match, 0 is returned.
\ if there's a match, the resulting string must be freed with XFREE after use.
\ string := str-seq1 | str-seq2 .
( -- zaddr )
: YU-EAT-STR
    YU-EAT-STRSEQ1 DUP UNLESS
        DROP
        YU-EAT-STRSEQ2
    THEN
;

\ concept for identifier hash tables:
\       cooked-ident -> ( origname, prefix )
\       ( origname, prefix ) -> cooked-ident
\ cooked-ident layout:
\       USR-scope-name
\ for instance:
\       USR-CLS-33 -> ( 'MyClass', 'CLS' )
\ these cooked identifiers can then be used in YULARK FORTH code.
( ... )

\ Lexer
\ YU-NEXT-TOKEN reads one token and makes it the current token. A parser looks
\ at the current token to decide what to do, so it has one token of lookahead.

\ token types
0 CONSTANT YU-TT-EOF
1 CONSTANT YU-TT-IDENT
2 CONSTANT YU-TT-KEYWORD
3 CONSTANT YU-TT-NUMBER
4 CONSTANT YU-TT-STRING
5 CONSTANT YU-TT-OPERATOR
6 CONSTANT YU-TT-ERROR
\ a line break, which ends a statement
7 CONSTANT YU-TT-NEWLINE

\ Keyword ids. The first 58 are numbered as in keyword.hpp. A name ending in
\ "(" is only a keyword when a parenthesis follows it directly.
1 CONSTANT YU-KW:AGAIN
2 CONSTANT YU-KW:ARRAY
3 CONSTANT YU-KW:ASSOC
4 CONSTANT YU-KW:BREAK
5 CONSTANT YU-KW:CALL
6 CONSTANT YU-KW:CASE
7 CONSTANT YU-KW:CLASS
8 CONSTANT YU-KW:COMMAND
9 CONSTANT YU-KW:CONST
10 CONSTANT YU-KW:CONTINUE
11 CONSTANT YU-KW:DATABASE
12 CONSTANT YU-KW:DEFAULT
13 CONSTANT YU-KW:DEFINE
14 CONSTANT YU-KW:DELETE
15 CONSTANT YU-KW:DESTROY
16 CONSTANT YU-KW:DOWNTO
17 CONSTANT YU-KW:DYNAMIC
18 CONSTANT YU-KW:ELSE
19 CONSTANT YU-KW:END
20 CONSTANT YU-KW:ENDIF
21 CONSTANT YU-KW:ENUM
22 CONSTANT YU-KW:EVER
23 CONSTANT YU-KW:EXPORT
24 CONSTANT YU-KW:EXTENDS
25 CONSTANT YU-KW:FOR
26 CONSTANT YU-KW:FOREVER
27 CONSTANT YU-KW:FROM
28 CONSTANT YU-KW:FROM_JSON(
29 CONSTANT YU-KW:FUNCTION
30 CONSTANT YU-KW:GOSUB
31 CONSTANT YU-KW:GOTO
32 CONSTANT YU-KW:HTTP(
33 CONSTANT YU-KW:IF
34 CONSTANT YU-KW:IFDEF
35 CONSTANT YU-KW:IFNDEF
36 CONSTANT YU-KW:IMPLEMENTS
37 CONSTANT YU-KW:IMPORT
38 CONSTANT YU-KW:IN
39 CONSTANT YU-KW:INCLUDE
40 CONSTANT YU-KW:INIT
41 CONSTANT YU-KW:INSERT(
42 CONSTANT YU-KW:LET
43 CONSTANT YU-KW:NEW
44 CONSTANT YU-KW:PROPERTY
45 CONSTANT YU-KW:REPEAT
46 CONSTANT YU-KW:RESULT
47 CONSTANT YU-KW:RETURN
48 CONSTANT YU-KW:SELECT
49 CONSTANT YU-KW:STATUS
50 CONSTANT YU-KW:STEP
51 CONSTANT YU-KW:SWITCH
52 CONSTANT YU-KW:TO
53 CONSTANT YU-KW:TO_JSON(
54 CONSTANT YU-KW:UNTIL
55 CONSTANT YU-KW:UPDATE
56 CONSTANT YU-KW:VERBATIM
57 CONSTANT YU-KW:WEND
58 CONSTANT YU-KW:WHILE

\ operators written as words
59 CONSTANT YU-KW:ADDROF
60 CONSTANT YU-KW:AND
61 CONSTANT YU-KW:LSH
62 CONSTANT YU-KW:MOD
63 CONSTANT YU-KW:NAND
64 CONSTANT YU-KW:NOR
65 CONSTANT YU-KW:NOT
66 CONSTANT YU-KW:OR
67 CONSTANT YU-KW:RSH
68 CONSTANT YU-KW:XNOR
69 CONSTANT YU-KW:XOR

\ operators and punctuation
101 CONSTANT YU-OP:+
102 CONSTANT YU-OP:-
103 CONSTANT YU-OP:*
104 CONSTANT YU-OP:**
105 CONSTANT YU-OP:/
106 CONSTANT YU-OP:=
107 CONSTANT YU-OP:<>
108 CONSTANT YU-OP:<
109 CONSTANT YU-OP:<=
110 CONSTANT YU-OP:>
111 CONSTANT YU-OP:>=
112 CONSTANT YU-OP:(
113 CONSTANT YU-OP:)
114 CONSTANT YU-OP:[
115 CONSTANT YU-OP:]
116 CONSTANT YU-OP:,
117 CONSTANT YU-OP:.
118 CONSTANT YU-OP:..
119 CONSTANT YU-OP::
120 CONSTANT YU-OP:::

: YU-RE-OP RE/ ^(\*\*|<>|<=|>=|::|\.\.|\/|[-+*=<>()]|\[|\]|,|\.|:)/ ;

\ the current token
VARIABLE YU-TOK-TYPE
\ keyword or operator id, else 0
VARIABLE YU-TOK-ID
\ text of the token as found in the input, 0 for a line break and at the end
\ of the input
\ It's freed by the next call of YU-NEXT-TOKEN, so copy it to keep it.
VARIABLE YU-TOK-TEXT
\ line on which the token starts
VARIABLE YU-TOK-LINE

\ buffer for the name of the constant holding a keyword or operator id
8 ARRAY YU-KWBUF
VARIABLE YU-KWLEN

\ append a character to the name
( char -- )
: YU-KW-PUTCH
    YU-KWBUF YU-KWLEN @ + C!
    YU-KWLEN INCR
;

\ append a string to the name, converted to upper case
( addr len -- )
: YU-KW-APPEND
    BEGIN
        DUP >0
    WHILE
        ( addr len )
        OVER C@ >UPPER YU-KW-PUTCH
        1- SWAP 1+ SWAP
    REPEAT
    2DROP
;

\ look up the name and return its id, or 0 if there's no such constant
( -- id )
: YU-KW-FIND
    YU-KWBUF YU-KWLEN @ FIND
    DUP <>0 IF
        >CFA RUNCODE
    THEN
;

\ keyword id of an identifier, or 0 if it isn't a keyword
( zaddr -- id )
: YU-KEYWORD-ID
    DUP ZSTRLEN
    ( zaddr len )
    \ longer names than this can't be keywords
    DUP 24 > IF
        2DROP
        0
        EXIT
    THEN
    0 YU-KWLEN !
    S" YU-KW:" YU-KW-APPEND
    YU-KW-APPEND
    ( )
    \ try the form with parenthesis first, if one follows
    YU-TROUGH C@ 40 = IF
        40 YU-KW-PUTCH
        YU-KW-FIND
        ( id )
        DUP <>0 IF
            EXIT
        THEN
        DROP
        YU-KWLEN DECR
    THEN
    YU-KW-FIND
;

\ id of an operator
( zaddr -- id )
: YU-OPERATOR-ID
    0 YU-KWLEN !
    S" YU-OP:" YU-KW-APPEND
    DUP ZSTRLEN YU-KW-APPEND
    YU-KW-FIND
;

\ TRUE while no token has been read on the current line
VARIABLE YU-AT-BOL
TRUE YU-AT-BOL !

\ what starts a comment line
: YU-RE-COMMENT RE/ ^(#|;|--|\/\/|\*)/ ;

\ discard input up to, but not including, the next linefeed
: YU-CHUCK-LINE
    BEGIN
        YU-LINE-LENGTH YU-CHUCK
        \ a long line continues beyond what the trough holds
        YU-REFILL IF
            YU-TROUGH C@ 10 =
        ELSE
            TRUE
        THEN
        ( done )
    UNTIL
;

\ if the trough starts with a comment marker, discard the rest of the line
: YU-EAT-COMMENT
    \ there's nothing to do at a linefeed or at the end of the input
    YU-TR-FILL @ <>0 YU-TROUGH C@ 10 <> AND IF
        YU-RE-COMMENT YU-TROUGH-EAT?
        ( zaddr )
        DUP <>0 IF
            XFREE
            YU-CHUCK-LINE
        ELSE
            DROP
        THEN
    THEN
;

\ line number of the character at the front of the trough
\ This is the number of lines read, less those still waiting to be processed.
( -- line )
: YU-FRONT-LINE
    YU-LINE# @ 1+
    YU-PUTBACK @ 10 = IF
        1-
    THEN
    YU-TR-FILL @
    ( line index )
    BEGIN
        DUP >0
    WHILE
        1-
        DUP YU-TROUGH + C@ 10 = IF
            SWAP 1- SWAP
        THEN
    REPEAT
    DROP
;

\ Start lexing: discard the rest of the current line, so that the following
\ line is line 1.
: YU-LEX-BEGIN
    BEGIN
        YU-RDCH
        ( char )
        DUP ?EOF OVER 10 = OR
    UNTIL
    DROP
    0 YU-LINE# !
    0 YU-TR-FILL !
    0 YU-TROUGH C!
    TRUE YU-AT-BOL !
;

\ read the next token and make it the current one
: YU-NEXT-TOKEN
    YU-TOK-TEXT @ DUP <>0 IF
        XFREE
    ELSE
        DROP
    THEN
    0 YU-TOK-TEXT !
    0 YU-TOK-ID !
    YU-EAT-BLANKS
    \ a comment line reads like an empty one
    YU-AT-BOL @ IF
        YU-EAT-COMMENT
    THEN
    FALSE YU-AT-BOL !
    YU-FRONT-LINE YU-TOK-LINE !
    YU-TR-FILL @ =0 IF
        YU-TT-EOF YU-TOK-TYPE !
        EXIT
    THEN
    YU-TROUGH C@ 10 = IF
        1 YU-CHUCK
        YU-TT-NEWLINE YU-TOK-TYPE !
        TRUE YU-AT-BOL !
        EXIT
    THEN
    YU-EAT-IDENT DUP <>0 IF
        ( zaddr )
        DUP YU-TOK-TEXT !
        YU-KEYWORD-ID
        ( id )
        DUP YU-TOK-ID !
        IF YU-TT-KEYWORD ELSE YU-TT-IDENT THEN
        YU-TOK-TYPE !
    ELSE
        DROP
        YU-EAT-NUM DUP <>0 IF
            YU-TOK-TEXT !
            YU-TT-NUMBER YU-TOK-TYPE !
        ELSE
            DROP
            YU-EAT-STR DUP <>0 IF
                YU-TOK-TEXT !
                YU-TT-STRING YU-TOK-TYPE !
            ELSE
                DROP
                YU-RE-OP YU-TROUGH-EAT? DUP <>0 IF
                    DUP YU-TOK-TEXT !
                    YU-OPERATOR-ID YU-TOK-ID !
                    YU-TT-OPERATOR YU-TOK-TYPE !
                ELSE
                    DROP
                    \ no token starts like this: take one character
                    1 YU-CHOMP YU-TOK-TEXT !
                    YU-TT-ERROR YU-TOK-TYPE !
                THEN
            THEN
        THEN
    THEN
    \ a token filling the whole trough may continue beyond it
    YU-TOK-TEXT @ ZSTRLEN YU-TR-SIZE-UPB >= IF
        YU-TT-ERROR YU-TOK-TYPE !
        0 YU-TOK-ID !
    THEN
;

\ print the current token: line, type, id and text
: YU-TOK-PRINT
    YU-TOK-LINE @ . YU-TOK-TYPE @ . YU-TOK-ID @ .
    YU-TOK-TEXT @ DUP <>0 IF
        Z.
    ELSE
        DROP
    THEN
    LF
;

\ Expression parser
\ Recursive descent over the expression grammar in language.txt, one word per
\ rule, producing a tree of AST nodes. Each rule starts at the current token
\ and leaves the first token after what it has read.

\ node types
\ The data field holds the operator id for UNARY and BINARY nodes (".." is a
\ binary operator), and a heap string for the others.
1 CONSTANT YU-NT-NUMBER
2 CONSTANT YU-NT-STRING
3 CONSTANT YU-NT-NAME
4 CONSTANT YU-NT-UNARY
5 CONSTANT YU-NT-BINARY
6 CONSTANT YU-NT-CALL
7 CONSTANT YU-NT-INDEX
8 CONSTANT YU-NT-NAMEDARG
9 CONSTANT YU-NT-ERROR

\ operator names by id, for printing trees and error messages
128 ARRAY YU-OPNAMES

( zaddr id -- )
: YU-SET-OPNAME
    CELLS YU-OPNAMES +
    SWAP DUP ZSTRLEN ZSTRCRT
    SWAP !
;

( id -- zaddr )
: YU-OPNAME CELLS YU-OPNAMES + @ ;

Z" +" YU-OP:+ YU-SET-OPNAME
Z" -" YU-OP:- YU-SET-OPNAME
Z" *" YU-OP:* YU-SET-OPNAME
Z" **" YU-OP:** YU-SET-OPNAME
Z" /" YU-OP:/ YU-SET-OPNAME
Z" =" YU-OP:= YU-SET-OPNAME
Z" <>" YU-OP:<> YU-SET-OPNAME
Z" <" YU-OP:< YU-SET-OPNAME
Z" <=" YU-OP:<= YU-SET-OPNAME
Z" >" YU-OP:> YU-SET-OPNAME
Z" >=" YU-OP:>= YU-SET-OPNAME
Z" )" YU-OP:) YU-SET-OPNAME
Z" ]" YU-OP:] YU-SET-OPNAME
Z" ." YU-OP:. YU-SET-OPNAME
Z" .." YU-OP:.. YU-SET-OPNAME
Z" ADDROF" YU-KW:ADDROF YU-SET-OPNAME
Z" AND" YU-KW:AND YU-SET-OPNAME
Z" LSH" YU-KW:LSH YU-SET-OPNAME
Z" MOD" YU-KW:MOD YU-SET-OPNAME
Z" NAND" YU-KW:NAND YU-SET-OPNAME
Z" NOR" YU-KW:NOR YU-SET-OPNAME
Z" NOT" YU-KW:NOT YU-SET-OPNAME
Z" OR" YU-KW:OR YU-SET-OPNAME
Z" RSH" YU-KW:RSH YU-SET-OPNAME
Z" XNOR" YU-KW:XNOR YU-SET-OPNAME
Z" XOR" YU-KW:XOR YU-SET-OPNAME

\ set after a syntax error, until the next call of YU-PARSE-EXPR
VARIABLE YU-FAILED

\ print an unsigned number without a space after it
( n -- )
: YU-PRINT-NUM
    0 DOT C!
    U>DOT
    PRINTDOT
;

\ is the current token the end of a statement?
( -- bool )
: YU-AT-END?
    YU-TOK-TYPE @ DUP YU-TT-NEWLINE = SWAP YU-TT-EOF = OR
;

\ Report a syntax error, then skip to the end of the line. All rules end
\ there without further messages.
( zaddr-expected -- )
: YU-SYNTAX-ERROR
    YU-FAILED @ IF
        DROP
        EXIT
    THEN
    TRUE YU-FAILED !
    ." error in line " YU-TOK-LINE @ YU-PRINT-NUM
    ." : expected " Z.
    ." , found "
    YU-TOK-TYPE @ YU-TT-NEWLINE = IF
        ." end of line"
    ELSE
        YU-TOK-TYPE @ YU-TT-EOF = IF
            ." end of input"
        ELSE
            YU-TOK-TEXT @ Z.
        THEN
    THEN
    LF
    BEGIN
        YU-AT-END? NOT
    WHILE
        YU-NEXT-TOKEN
    REPEAT
;

\ read the given operator
( id -- )
: YU-EXPECT
    DUP YU-TOK-ID @ = IF
        DROP
        YU-NEXT-TOKEN
    ELSE
        YU-OPNAME YU-SYNTAX-ERROR
    THEN
;

\ take over the text of the current token, so that it isn't freed
( -- zaddr )
: YU-TOK-TAKE
    YU-TOK-TEXT @
    0 YU-TOK-TEXT !
;

\ node without branches holding the current token's text
( type -- node )
: YU-LEAF
    YU-TOK-TAKE YU-ASTN-CREATE
    YU-NEXT-TOKEN
;

\ append a branch, keeping the node
( node branch -- node )
: YU-ADD
    OVER SWAP YU-ASTN-ADDBR
;

( left op right -- node )
: YU-BINNODE
    SWAP YU-NT-BINARY SWAP YU-ASTN-CREATE
    ( left right node )
    ROT YU-ADD
    ( right node )
    SWAP YU-ADD
;

\ the four built-in functions are keywords, but are used like names
( -- bool )
: YU-BUILTIN?
    YU-TOK-ID @
    DUP YU-KW:HTTP( =
    OVER YU-KW:INSERT( = OR
    OVER YU-KW:TO_JSON( = OR
    SWAP YU-KW:FROM_JSON( = OR
;

( -- bool )
: YU-NAME?
    YU-TOK-TYPE @ YU-TT-IDENT = YU-BUILTIN? OR
;

( -- zaddr )
: YU-P-SEGMENT
    YU-NAME? IF
        YU-TOK-TAKE
        YU-NEXT-TOKEN
    ELSE
        Z" a name" YU-SYNTAX-ERROR
        Z" ?" DUP ZSTRLEN ZSTRCRT
    THEN
;

\ join two heap strings into a new one, freeing both
VARIABLE YU-CAT-A
VARIABLE YU-CAT-B
VARIABLE YU-CAT-LEN
VARIABLE YU-CAT-RES

( a b -- ab )
: YU-ZCAT
    YU-CAT-B !
    YU-CAT-A !
    YU-CAT-A @ ZSTRLEN YU-CAT-LEN !
    YU-CAT-LEN @ YU-CAT-B @ ZSTRLEN + 1+ XALLOC YU-CAT-RES !
    YU-CAT-A @ YU-CAT-RES @ YU-CAT-LEN @ CMOVE
    YU-CAT-B @ YU-CAT-RES @ YU-CAT-LEN @ + YU-CAT-B @ ZSTRLEN 1+ CMOVE
    YU-CAT-A @ XFREE
    YU-CAT-B @ XFREE
    YU-CAT-RES @
;

\ The rules below an expression in the grammar need to call it, but it's
\ defined last. So it's called through YU-EXPR-CFA.
( -- node )
: YU-SUBEXPR
    YU-EXPR-CFA @ RUNCODE
;

\ range-expr := expr [ '..' expr ] .
( -- node )
: YU-P-RANGE
    YU-SUBEXPR
    YU-TOK-ID @ YU-OP:.. = IF
        YU-TOK-ID @ YU-NEXT-TOKEN
        ( left op )
        YU-SUBEXPR
        YU-BINNODE
    THEN
;

\ is the next token "="? Looks at the input without reading a token.
( -- bool )
: YU-NEXT-IS-EQUALS?
    YU-EAT-BLANKS
    YU-TROUGH C@ 61 =
;

\ fn-ap-arg := [ identifier '=' ] range-expr .
( -- node )
: YU-P-ARG
    YU-TOK-TYPE @ YU-TT-IDENT = IF
        YU-NEXT-IS-EQUALS?
    ELSE
        FALSE
    THEN
    IF
        YU-NT-NAMEDARG YU-LEAF
        YU-NEXT-TOKEN
        YU-P-RANGE YU-ADD
    ELSE
        YU-P-RANGE
    THEN
;

\ is there another item in a list? If so, read the comma.
( -- bool )
: YU-COMMA?
    YU-TOK-ID @ YU-OP:, = DUP IF
        YU-NEXT-TOKEN
    THEN
;

\ fn-ap := '(' [ fn-ap-arg { ',' fn-ap-arg } ] ')' .
( node -- node )
: YU-P-FN-AP
    YU-NEXT-TOKEN
    YU-TOK-ID @ YU-OP:) <> IF
        BEGIN
            YU-P-ARG YU-ADD
            YU-COMMA? NOT
        UNTIL
    THEN
    YU-OP:) YU-EXPECT
;

\ array-ap := '[' [ range-expr { ',' range-expr } ] ']' .
( node -- node )
: YU-P-ARRAY-AP
    YU-NEXT-TOKEN
    YU-TOK-ID @ YU-OP:] <> IF
        BEGIN
            YU-P-RANGE YU-ADD
            YU-COMMA? NOT
        UNTIL
    THEN
    YU-OP:] YU-EXPECT
;

\ [ ref-list ] identifier [ fn-ap | array-ap ]
\ The qualified name is kept as one string, such as "::a.b.c".
( -- node )
: YU-P-REF
    YU-TOK-ID @ YU-OP::: = IF
        YU-TOK-TAKE YU-NEXT-TOKEN
        YU-P-SEGMENT YU-ZCAT
        \ "::" must be followed by at least one qualifier
        YU-TOK-ID @ YU-OP:. <> IF
            YU-OP:. YU-OPNAME YU-SYNTAX-ERROR
        THEN
    ELSE
        YU-P-SEGMENT
    THEN
    ( name )
    BEGIN
        YU-TOK-ID @ YU-OP:. =
    WHILE
        YU-TOK-TAKE YU-NEXT-TOKEN YU-ZCAT
        YU-P-SEGMENT YU-ZCAT
    REPEAT
    ( name )
    YU-TOK-ID @ YU-OP:( = IF
        YU-NT-CALL SWAP YU-ASTN-CREATE
        YU-P-FN-AP
    ELSE
        YU-TOK-ID @ YU-OP:[ = IF
            YU-NT-INDEX SWAP YU-ASTN-CREATE
            YU-P-ARRAY-AP
        ELSE
            YU-NT-NAME SWAP YU-ASTN-CREATE
        THEN
    THEN
;

\ base-expr := [ ref-list ] identifier [ fn-or-array-ap ] | str-or-num
\            | sub-expr .
( -- node )
: YU-P-BASE
    YU-TOK-TYPE @ YU-TT-NUMBER = IF
        YU-NT-NUMBER YU-LEAF
        EXIT
    THEN
    YU-TOK-TYPE @ YU-TT-STRING = IF
        YU-NT-STRING YU-LEAF
        EXIT
    THEN
    YU-TOK-ID @ YU-OP:( = IF
        YU-NEXT-TOKEN
        YU-SUBEXPR
        YU-OP:) YU-EXPECT
        EXIT
    THEN
    YU-NAME? YU-TOK-ID @ YU-OP::: = OR IF
        YU-P-REF
        EXIT
    THEN
    Z" an expression" YU-SYNTAX-ERROR
    YU-NT-ERROR 0 YU-ASTN-CREATE
;

( -- bool )
: YU-UNARYOP?
    YU-TOK-ID @
    DUP YU-OP:- =
    OVER YU-KW:NOT = OR
    SWAP YU-KW:ADDROF = OR
;

\ unary-expr := [ unary-op ] base-expr .
( -- node )
: YU-P-UNARY
    YU-UNARYOP? IF
        YU-TOK-ID @ YU-NEXT-TOKEN
        YU-P-BASE
        ( op operand )
        SWAP YU-NT-UNARY SWAP YU-ASTN-CREATE
        ( operand node )
        SWAP YU-ADD
    ELSE
        YU-P-BASE
    THEN
;

( -- bool )
: YU-MULOP?
    YU-TOK-ID @
    DUP YU-OP:* =
    OVER YU-OP:** = OR
    OVER YU-OP:/ = OR
    SWAP YU-KW:MOD = OR
;

: YU-ADDOP?
    YU-TOK-ID @
    DUP YU-OP:+ =
    SWAP YU-OP:- = OR
;

: YU-SHFOP?
    YU-TOK-ID @
    DUP YU-KW:LSH =
    SWAP YU-KW:RSH = OR
;

: YU-CMPOP?
    YU-TOK-ID @
    DUP YU-OP:= =
    OVER YU-OP:<> = OR
    OVER YU-OP:<= = OR
    OVER YU-OP:>= = OR
    OVER YU-OP:< = OR
    SWAP YU-OP:> = OR
;

: YU-ANDOP?
    YU-TOK-ID @
    DUP YU-KW:AND =
    SWAP YU-KW:NAND = OR
;

: YU-OROP?
    YU-TOK-ID @
    DUP YU-KW:OR =
    OVER YU-KW:NOR = OR
    OVER YU-KW:XOR = OR
    SWAP YU-KW:XNOR = OR
;

\ the binary operators, from the tightest binding to the loosest
: YU-P-MULT
    YU-P-UNARY
    BEGIN
        YU-MULOP?
    WHILE
        YU-TOK-ID @ YU-NEXT-TOKEN
        ( left op )
        YU-P-UNARY
        YU-BINNODE
    REPEAT
;

: YU-P-ADD
    YU-P-MULT
    BEGIN
        YU-ADDOP?
    WHILE
        YU-TOK-ID @ YU-NEXT-TOKEN
        ( left op )
        YU-P-MULT
        YU-BINNODE
    REPEAT
;

\ shifts and comparisons can't be chained
: YU-P-SHF
    YU-P-ADD
    YU-SHFOP? IF
        YU-TOK-ID @ YU-NEXT-TOKEN
        ( left op )
        YU-P-ADD
        YU-BINNODE
    THEN
;

: YU-P-CMP
    YU-P-SHF
    YU-CMPOP? IF
        YU-TOK-ID @ YU-NEXT-TOKEN
        ( left op )
        YU-P-SHF
        YU-BINNODE
    THEN
;

: YU-P-AND
    YU-P-CMP
    BEGIN
        YU-ANDOP?
    WHILE
        YU-TOK-ID @ YU-NEXT-TOKEN
        ( left op )
        YU-P-CMP
        YU-BINNODE
    REPEAT
;

: YU-P-OR
    YU-P-AND
    BEGIN
        YU-OROP?
    WHILE
        YU-TOK-ID @ YU-NEXT-TOKEN
        ( left op )
        YU-P-AND
        YU-BINNODE
    REPEAT
;

'CFA YU-P-OR YU-EXPR-CFA !

\ branch number i of a node, counting from 0
( node i -- branch )
: YU-BRANCH
    SWAP YU-ASTN-PTR-BR + @
    SWAP CELLS + @
;

\ print a tree as a nested list, such as (+ 1 (* 2 x))
( node -- )
: YU-TREE-PRINT
    UNHIDE
    DUP YU-ASTN-TYPE + @
    ( node type )
    DUP YU-NT-NAMEDARG = IF
        DROP
        DUP YU-ASTN-DATA + @ Z. ." ="
        0 YU-BRANCH YU-TREE-PRINT
        EXIT
    THEN
    DUP YU-NT-UNARY = OVER YU-NT-BINARY = OR IF
        DROP
        ." (" DUP YU-ASTN-DATA + @ YU-OPNAME Z.
    ELSE
        DUP YU-NT-CALL = IF
            DROP
            ." (call " DUP YU-ASTN-DATA + @ Z.
        ELSE
            DUP YU-NT-INDEX = IF
                DROP
                ." (index " DUP YU-ASTN-DATA + @ Z.
            ELSE
                \ a leaf
                YU-NT-ERROR = IF
                    ." ?"
                    DROP
                ELSE
                    YU-ASTN-DATA + @ Z.
                THEN
                EXIT
            THEN
        THEN
    THEN
    ( node )
    0
    BEGIN
        ( node i )
        OVER YU-ASTN-NUM-BR + @ OVER >
    WHILE
        32 EMIT
        2DUP YU-BRANCH YU-TREE-PRINT
        1+
    REPEAT
    2DROP
    ." )"
;

\ free the strings held by a tree
( node -- )
: YU-TREE-FREE-DATA
    UNHIDE
    0
    BEGIN
        ( node i )
        OVER YU-ASTN-NUM-BR + @ OVER >
    WHILE
        2DUP YU-BRANCH YU-TREE-FREE-DATA
        1+
    REPEAT
    DROP
    ( node )
    DUP YU-ASTN-TYPE + @ DUP YU-NT-UNARY = SWAP YU-NT-BINARY = OR NOT IF
        YU-ASTN-DATA + @ DUP <>0 IF
            XFREE
        ELSE
            DROP
        THEN
    ELSE
        DROP
    THEN
;

( node -- )
: YU-TREE-FREE
    DUP YU-TREE-FREE-DATA
    YU-ASTN-DELETE
;

\ parse an expression starting at the current token
( -- node )
: YU-PARSE-EXPR
    FALSE YU-FAILED !
    YU-SUBEXPR
;

\ parse an expression which makes up the rest of the line
\ returns 0 after a syntax error
( -- node )
: YU-PARSE-LINE
    YU-PARSE-EXPR
    YU-AT-END? NOT IF
        Z" end of line" YU-SYNTAX-ERROR
    THEN
    YU-FAILED @ IF
        YU-TREE-FREE
        0
    THEN
;

: YU-BANNER
    YU-IS-A-TTY @ IF
        BOLD ." Yulark initialized." REGULAR LF
    THEN
;

YU-BANNER
FREEMSG
OKAY
