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
\ It stops after a linefeed, when the trough is full, or at the end of the
\ input. So it never reads beyond the current line, and the interpreter gets
\ what follows.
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
        10 = IF
            YU-TR-TERMINATE
            EXIT
        THEN
    REPEAT
    YU-TR-TERMINATE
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
\ of the current line as fits. It's only empty at the end of the input.
: YU-EAT-BLANKS
    BEGIN
        YU-REFILL IF
            \ read on if the line isn't complete yet
            YU-LINE-LENGTH YU-TR-FILL @ = IF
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
\ the branches are the targets followed by the values, the data is the number
\ of targets
10 CONSTANT YU-NT-ASSIGN
\ a statement, with its line number as data
11 CONSTANT YU-NT-STMT
\ a list of statements
12 CONSTANT YU-NT-BLOCK
\ condition, block, and for IF an optional ELSE block
13 CONSTANT YU-NT-IF
14 CONSTANT YU-NT-WHILE
\ variable, start, limit, step and block; the data is the id of TO or DOWNTO
15 CONSTANT YU-NT-FOR
\ a block
16 CONSTANT YU-NT-FOREVER
17 CONSTANT YU-NT-BREAK
18 CONSTANT YU-NT-CONTINUE
19 CONSTANT YU-NT-AGAIN
\ parameters and block, the data is the name
20 CONSTANT YU-NT-FUNCTION
\ an optional default value, the data is the name
21 CONSTANT YU-NT-PARAM
\ the values
22 CONSTANT YU-NT-RESULT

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
Z" ENDIF" YU-KW:ENDIF YU-SET-OPNAME
Z" WEND" YU-KW:WEND YU-SET-OPNAME
Z" END" YU-KW:END YU-SET-OPNAME
Z" TO" YU-KW:TO YU-SET-OPNAME
Z" (" YU-OP:( YU-SET-OPNAME

\ set after a syntax error, until the next call of YU-PARSE-EXPR
VARIABLE YU-FAILED
\ set after a syntax error anywhere in the current statement
VARIABLE YU-HAD-ERROR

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
    TRUE YU-HAD-ERROR !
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

\ print a tree as a nested list, such as (+ 1 (* 2 x))
\ branch number i of a node, counting from 0
( node i -- branch )
: YU-BRANCH
    SWAP YU-ASTN-PTR-BR + @
    SWAP CELLS + @
;

\ how the list of a statement node starts, 0 for other types
( type -- zaddr )
: YU-LIST-HEAD
    DUP YU-NT-ASSIGN = IF DROP Z" (let" EXIT THEN
    DUP YU-NT-BLOCK = IF DROP Z" (do" EXIT THEN
    DUP YU-NT-IF = IF DROP Z" (if" EXIT THEN
    DUP YU-NT-WHILE = IF DROP Z" (while" EXIT THEN
    DUP YU-NT-FOR = IF DROP Z" (for" EXIT THEN
    DUP YU-NT-FOREVER = IF DROP Z" (forever" EXIT THEN
    DUP YU-NT-BREAK = IF DROP Z" (break" EXIT THEN
    DUP YU-NT-CONTINUE = IF DROP Z" (continue" EXIT THEN
    DUP YU-NT-AGAIN = IF DROP Z" (again" EXIT THEN
    DUP YU-NT-FUNCTION = IF DROP Z" (function" EXIT THEN
    DUP YU-NT-PARAM = IF DROP Z" (param" EXIT THEN
    DUP YU-NT-RESULT = IF DROP Z" (result" EXIT THEN
    DROP 0
;

( node -- )
: YU-TREE-PRINT
    UNHIDE
    DUP YU-ASTN-TYPE + @
    ( node type )
    DUP YU-NT-STMT = IF
        DROP
        0 YU-BRANCH YU-TREE-PRINT
        EXIT
    THEN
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
        DUP YU-LIST-HEAD DUP <>0 IF
            Z. DROP
            DUP YU-ASTN-TYPE + @ DUP YU-NT-FUNCTION = SWAP YU-NT-PARAM = OR IF
                32 EMIT DUP YU-ASTN-DATA + @ Z.
            THEN
            DUP YU-ASTN-DATA + @ YU-KW:DOWNTO = OVER YU-ASTN-TYPE + @ YU-NT-FOR = AND IF
                ." -down"
            THEN
        ELSE DROP DUP YU-NT-CALL = IF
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
        THEN THEN
    THEN
    ( node )
    0
    BEGIN
        ( node i )
        OVER YU-ASTN-NUM-BR + @ OVER >
    WHILE
        \ separate the targets of an assignment from the values
        OVER YU-ASTN-TYPE + @ YU-NT-ASSIGN = IF
            OVER YU-ASTN-DATA + @ OVER = IF
                ."  ="
            THEN
        THEN
        32 EMIT
        2DUP YU-BRANCH YU-TREE-PRINT
        1+
    REPEAT
    2DROP
    ." )"
;

\ free the strings held by a tree
\ does a node of this type hold a heap string, if its data isn't 0?
( type -- bool )
: YU-HOLDS-STRING?
    DUP YU-NT-UNARY = OVER YU-NT-BINARY = OR OVER YU-NT-ASSIGN = OR
    OVER YU-NT-STMT = OR SWAP YU-NT-FOR = OR NOT
;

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
    DUP YU-ASTN-TYPE + @ YU-HOLDS-STRING? IF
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

\ Statements

\ check that a tree makes up the rest of the line
\ returns 0 after a syntax error
( node -- node )
: YU-END-OF-LINE
    YU-AT-END? NOT IF
        Z" end of line" YU-SYNTAX-ERROR
    THEN
    YU-FAILED @ IF
        YU-TREE-FREE
        0
    THEN
;

\ parse an expression which makes up the rest of the line
( -- node )
: YU-PARSE-LINE
    YU-PARSE-EXPR
    YU-END-OF-LINE
;

\ what follows the first token of a target: more names, then "=" or ","
: YU-RE-AFTER-NAME RE/ ^([[:space:]]*\.[[:space:]]*[A-Z_][A-Z0-9_]*)*[[:space:]]*[=,]/I ;
: YU-RE-AFTER-ROOT RE/ ^[[:space:]]*[A-Z_][A-Z0-9_]*([[:space:]]*\.[[:space:]]*[A-Z_][A-Z0-9_]*)*[[:space:]]*[=,]/I ;

\ does the rest of the line match? Looks at the input without reading a token.
( regex -- bool )
: YU-LOOKING-AT?
    YU-TROUGH YU-LINE-LENGTH 1 0 REEXEC
    DUP <>0 IF
        XFREE
        TRUE
    ELSE
        DROP
        FALSE
    THEN
;

\ does an assignment without LET start at the current token?
( -- bool )
: YU-ASSIGNMENT?
    YU-TOK-TYPE @ YU-TT-IDENT = IF
        YU-RE-AFTER-NAME YU-LOOKING-AT?
    ELSE
        YU-TOK-ID @ YU-OP::: = IF
            YU-RE-AFTER-ROOT YU-LOOKING-AT?
        ELSE
            FALSE
        THEN
    THEN
;

\ a variable to be assigned to
( -- node )
: YU-P-TARGET
    YU-NAME? YU-TOK-ID @ YU-OP::: = OR IF
        YU-P-REF
        DUP YU-ASTN-TYPE + @ YU-NT-NAME <> IF
            Z" a variable name" YU-SYNTAX-ERROR
        THEN
    ELSE
        Z" a variable name" YU-SYNTAX-ERROR
        YU-NT-ERROR 0 YU-ASTN-CREATE
    THEN
;

\ are the values of an assignment a single call?
( node -- node bool )
: YU-HAS-ONE-CALL?
    DUP YU-ASTN-NUM-BR + @ OVER YU-ASTN-DATA + @ 1+ = IF
        DUP DUP YU-ASTN-DATA + @ YU-BRANCH YU-ASTN-TYPE + @ YU-NT-CALL =
    ELSE
        FALSE
    THEN
;

\ assignment := [ 'LET' ] target { ',' target } '=' expr { ',' expr } .
( -- node )
: YU-P-ASSIGN
    YU-TOK-ID @ YU-KW:LET = IF
        YU-NEXT-TOKEN
    THEN
    YU-NT-ASSIGN 0 YU-ASTN-CREATE
    BEGIN
        YU-P-TARGET YU-ADD
        YU-COMMA? NOT
    UNTIL
    DUP YU-ASTN-NUM-BR + @ OVER YU-ASTN-DATA + !
    YU-OP:= YU-EXPECT
    BEGIN
        YU-SUBEXPR YU-ADD
        YU-COMMA? NOT
    UNTIL
    DUP YU-ASTN-NUM-BR + @ OVER YU-ASTN-DATA + @ 2 * <> IF
        \ a single call can give several values
        YU-HAS-ONE-CALL? NOT IF
            Z" as many values as variables" YU-SYNTAX-ERROR
        THEN
    THEN
;

\ Statements can contain statements, so they call YU-P-STATEMENT through this.
VARIABLE YU-STMT-CFA

( -- node )
: YU-SUBSTMT
    YU-STMT-CFA @ RUNCODE
;

: YU-EXPECT-EOL
    YU-AT-END? NOT IF
        Z" end of line" YU-SYNTAX-ERROR
    THEN
;

\ does the current token end a block?
( -- bool )
: YU-BLOCK-END?
    YU-TOK-TYPE @ YU-TT-EOF =
    YU-TOK-ID @ YU-KW:ELSE = OR
    YU-TOK-ID @ YU-KW:ENDIF = OR
    YU-TOK-ID @ YU-KW:WEND = OR
    YU-TOK-ID @ YU-KW:END = OR
;

\ read the lines following the current one, up to the one which ends the block
( -- node )
: YU-P-BLOCK
    YU-NT-BLOCK 0 YU-ASTN-CREATE
    BEGIN
        YU-NEXT-TOKEN
        \ each line can report an error of its own
        FALSE YU-FAILED !
        YU-BLOCK-END? NOT
    WHILE
        YU-TOK-TYPE @ YU-TT-NEWLINE <> IF
            YU-SUBSTMT YU-ADD
        THEN
    REPEAT
;

\ if := 'IF' expr EOL block [ 'ELSE' EOL block ] 'ENDIF' .
( -- node )
: YU-P-IF
    YU-NEXT-TOKEN
    YU-NT-IF 0 YU-ASTN-CREATE
    YU-SUBEXPR YU-ADD
    YU-EXPECT-EOL
    YU-P-BLOCK YU-ADD
    YU-TOK-ID @ YU-KW:ELSE = IF
        YU-NEXT-TOKEN
        YU-EXPECT-EOL
        YU-P-BLOCK YU-ADD
    THEN
    YU-KW:ENDIF YU-EXPECT
    YU-EXPECT-EOL
;

\ while := 'WHILE' expr EOL block 'WEND' .
( -- node )
: YU-P-WHILE
    YU-NEXT-TOKEN
    YU-NT-WHILE 0 YU-ASTN-CREATE
    YU-SUBEXPR YU-ADD
    YU-EXPECT-EOL
    YU-P-BLOCK YU-ADD
    YU-KW:WEND YU-EXPECT
    YU-EXPECT-EOL
;

\ forever := ( 'FOR' ( 'EVER' | 'FOREVER' ) | 'FOREVER' ) EOL block end .
\ for := 'FOR' target '=' expr ( 'TO' | 'DOWNTO' ) expr [ 'STEP' expr ] EOL
\        block end .
\ end := 'END' [ 'FOR' ] .
( keyword -- )
: YU-P-END
    YU-KW:END YU-EXPECT
    DUP YU-TOK-ID @ = IF
        YU-NEXT-TOKEN
    THEN
    DROP
    YU-EXPECT-EOL
;

( -- node )
: YU-P-FOREVER
    YU-NEXT-TOKEN
    YU-NT-FOREVER 0 YU-ASTN-CREATE
    YU-EXPECT-EOL
    YU-P-BLOCK YU-ADD
    YU-KW:FOR YU-P-END
;

( -- node )
: YU-P-COUNTED-FOR
    YU-NT-FOR 0 YU-ASTN-CREATE
    YU-P-TARGET YU-ADD
    YU-OP:= YU-EXPECT
    YU-SUBEXPR YU-ADD
    YU-TOK-ID @ YU-KW:DOWNTO = IF
        YU-KW:DOWNTO OVER YU-ASTN-DATA + !
        YU-NEXT-TOKEN
    ELSE
        YU-KW:TO OVER YU-ASTN-DATA + !
        YU-KW:TO YU-EXPECT
    THEN
    YU-SUBEXPR YU-ADD
    YU-TOK-ID @ YU-KW:STEP = IF
        YU-NEXT-TOKEN
        YU-SUBEXPR YU-ADD
    ELSE
        YU-NT-NUMBER Z" 1" DUP ZSTRLEN ZSTRCRT YU-ASTN-CREATE YU-ADD
    THEN
    YU-EXPECT-EOL
    YU-P-BLOCK YU-ADD
    YU-KW:FOR YU-P-END
;

( -- node )
: YU-P-FOR
    YU-NEXT-TOKEN
    YU-TOK-ID @ DUP YU-KW:EVER = SWAP YU-KW:FOREVER = OR IF
        YU-P-FOREVER
    ELSE
        YU-P-COUNTED-FOR
    THEN
;

\ BREAK, CONTINUE or AGAIN
( type -- node )
: YU-P-JUMP
    0 YU-ASTN-CREATE
    YU-NEXT-TOKEN
    YU-EXPECT-EOL
;

\ a name, which may be qualified
( -- zaddr )
: YU-P-NAME
    YU-P-SEGMENT
    BEGIN
        YU-TOK-ID @ YU-OP:. =
    WHILE
        YU-TOK-TAKE YU-NEXT-TOKEN YU-ZCAT
        YU-P-SEGMENT YU-ZCAT
    REPEAT
;

\ param := identifier [ '=' expr ] .
( -- node )
: YU-P-PARAM
    YU-TOK-TYPE @ YU-TT-IDENT = IF
        YU-NT-PARAM YU-LEAF
        YU-TOK-ID @ YU-OP:= = IF
            YU-NEXT-TOKEN
            YU-SUBEXPR YU-ADD
        THEN
    ELSE
        Z" a parameter name" YU-SYNTAX-ERROR
        YU-NT-ERROR 0 YU-ASTN-CREATE
    THEN
;

\ function := 'FUNCTION' name '(' [ param { ',' param } ] ')' EOL block
\             'END' [ 'FUNCTION' ] .
( -- node )
: YU-P-FUNCTION
    YU-NEXT-TOKEN
    YU-NT-FUNCTION YU-P-NAME YU-ASTN-CREATE
    YU-OP:( YU-EXPECT
    YU-TOK-ID @ YU-OP:) <> IF
        BEGIN
            YU-P-PARAM YU-ADD
            YU-COMMA? NOT
        UNTIL
    THEN
    YU-OP:) YU-EXPECT
    YU-EXPECT-EOL
    YU-P-BLOCK YU-ADD
    YU-KW:FUNCTION YU-P-END
;

\ result := 'RESULT' [ expr { ',' expr } ] .
( -- node )
: YU-P-RESULT
    YU-NEXT-TOKEN
    YU-NT-RESULT 0 YU-ASTN-CREATE
    YU-AT-END? NOT IF
        BEGIN
            YU-SUBEXPR YU-ADD
            YU-COMMA? NOT
        UNTIL
    THEN
    YU-EXPECT-EOL
;

\ an assignment, or else an expression, making up the rest of the line
( -- node )
: YU-P-SIMPLE
    YU-TOK-ID @ YU-KW:LET = IF
        TRUE
    ELSE
        YU-ASSIGNMENT?
    THEN
    IF
        YU-P-ASSIGN
    ELSE
        YU-SUBEXPR
    THEN
    YU-EXPECT-EOL
;

\ one statement, leaving the end of its last line as the current token
( -- node )
: YU-P-STATEMENT
    YU-TOK-LINE @
    ( line )
    YU-TOK-ID @ YU-KW:IF = IF
        YU-P-IF
    ELSE
        YU-TOK-ID @ YU-KW:WHILE = IF
            YU-P-WHILE
        ELSE YU-TOK-ID @ YU-KW:FOR = IF
            YU-P-FOR
        ELSE YU-TOK-ID @ YU-KW:FOREVER = IF
            YU-P-FOREVER
        ELSE YU-TOK-ID @ YU-KW:BREAK = IF
            YU-NT-BREAK YU-P-JUMP
        ELSE YU-TOK-ID @ YU-KW:CONTINUE = IF
            YU-NT-CONTINUE YU-P-JUMP
        ELSE YU-TOK-ID @ YU-KW:AGAIN = IF
            YU-NT-AGAIN YU-P-JUMP
        ELSE YU-TOK-ID @ YU-KW:FUNCTION = IF
            YU-P-FUNCTION
        ELSE YU-TOK-ID @ YU-KW:RESULT = IF
            YU-P-RESULT
        ELSE
            YU-P-SIMPLE
        THEN THEN THEN THEN THEN THEN THEN THEN
    THEN
    ( line child )
    SWAP YU-NT-STMT SWAP YU-ASTN-CREATE
    SWAP YU-ADD
;

'CFA YU-P-STATEMENT YU-STMT-CFA !

\ parse a statement starting at the current token
\ returns 0 after a syntax error
( -- node )
: YU-PARSE-STATEMENT
    FALSE YU-FAILED !
    FALSE YU-HAD-ERROR !
    YU-P-STATEMENT
    YU-HAD-ERROR @ IF
        YU-TREE-FREE
        0
    THEN
;

\ Runtime
\ A value is two cells on the stack: the value and, on top of it, its type.
\ Strings are NUL-terminated heap blocks, and whoever holds such a value owns
\ it: operators free their operands, and reading a variable copies it.

\ value types
1 CONSTANT YU-VT-INT
2 CONSTANT YU-VT-FLOAT
3 CONSTANT YU-VT-STRING

\ set after a runtime error, until the next call of YU-RUN
VARIABLE YU-RUN-FAILED
\ line of the code being compiled or run
VARIABLE YU-RUN-LINE

( zaddr -- )
: YU-RUN-ERROR
    YU-RUN-FAILED @ IF
        DROP
        EXIT
    THEN
    TRUE YU-RUN-FAILED !
    ." error in line " YU-RUN-LINE @ YU-PRINT-NUM ." : " Z. LF
;

\ operands and result of the current operator
VARIABLE YU-A
VARIABLE YU-TA
VARIABLE YU-B
VARIABLE YU-TB
VARIABLE YU-R
VARIABLE YU-TR

( n -- )
: YU-INT! YU-R ! YU-VT-INT YU-TR ! ;
( f -- )
: YU-FLOAT! YU-R ! YU-VT-FLOAT YU-TR ! ;
( zaddr -- )
: YU-STRING! YU-R ! YU-VT-STRING YU-TR ! ;

( a ta b tb -- )
: YU-BINARY-IN
    YU-TB ! YU-B ! YU-TA ! YU-A !
    \ the result after an error
    0 YU-INT!
;

( a ta -- )
: YU-UNARY-IN
    0 YU-VT-INT YU-BINARY-IN
;

\ free the operands and return the result
( -- r tr )
: YU-OUT
    YU-TA @ YU-VT-STRING = IF YU-A @ XFREE THEN
    YU-TB @ YU-VT-STRING = IF YU-B @ XFREE THEN
    YU-R @ YU-TR @
;

( -- bool )
: YU-INTS? YU-TA @ YU-VT-INT = YU-TB @ YU-VT-INT = AND ;
: YU-NUMBERS? YU-TA @ YU-VT-STRING <> YU-TB @ YU-VT-STRING <> AND ;
: YU-STRINGS? YU-TA @ YU-VT-STRING = YU-TB @ YU-VT-STRING = AND ;

\ the operands as floats
( -- f )
: YU-AF YU-A @ YU-TA @ YU-VT-INT = IF I2F THEN ;
: YU-BF YU-B @ YU-TB @ YU-VT-INT = IF I2F THEN ;

( a ta b tb -- r tr )
: YU-R+
    YU-BINARY-IN
    YU-INTS? IF
        YU-A @ YU-B @ + YU-INT!
    ELSE
        YU-NUMBERS? IF
            YU-AF YU-BF F+ YU-FLOAT!
        ELSE
            YU-STRINGS? IF
                YU-A @ YU-B @ YU-ZCAT YU-STRING!
                \ YU-ZCAT has freed the operands
                0 YU-TA ! 0 YU-TB !
            ELSE
                Z" + needs two numbers or two strings" YU-RUN-ERROR
            THEN
        THEN
    THEN
    YU-OUT
;

( a ta b tb -- r tr )
: YU-R-
    YU-BINARY-IN
    YU-INTS? IF
        YU-A @ YU-B @ - YU-INT!
    ELSE
        YU-NUMBERS? IF
            YU-AF YU-BF F- YU-FLOAT!
        ELSE
            Z" - needs two numbers" YU-RUN-ERROR
        THEN
    THEN
    YU-OUT
;

( a ta b tb -- r tr )
: YU-R*
    YU-BINARY-IN
    YU-INTS? IF
        YU-A @ YU-B @ * YU-INT!
    ELSE
        YU-NUMBERS? IF
            YU-AF YU-BF F* YU-FLOAT!
        ELSE
            Z" * needs two numbers" YU-RUN-ERROR
        THEN
    THEN
    YU-OUT
;

\ integers give an integer if there is no remainder, else a float
( a ta b tb -- r tr )
: YU-R/
    YU-BINARY-IN
    YU-NUMBERS? UNLESS
        Z" / needs two numbers" YU-RUN-ERROR
    ELSE
        YU-BF 0.0 FCOMP =0 IF
            Z" division by zero" YU-RUN-ERROR
        ELSE
            YU-INTS? IF
                \ dividing by -1 is done apart, as idiv can't do all of it
                YU-B @ -1 = IF
                    YU-A @ NEG YU-INT!
                ELSE
                    YU-A @ YU-B @ MOD =0 IF
                        YU-A @ YU-B @ / YU-INT!
                    ELSE
                        YU-AF YU-BF F/ YU-FLOAT!
                    THEN
                THEN
            ELSE
                YU-AF YU-BF F/ YU-FLOAT!
            THEN
        THEN
    THEN
    YU-OUT
;

( a ta b tb -- r tr )
: YU-RMOD
    YU-BINARY-IN
    YU-NUMBERS? UNLESS
        Z" MOD needs two numbers" YU-RUN-ERROR
    ELSE
        YU-BF 0.0 FCOMP =0 IF
            Z" division by zero" YU-RUN-ERROR
        ELSE
            YU-INTS? IF
                YU-B @ -1 <> IF
                    YU-A @ YU-B @ MOD YU-INT!
                THEN
            ELSE
                YU-AF YU-BF FMOD YU-FLOAT!
            THEN
        THEN
    THEN
    YU-OUT
;

\ integer power by repeated squaring, for exponents of 0 and above
( base exponent -- result )
: YU-IPOW
    1
    ( base exp result )
    BEGIN
        OVER >0
    WHILE
        OVER 1 AND <>0 IF
            3 PICK *
        THEN
        SWAP 2 U/ SWAP
        ROT DUP * -3 ROLL
    REPEAT
    ( base exp result )
    -3 ROLL 2DROP
;

( -- )
: YU-FLOAT-POWER
    YU-AF 0.0 FCOMP =0 YU-BF 0.0 FCOMP -1 = AND IF
        Z" division by zero" YU-RUN-ERROR
    ELSE
        YU-AF 0.0 FCOMP -1 = YU-BF FRNDINT YU-BF FCOMP <>0 AND IF
            Z" a negative number needs a whole exponent" YU-RUN-ERROR
        ELSE
            YU-AF YU-BF FPOW YU-FLOAT!
        THEN
    THEN
;

( a ta b tb -- r tr )
: YU-R**
    YU-BINARY-IN
    YU-NUMBERS? UNLESS
        Z" ** needs two numbers" YU-RUN-ERROR
    ELSE
        YU-INTS? YU-B @ >=0 AND IF
            YU-A @ YU-B @ YU-IPOW YU-INT!
        ELSE
            YU-FLOAT-POWER
        THEN
    THEN
    YU-OUT
;

( a ta b tb -- r tr )
: YU-RAND
    YU-BINARY-IN
    YU-INTS? IF
        YU-A @ YU-B @ AND YU-INT!
    ELSE
        Z" AND needs two integers" YU-RUN-ERROR
    THEN
    YU-OUT
;

( a ta b tb -- r tr )
: YU-RNAND
    YU-BINARY-IN
    YU-INTS? IF
        YU-A @ YU-B @ NAND YU-INT!
    ELSE
        Z" NAND needs two integers" YU-RUN-ERROR
    THEN
    YU-OUT
;

( a ta b tb -- r tr )
: YU-ROR
    YU-BINARY-IN
    YU-INTS? IF
        YU-A @ YU-B @ OR YU-INT!
    ELSE
        Z" OR needs two integers" YU-RUN-ERROR
    THEN
    YU-OUT
;

( a ta b tb -- r tr )
: YU-RNOR
    YU-BINARY-IN
    YU-INTS? IF
        YU-A @ YU-B @ NOR YU-INT!
    ELSE
        Z" NOR needs two integers" YU-RUN-ERROR
    THEN
    YU-OUT
;

( a ta b tb -- r tr )
: YU-RXOR
    YU-BINARY-IN
    YU-INTS? IF
        YU-A @ YU-B @ XOR YU-INT!
    ELSE
        Z" XOR needs two integers" YU-RUN-ERROR
    THEN
    YU-OUT
;

( a ta b tb -- r tr )
: YU-RXNOR
    YU-BINARY-IN
    YU-INTS? IF
        YU-A @ YU-B @ XNOR YU-INT!
    ELSE
        Z" XNOR needs two integers" YU-RUN-ERROR
    THEN
    YU-OUT
;

\ shift by repeated multiplication or division by 2
( n count -- n )
: YU-SHL
    DUP 64 U>= IF 2DROP 0 EXIT THEN
    BEGIN DUP >0 WHILE SWAP 2 * SWAP 1- REPEAT
    DROP
;

( n count -- n )
: YU-SHR
    DUP 64 U>= IF 2DROP 0 EXIT THEN
    BEGIN DUP >0 WHILE SWAP 2 U/ SWAP 1- REPEAT
    DROP
;

( a ta b tb -- r tr )
: YU-RLSH
    YU-BINARY-IN
    YU-INTS? IF
        YU-A @ YU-B @ YU-SHL YU-INT!
    ELSE
        Z" LSH needs two integers" YU-RUN-ERROR
    THEN
    YU-OUT
;

( a ta b tb -- r tr )
: YU-RRSH
    YU-BINARY-IN
    YU-INTS? IF
        YU-A @ YU-B @ YU-SHR YU-INT!
    ELSE
        Z" RSH needs two integers" YU-RUN-ERROR
    THEN
    YU-OUT
;

\ compare two strings byte by byte: -1 less, 0 equal, 1 greater
VARIABLE YU-CMP-RESULT

( a b -- r )
: YU-STRCMP
    BEGIN
        OVER C@ OVER C@
        ( a b ca cb )
        OVER <>0 3 PICK 3 PICK = AND
    WHILE
        2DROP
        1+ SWAP 1+ SWAP
    REPEAT
    ( a b ca cb )
    2DUP < IF
        -1
    ELSE
        2DUP > IF 1 ELSE 0 THEN
    THEN
    YU-CMP-RESULT !
    2DROP 2DROP
    YU-CMP-RESULT @
;

\ compare the operands: -1 less, 0 equal, 1 greater, -2 unordered
( -- r )
: YU-COMPARE
    YU-INTS? IF
        YU-A @ YU-B @ < IF
            -1
        ELSE
            YU-A @ YU-B @ > IF 1 ELSE 0 THEN
        THEN
        EXIT
    THEN
    YU-NUMBERS? IF
        YU-AF YU-BF FCOMP
        EXIT
    THEN
    YU-STRINGS? IF
        YU-A @ YU-B @ YU-STRCMP
        EXIT
    THEN
    Z" can't compare a number with a string" YU-RUN-ERROR
    -2
;

( a ta b tb -- r tr )
: YU-R=
    YU-BINARY-IN
    YU-COMPARE
    ( r )
    =0 YU-INT!
    YU-OUT
;

( a ta b tb -- r tr )
: YU-R<>
    YU-BINARY-IN
    YU-COMPARE
    ( r )
    <>0 YU-INT!
    YU-OUT
;

( a ta b tb -- r tr )
: YU-R<
    YU-BINARY-IN
    YU-COMPARE
    ( r )
    -1 = YU-INT!
    YU-OUT
;

( a ta b tb -- r tr )
: YU-R>
    YU-BINARY-IN
    YU-COMPARE
    ( r )
    1 = YU-INT!
    YU-OUT
;

( a ta b tb -- r tr )
: YU-R<=
    YU-BINARY-IN
    YU-COMPARE
    ( r )
    DUP -1 = SWAP =0 OR YU-INT!
    YU-OUT
;

( a ta b tb -- r tr )
: YU-R>=
    YU-BINARY-IN
    YU-COMPARE
    ( r )
    DUP 1 = SWAP =0 OR YU-INT!
    YU-OUT
;

( a ta -- r tr )
: YU-U-
    YU-UNARY-IN
    YU-TA @ YU-VT-INT = IF
        YU-A @ NEG YU-INT!
    ELSE
        YU-TA @ YU-VT-FLOAT = IF
            YU-A @ FNEG YU-FLOAT!
        ELSE
            Z" - needs a number" YU-RUN-ERROR
        THEN
    THEN
    YU-OUT
;

( a ta -- r tr )
: YU-UNOT
    YU-UNARY-IN
    YU-TA @ YU-VT-INT = IF
        YU-A @ NOT YU-INT!
    ELSE
        Z" NOT needs an integer" YU-RUN-ERROR
    THEN
    YU-OUT
;

( zaddr -- copy )
: YU-STRDUP DUP ZSTRLEN ZSTRCRT ;

\ the value of a string literal
( zaddr -- copy type )
: YU-STRING-LIT YU-STRDUP YU-VT-STRING ;

\ Variables, kept in a list of nodes: next, name, value, type. Names are stored
\ in upper case, so their case doesn't matter.
VARIABLE YU-VARS
0 YU-VARS !

\ convert a string to upper case in place
( zaddr -- )
: YU-UPCASE
    BEGIN
        DUP C@ <>0
    WHILE
        DUP C@ >UPPER OVER C!
        1+
    REPEAT
    DROP
;

( value type -- )
: YU-DROP-VALUE
    YU-VT-STRING = IF XFREE ELSE DROP THEN
;

\ Lists of variables and functions share their first two cells: next and name.
( zname listhead -- node )
: YU-FIND-IN
    @
    BEGIN
        ( zname node )
        DUP <>0 IF
            2DUP 8 + @ YU-STRCMP <>0
        ELSE
            FALSE
        THEN
    WHILE
        @
    REPEAT
    SWAP DROP
;

\ set a variable in a list; it takes over a string value
VARIABLE YU-VAR-NAME
VARIABLE YU-VAR-NODE
VARIABLE YU-VAR-LIST

( value type zname listhead -- )
: YU-SET-IN
    YU-VAR-LIST !
    YU-STRDUP YU-VAR-NAME !
    YU-VAR-NAME @ YU-UPCASE
    YU-VAR-NAME @ YU-VAR-LIST @ YU-FIND-IN YU-VAR-NODE !
    YU-VAR-NODE @ =0 IF
        4 YU-CELLS-ALLOC YU-VAR-NODE !
        YU-VAR-LIST @ @ YU-VAR-NODE @ !
        YU-VAR-NAME @ YU-VAR-NODE @ 8 + !
        YU-VAR-NODE @ YU-VAR-LIST @ !
    ELSE
        YU-VAR-NAME @ XFREE
        YU-VAR-NODE @ 24 + @ YU-VT-STRING = IF
            YU-VAR-NODE @ 16 + @ XFREE
        THEN
    THEN
    ( value type )
    YU-VAR-NODE @ 24 + !
    YU-VAR-NODE @ 16 + !
;

\ set a global variable
( value type zname -- )
: YU-SETVAR
    YU-VARS YU-SET-IN
;

( list -- )
: YU-FREE-VARS
    BEGIN
        DUP <>0
    WHILE
        ( node )
        DUP @ SWAP
        ( next node )
        DUP 24 + @ YU-VT-STRING = IF
            DUP 16 + @ XFREE
        THEN
        DUP 8 + @ XFREE
        XFREE
    REPEAT
    DROP
;

\ Variables of the running function, if any
VARIABLE YU-LOCALS
0 YU-LOCALS !
VARIABLE YU-IN-FN
FALSE YU-IN-FN !

( zname -- bool )
: YU-QUALIFIED?
    BEGIN
        DUP C@ <>0 OVER C@ 46 <> AND
    WHILE
        1+
    REPEAT
    C@ 46 =
;

\ the list in which a variable is set: qualified names are always global
( zname -- listhead )
: YU-SCOPE
    YU-IN-FN @ IF
        YU-QUALIFIED? IF YU-VARS ELSE YU-LOCALS THEN
    ELSE
        DROP YU-VARS
    THEN
;

( zname -- value type )
: YU-LOAD
    DUP DUP YU-SCOPE YU-FIND-IN
    ( zname node )
    DUP =0 IF
        \ not a local variable: try the global one
        DROP DUP YU-VARS YU-FIND-IN
    THEN
    DUP =0 IF
        DROP
        YU-RUN-FAILED @ UNLESS
            TRUE YU-RUN-FAILED !
            ." error in line " YU-RUN-LINE @ YU-PRINT-NUM
            ." : variable " Z. ."  is not set" LF
        ELSE
            DROP
        THEN
        0 YU-VT-INT
        EXIT
    THEN
    SWAP DROP
    ( node )
    DUP 16 + @ SWAP 24 + @
    DUP YU-VT-STRING = IF
        SWAP YU-STRDUP SWAP
    THEN
;

\ assign to a variable, unless there was an error on the way
( value type zname -- )
: YU-STORE
    YU-RUN-FAILED @ IF
        DROP YU-DROP-VALUE
    ELSE
        DUP YU-SCOPE YU-SET-IN
    THEN
;

( value type -- )
: YU-PRINT-VALUE
    DUP YU-VT-INT = IF
        DROP .
    ELSE
        YU-VT-FLOAT = IF
            F.
        ELSE
            DUP Z. XFREE
        THEN
    THEN
;

\ set the line reported by runtime errors
( line -- )
: YU-SET-LINE YU-RUN-LINE ! ;

\ print the value of an expression statement, unless there was an error
( value type -- )
: YU-PRINT-STMT
    YU-RUN-FAILED @ IF
        YU-DROP-VALUE
    ELSE
        YU-PRINT-VALUE LF
    THEN
;

\ is a condition false? Also true after an error, so that loops end.
( value type -- flag )
: YU-IS-FALSE?
    YU-RUN-FAILED @ IF
        YU-DROP-VALUE
        TRUE
        EXIT
    THEN
    DUP YU-VT-STRING = IF
        YU-DROP-VALUE
        Z" a condition needs a number" YU-RUN-ERROR
        TRUE
        EXIT
    THEN
    YU-VT-FLOAT = IF
        0.0 FCOMP =0
    ELSE
        =0
    THEN
;

\ FOR loops keep the limit and the increment on the stack, as two values
VARIABLE YU-FOR-NAME
VARIABLE YU-FOR-DOWN
VARIABLE YU-FOR-UP

\ check the values of a FOR loop and set its variable to the start value
( start ts limit tl step tp downto zname -- limit tl increment ti )
: YU-FOR-PREP
    YU-FOR-NAME !
    YU-FOR-DOWN !
    DUP YU-VT-STRING =
    ( start ts limit tl step tp flag )
    4 PICK YU-VT-STRING = OR 6 PICK YU-VT-STRING = OR IF
        Z" FOR needs numbers" YU-RUN-ERROR
        YU-DROP-VALUE YU-DROP-VALUE YU-DROP-VALUE
        0 YU-VT-INT 0 YU-VT-INT
        EXIT
    THEN
    2DUP 0 YU-VT-INT YU-R= DROP IF
        Z" STEP can't be zero" YU-RUN-ERROR
    THEN
    YU-FOR-DOWN @ IF
        YU-U-
    THEN
    6 ROLL 6 ROLL
    YU-FOR-NAME @ YU-STORE
;

\ is the loop finished?
( limit tl increment ti zname -- limit tl increment ti bool )
: YU-FOR-TEST
    YU-FOR-NAME !
    YU-RUN-FAILED @ IF
        TRUE
        EXIT
    THEN
    2DUP 0 YU-VT-INT YU-R> DROP YU-FOR-UP !
    YU-FOR-NAME @ YU-LOAD
    ( limit tl inc ti value type )
    6 PICK 6 PICK
    YU-FOR-UP @ IF YU-R<= ELSE YU-R>= THEN
    DROP =0
;

\ add the increment to the variable
( limit tl increment ti zname -- limit tl increment ti )
: YU-FOR-NEXT
    DUP YU-LOAD
    ( limit tl inc ti zname value type )
    DUP YU-VT-STRING = IF
        Z" the FOR variable must be a number" YU-RUN-ERROR
    THEN
    5 PICK 5 PICK YU-R+
    ROT YU-STORE
;

( -- bool )
: YU-HAS-FAILED? YU-RUN-FAILED @ ;

\ Results of a function. A call leaves its values on the stack, followed by
\ their number.
64 ARRAY YU-RESULTS
VARIABLE YU-NRESULTS
32 CONSTANT YU-MAX-VALUES

( value1 type1 ... valuen typen n -- )
: YU-DROP-RESULTS
    BEGIN
        DUP >0
    WHILE
        1- -3 ROLL YU-DROP-VALUE
    REPEAT
    DROP
;

( value1 type1 ... valuen typen n -- )
: YU-SET-RESULTS
    DUP YU-MAX-VALUES > IF
        YU-DROP-RESULTS
        0 YU-NRESULTS !
        Z" too many values" YU-RUN-ERROR
        EXIT
    THEN
    DUP YU-NRESULTS !
    BEGIN
        DUP >0
    WHILE
        1-
        ( value type i )
        DUP 2 * CELLS YU-RESULTS +
        ( value type i addr )
        ROT OVER 8 + !
        ROT SWAP !
    REPEAT
    DROP
;

( -- value1 type1 ... valuen typen n )
: YU-GET-RESULTS
    0
    BEGIN
        DUP YU-NRESULTS @ <
    WHILE
        DUP 2 * CELLS YU-RESULTS +
        ( i addr )
        DUP @ ROT ROT
        ( value i addr )
        8 + @ SWAP
        1+
    REPEAT
    DROP
    YU-NRESULTS @
;

\ an expression needs exactly one value
( ... n -- value type )
: YU-ONE-RESULT
    DUP 1 = IF
        DROP
        EXIT
    THEN
    DUP =0 IF
        Z" the function has no result" YU-RUN-ERROR
    ELSE
        Z" the function has more than one result" YU-RUN-ERROR
    THEN
    YU-DROP-RESULTS
    0 YU-VT-INT
;

\ as many values as there are variables to assign them to
( ... n wanted -- value1 type1 ... )
: YU-TAKE-RESULTS
    2DUP = IF
        2DROP
        EXIT
    THEN
    Z" the number of results doesn't match the variables" YU-RUN-ERROR
    SWAP YU-DROP-RESULTS
    BEGIN
        DUP >0
    WHILE
        0 YU-VT-INT ROT 1-
    REPEAT
    DROP
;

\ print the results of a call statement, one per line
( ... n -- )
: YU-PRINT-RESULTS
    YU-RUN-FAILED @ IF
        YU-DROP-RESULTS
        EXIT
    THEN
    YU-SET-RESULTS
    0
    BEGIN
        DUP YU-NRESULTS @ <
    WHILE
        DUP 2 * CELLS YU-RESULTS +
        DUP @ SWAP 8 + @
        YU-PRINT-VALUE LF
        1+
    REPEAT
    DROP
;

\ Built-in functions are FORTH words named YU-FN: and the function's name. They
\ take values and their number, and leave results in the same form.
( value1 type1 ... valuen typen n -- 0 )
: YU-FN:PRINT
    YU-SET-RESULTS
    0
    BEGIN
        DUP YU-NRESULTS @ <
    WHILE
        DUP 2 * CELLS YU-RESULTS +
        DUP @ SWAP 8 + @
        ( i value type )
        DUP YU-VT-STRING = IF
            YU-RUN-FAILED @ IF
                YU-DROP-VALUE
            ELSE
                YU-PRINT-VALUE
                \ numbers are followed by a space anyway
                DUP 1+ YU-NRESULTS @ < IF 32 EMIT THEN
            THEN
        ELSE
            YU-RUN-FAILED @ IF
                YU-DROP-VALUE
            ELSE
                YU-PRINT-VALUE
            THEN
        THEN
        1+
    REPEAT
    DROP
    YU-RUN-FAILED @ NOT IF LF THEN
    0
;

\ The arguments of a call: value, type, and name or 0
96 ARRAY YU-ARGV
VARIABLE YU-ARGC

( i -- addr )
: YU-ARG 3 * CELLS YU-ARGV + ;

( value1 type1 name1 ... valuen typen namen n -- )
: YU-POP-ARGS
    DUP YU-MAX-VALUES > IF
        BEGIN
            DUP >0
        WHILE
            1- SWAP DROP -3 ROLL YU-DROP-VALUE
        REPEAT
        YU-ARGC !
        Z" too many arguments" YU-RUN-ERROR
        EXIT
    THEN
    DUP YU-ARGC !
    BEGIN
        DUP >0
    WHILE
        1-
        ( value type name i )
        DUP YU-ARG
        ROT OVER 16 + !
        ( value type i addr )
        ROT OVER 8 + !
        ROT SWAP !
    REPEAT
    DROP
;

( -- )
: YU-DROP-ARGS
    BEGIN
        YU-ARGC @ >0
    WHILE
        YU-ARGC DECR
        YU-ARGC @ YU-ARG DUP @ SWAP 8 + @ YU-DROP-VALUE
    REPEAT
;

\ a runtime error naming something
( zname zbefore zafter -- )
: YU-NAMED-ERROR
    YU-RUN-FAILED @ IF
        2DROP DROP
        EXIT
    THEN
    TRUE YU-RUN-FAILED !
    ." error in line " YU-RUN-LINE @ YU-PRINT-NUM ." : "
    ROT ROT
    Z. Z. Z. LF
;

\ Functions, kept in a list of nodes: next, name, number of parameters,
\ parameters, body. A parameter is a name and the code of its default value or
\ 0. A block of code is the address of the code, and the strings it refers to as
\ a count and an array.
VARIABLE YU-FUNCTIONS
0 YU-FUNCTIONS !

VARIABLE YU-DEPTH
500 CONSTANT YU-MAX-DEPTH

( fn i -- addr )
: YU-PARAM 2 * CELLS SWAP 24 + @ + ;

VARIABLE YU-NEWLOCALS
VARIABLE YU-BIND-NAME

\ find the parameter for argument i; 0 after an error
( fn i -- fn zname )
: YU-PARAM-NAME
    DUP YU-ARG 16 + @
    ( fn i argname )
    DUP =0 IF
        DROP
        ( fn i )
        OVER 16 + @ OVER > IF
            OVER SWAP YU-PARAM @
        ELSE
            DROP
            DUP 8 + @ Z" too many arguments for " Z" " YU-NAMED-ERROR
            0
        THEN
        EXIT
    THEN
    YU-BIND-NAME !
    DROP
    ( fn )
    0
    BEGIN
        ( fn j )
        OVER 16 + @ OVER > IF
            2DUP YU-PARAM @ YU-BIND-NAME @ YU-STRCMP <>0
        ELSE
            FALSE
        THEN
    WHILE
        1+
    REPEAT
    ( fn j )
    OVER 16 + @ OVER > IF
        DROP YU-BIND-NAME @
    ELSE
        DROP
        YU-BIND-NAME @ Z" there is no argument called " Z" " YU-NAMED-ERROR
        0
    THEN
;

\ make the variables for the arguments of a call
( fn -- fn )
: YU-BIND
    0 YU-NEWLOCALS !
    0
    BEGIN
        ( fn i )
        DUP YU-ARGC @ <
    WHILE
        SWAP OVER
        ( i fn i )
        YU-PARAM-NAME
        ( i fn zname )
        DUP <>0 IF
            DUP YU-NEWLOCALS YU-FIND-IN <>0 IF
                Z" argument " Z"  is given twice" YU-NAMED-ERROR
                0
            THEN
        THEN
        ( i fn zname )
        ROT
        ( fn zname i )
        DUP YU-ARG DUP @ SWAP 8 + @
        ( fn zname i value type )
        4 PICK <>0 IF
            4 PICK YU-NEWLOCALS YU-SET-IN
        ELSE
            YU-DROP-VALUE
        THEN
        ( fn zname i )
        SWAP DROP
        1+
    REPEAT
    DROP
    0 YU-ARGC !
;

\ give the parameters without an argument their default values
( fn -- fn )
: YU-DEFAULTS
    0
    BEGIN
        ( fn j )
        OVER 16 + @ OVER >
    WHILE
        2DUP YU-PARAM
        ( fn j param )
        DUP @ YU-LOCALS YU-FIND-IN =0 IF
            DUP 8 + @ <>0 IF
                8 + @ @ RUNCODE
                ( fn j value type )
                4 PICK 4 PICK YU-PARAM @ YU-LOCALS YU-SET-IN
            ELSE
                @ Z" argument " Z"  is missing" YU-NAMED-ERROR
            THEN
        ELSE
            DROP
        THEN
        1+
    REPEAT
    DROP
;

\ The caller's variables and line are kept on the return stack.
( fn -- value1 type1 ... valuen typen n )
: YU-CALL-USER
    YU-DEPTH @ YU-MAX-DEPTH >= IF
        DROP YU-DROP-ARGS
        Z" calls are nested too deeply" YU-RUN-ERROR
        0
        EXIT
    THEN
    YU-BIND
    YU-LOCALS @ >R
    YU-IN-FN @ >R
    YU-RUN-LINE @ >R
    YU-NEWLOCALS @ YU-LOCALS !
    TRUE YU-IN-FN !
    YU-DEPTH INCR
    YU-DEFAULTS
    0 YU-NRESULTS !
    YU-RUN-FAILED @ UNLESS
        DUP 32 + @ @ RUNCODE
    THEN
    DROP
    YU-LOCALS @ YU-FREE-VARS
    YU-DEPTH DECR
    R> YU-RUN-LINE !
    R> YU-IN-FN !
    R> YU-LOCALS !
    YU-RUN-FAILED @ IF
        \ drop what the function may have returned
        YU-GET-RESULTS YU-DROP-RESULTS
        0 YU-NRESULTS !
        0
    ELSE
        YU-GET-RESULTS
    THEN
;

( zname -- value1 type1 ... valuen typen n )
: YU-CALL-BUILTIN
    0 YU-KWLEN !
    DUP ZSTRLEN 24 <= IF
        S" YU-FN:" YU-KW-APPEND
        DUP DUP ZSTRLEN YU-KW-APPEND
        YU-KWBUF YU-KWLEN @ FIND
    ELSE
        0
    THEN
    ( zname entry )
    DUP =0 IF
        DROP
        Z" function " Z"  is not defined" YU-NAMED-ERROR
        YU-DROP-ARGS
        0
        EXIT
    THEN
    ( zname entry )
    0
    BEGIN
        DUP YU-ARGC @ <
    WHILE
        DUP YU-ARG 16 + @ <>0 IF
            2DROP
            Z" " Z"  takes no named arguments" YU-NAMED-ERROR
            YU-DROP-ARGS
            0
            EXIT
        THEN
        1+
    REPEAT
    DROP
    SWAP DROP
    >CFA >R
    0
    BEGIN
        DUP YU-ARGC @ <
    WHILE
        DUP YU-ARG
        ( i addr )
        DUP @ ROT ROT
        8 + @ SWAP
        1+
    REPEAT
    DROP
    YU-ARGC @
    0 YU-ARGC !
    R> RUNCODE
;

\ call a function with the arguments on the stack
( value1 type1 name1 ... n zname -- value1 type1 ... valuem typem m )
: YU-INVOKE
    >R
    YU-POP-ARGS
    R>
    YU-RUN-FAILED @ IF
        DROP YU-DROP-ARGS
        0
        EXIT
    THEN
    DUP YU-FUNCTIONS YU-FIND-IN
    DUP <>0 IF
        SWAP DROP
        YU-CALL-USER
    ELSE
        DROP
        YU-CALL-BUILTIN
    THEN
;

\ marks the name of a named argument in the code
( zname -- zname )
: YU-ARG-NAME ;

\ Code generator
\ A tree is compiled into threaded code in a heap block, laid out like the body
\ of a colon definition, and run with RUNCODE.

\ set after an error, until the next call of YU-COMPILE
VARIABLE YU-GEN-FAILED

( zaddr -- )
: YU-GEN-ERROR
    YU-GEN-FAILED @ IF
        DROP
        EXIT
    THEN
    TRUE YU-GEN-FAILED !
    ." error in line " YU-RUN-LINE @ YU-PRINT-NUM ." : " Z. LF
;

\ growable arrays of cells: length, capacity, address
( v x -- )
: YU-VEC-PUSH
    SWAP
    ( x v )
    DUP @ OVER 8 + @ >= IF
        DUP 8 + @ 2 * 16 +
        ( x v capacity )
        2DUP SWAP 8 + !
        CELLS OVER 16 + @ SWAP XREALLOC
        OVER 16 + !
    THEN
    ( x v )
    DUP 16 + @ OVER @ CELLS +
    ( x v addr )
    ROT SWAP !
    INCR
;

\ the code, and the strings it refers to
3 ARRAY YU-CODE
0 YU-CODE !  0 YU-CODE 8 + !  0 YU-CODE 16 + !
3 ARRAY YU-OWNED
0 YU-OWNED !  0 YU-OWNED 8 + !  0 YU-OWNED 16 + !

( x -- )
: YU-EMIT-CELL YU-CODE SWAP YU-VEC-PUSH ;

\ code field addresses of the words the generator compiles
'CFA LIT CONSTANT YU-CFA-LIT
'CFA EXIT CONSTANT YU-CFA-EXIT
'CFA YU-STRING-LIT CONSTANT YU-CFA-STRING-LIT
'CFA YU-LOAD CONSTANT YU-CFA-LOAD
'CFA YU-STORE CONSTANT YU-CFA-STORE
'CFA YU-SET-LINE CONSTANT YU-CFA-SET-LINE
'CFA YU-PRINT-STMT CONSTANT YU-CFA-PRINT-STMT
'CFA YU-IS-FALSE? CONSTANT YU-CFA-IS-FALSE
'CFA JUMP CONSTANT YU-CFA-JUMP
'CFA ?JUMP CONSTANT YU-CFA-CONDJUMP
'CFA YU-FOR-PREP CONSTANT YU-CFA-FOR-PREP
'CFA YU-FOR-TEST CONSTANT YU-CFA-FOR-TEST
'CFA YU-FOR-NEXT CONSTANT YU-CFA-FOR-NEXT
'CFA YU-HAS-FAILED? CONSTANT YU-CFA-HAS-FAILED
'CFA 2DROP CONSTANT YU-CFA-2DROP
'CFA YU-INVOKE CONSTANT YU-CFA-INVOKE
'CFA YU-ARG-NAME CONSTANT YU-CFA-ARG-NAME
'CFA YU-ONE-RESULT CONSTANT YU-CFA-ONE-RESULT
'CFA YU-TAKE-RESULTS CONSTANT YU-CFA-TAKE-RESULTS
'CFA YU-SET-RESULTS CONSTANT YU-CFA-SET-RESULTS
'CFA YU-PRINT-RESULTS CONSTANT YU-CFA-PRINT-RESULTS
\ what the code field of a colon definition contains
'CFA YU-EMIT-CELL @ CONSTANT YU-CFA-DOCOL

\ compile a literal
( x -- )
: YU-EMIT-LIT
    YU-CFA-LIT YU-EMIT-CELL
    YU-EMIT-CELL
;

\ Jump targets are compiled as cell indices, as the code block moves while it
\ grows. YU-FIXUPS lists the cells to turn into addresses at the end.
3 ARRAY YU-FIXUPS
0 YU-FIXUPS !  0 YU-FIXUPS 8 + !  0 YU-FIXUPS 16 + !

\ compile a jump, returning the index of its target cell
( cfa -- index )
: YU-EMIT-JUMP
    YU-EMIT-CELL
    YU-CODE @
    0 YU-EMIT-CELL
    YU-FIXUPS OVER YU-VEC-PUSH
;

\ make the jump at the given index go to the given cell
( target index -- )
: YU-PATCH
    CELLS YU-CODE 16 + @ + !
;

\ make it go to the code compiled next
( index -- )
: YU-PATCH-HERE
    YU-CODE @ SWAP YU-PATCH
;

( -- )
: YU-RESOLVE-JUMPS
    BEGIN
        YU-FIXUPS @ >0
    WHILE
        YU-FIXUPS DECR
        YU-FIXUPS 16 + @ YU-FIXUPS @ CELLS + @
        ( index )
        CELLS YU-CODE 16 + @ +
        ( addr )
        DUP @ CELLS YU-CODE 16 + @ +
        SWAP !
    REPEAT
;

\ keep a heap string as long as the code, and compile its address
( zaddr -- )
: YU-EMIT-STRING
    YU-OWNED OVER YU-VEC-PUSH
    YU-EMIT-LIT
;

\ compile the runtime word for an operator: prefix and operator name
( node zprefix -- )
: YU-EMIT-OPERATOR
    0 YU-KWLEN !
    DUP ZSTRLEN YU-KW-APPEND
    YU-ASTN-DATA + @ YU-OPNAME DUP ZSTRLEN YU-KW-APPEND
    YU-KWBUF YU-KWLEN @ FIND >CFA YU-EMIT-CELL
;

\ Conversion of number literals
VARIABLE YU-NP
VARIABLE YU-NBASE
VARIABLE YU-NINT
VARIABLE YU-NFLOAT
VARIABLE YU-NFRAC
VARIABLE YU-NEXP
VARIABLE YU-NESIGN
VARIABLE YU-NISFLOAT
VARIABLE YU-NBIG

( -- char )
: YU-NCH YU-NP @ C@ >UPPER ;

( -- )
: YU-NSKIP YU-NP INCR ;

\ value of a digit, 99 if it isn't one
( char -- n )
: YU-DIGIT
    DUP 48 >= OVER 57 <= AND IF 48 - EXIT THEN
    DUP 65 >= OVER 90 <= AND IF 55 - EXIT THEN
    DROP 99
;

( -- bool )
: YU-NDIGIT? YU-NCH YU-DIGIT YU-NBASE @ < ;

\ read a digit of the mantissa
: YU-NMANTISSA
    YU-NCH YU-DIGIT
    ( d )
    YU-NINT @ 9223372036854775807 3 PICK - YU-NBASE @ / > IF
        TRUE YU-NBIG !
    ELSE
        YU-NINT @ YU-NBASE @ * OVER + YU-NINT !
    THEN
    I2F YU-NFLOAT @ YU-NBASE @ I2F F* F+ YU-NFLOAT !
    YU-NSKIP
;

\ convert the text of a number token
( zaddr -- value type )
: YU-NUMBER
    YU-NP !
    10 YU-NBASE !
    0 YU-NINT !  0.0 YU-NFLOAT !  0 YU-NFRAC !  0 YU-NEXP !
    1 YU-NESIGN !  FALSE YU-NISFLOAT !  FALSE YU-NBIG !
    YU-NCH 36 = IF 16 YU-NBASE ! YU-NSKIP THEN
    YU-NCH 37 = IF 2 YU-NBASE ! YU-NSKIP THEN
    YU-NCH 64 = IF 8 YU-NBASE ! YU-NSKIP THEN
    YU-NCH 35 = IF
        \ #base#digits
        YU-NSKIP
        0
        BEGIN
            YU-NCH YU-DIGIT 10 <
        WHILE
            10 * YU-NCH YU-DIGIT +
            100 UMOD
            YU-NSKIP
        REPEAT
        YU-NSKIP
        DUP 2 < OVER 36 > OR IF
            DROP
            Z" the base must be from 2 to 36" YU-GEN-ERROR
            10
        THEN
        YU-NBASE !
    THEN
    BEGIN YU-NDIGIT? WHILE YU-NMANTISSA REPEAT
    YU-NCH 46 = IF
        TRUE YU-NISFLOAT !
        YU-NSKIP
        BEGIN YU-NDIGIT? WHILE YU-NMANTISSA YU-NFRAC INCR REPEAT
    THEN
    \ exponent: E, or ' where E is a digit
    YU-NCH 69 = YU-NCH 39 = OR IF
        TRUE YU-NISFLOAT !
        YU-NSKIP
        YU-NCH 45 = IF -1 YU-NESIGN ! THEN
        YU-NCH 45 = YU-NCH 43 = OR IF YU-NSKIP THEN
        BEGIN
            YU-NDIGIT?
        WHILE
            YU-NEXP @ YU-NBASE @ * YU-NCH YU-DIGIT +
            DUP 100000 > IF DROP 100000 THEN
            YU-NEXP !
            YU-NSKIP
        REPEAT
    THEN
    YU-NCH <>0 IF
        Z" bad digit in number" YU-GEN-ERROR
    THEN
    YU-NISFLOAT @ IF
        \ scale by the exponent less the digits after the point
        YU-NEXP @ YU-NESIGN @ * YU-NFRAC @ -
        ( k )
        DUP <0 IF NEG THEN
        DUP 5000 > IF DROP 5000 THEN
        1.0
        ( k|k| power )
        BEGIN
            OVER >0
        WHILE
            YU-NBASE @ I2F F*
            SWAP 1- SWAP
        REPEAT
        SWAP DROP
        ( power )
        YU-NEXP @ YU-NESIGN @ * YU-NFRAC @ - <0 IF
            YU-NFLOAT @ SWAP F/
        ELSE
            YU-NFLOAT @ SWAP F*
        THEN
        YU-VT-FLOAT
    ELSE
        YU-NBIG @ IF
            Z" number too large" YU-GEN-ERROR
        THEN
        YU-NINT @ YU-VT-INT
    THEN
;

\ Conversion of string literals
VARIABLE YU-SP
VARIABLE YU-SOUT
VARIABLE YU-SLEN

( char -- )
: YU-SPUT
    DUP =0 IF
        Z" a string can't contain a NUL byte" YU-GEN-ERROR
    THEN
    YU-SOUT @ YU-SLEN @ + C!
    YU-SLEN INCR
;

\ read up to max digits of an escape sequence
( max base -- value )
: YU-SDIGITS
    0
    ( max base value )
    BEGIN
        3 PICK >0 YU-SP @ C@ >UPPER YU-DIGIT 4 PICK < AND
    WHILE
        OVER * YU-SP @ C@ >UPPER YU-DIGIT +
        ROT 1- -3 ROLL
        YU-SP INCR
    REPEAT
    -3 ROLL 2DROP
;

\ convert the escape sequence following a backslash
: YU-SESCAPE
    YU-SP @ C@
    YU-SP INCR
    ( char )
    DUP 120 = IF DROP 2 16 YU-SDIGITS YU-SPUT EXIT THEN
    DUP 98 = YU-SP @ C@ YU-DIGIT 2 < AND IF DROP 8 2 YU-SDIGITS YU-SPUT EXIT THEN
    DUP 48 >= OVER 55 <= AND IF
        DROP YU-SP DECR 3 8 YU-SDIGITS 255 AND YU-SPUT EXIT
    THEN
    DUP 97 = IF DROP 7 THEN
    DUP 98 = IF DROP 8 THEN
    DUP 101 = IF DROP 27 THEN
    DUP 116 = IF DROP 9 THEN
    DUP 114 = IF DROP 13 THEN
    DUP 110 = IF DROP 10 THEN
    YU-SPUT
;

\ convert a string token, with its quotes, to a new heap string
( zaddr -- zaddr )
: YU-UNQUOTE
    DUP ZSTRLEN XALLOC YU-SOUT !
    0 YU-SLEN !
    DUP ZSTRLEN
    ( zaddr len )
    OVER + 1-
    ( zaddr end )
    SWAP 1+ YU-SP !
    ( end )
    BEGIN
        YU-SP @ OVER U<
    WHILE
        YU-SP @ C@
        YU-SP INCR
        DUP 92 = IF
            DROP YU-SESCAPE
        ELSE
            YU-SPUT
        THEN
    REPEAT
    DROP
    0 YU-SOUT @ YU-SLEN @ + C!
    YU-SOUT @
;

\ YU-GEN is defined below. The statement words call it through this.
VARIABLE YU-GEN-CFA

( node -- )
: YU-SUBGEN
    YU-GEN-CFA @ RUNCODE
;

\ set while compiling a function
VARIABLE YU-IN-DEF
\ number of FOR loops around the current statement
VARIABLE YU-FOR-DEPTH

\ the name of a variable or function as used in code: upper case, without "::"
( zname -- copy )
: YU-VARNAME
    DUP C@ 58 = IF 2 + THEN
    YU-STRDUP DUP YU-UPCASE
;

\ compile a call, which leaves the results and their number
( node -- )
: YU-GEN-INVOKE
    FALSE 0
    BEGIN
        ( node named i )
        3 PICK YU-ASTN-NUM-BR + @ OVER >
    WHILE
        3 PICK OVER YU-BRANCH
        ( node named i arg )
        DUP YU-ASTN-TYPE + @ YU-NT-NAMEDARG = IF
            DUP 0 YU-BRANCH YU-SUBGEN
            YU-ASTN-DATA + @ YU-VARNAME YU-EMIT-STRING
            YU-CFA-ARG-NAME YU-EMIT-CELL
            SWAP DROP TRUE SWAP
        ELSE
            3 PICK IF
                Z" a positional argument can't follow a named one" YU-GEN-ERROR
            THEN
            YU-SUBGEN
            0 YU-EMIT-LIT
        THEN
        1+
    REPEAT
    ( node named i )
    YU-EMIT-LIT
    DROP
    YU-ASTN-DATA + @ YU-VARNAME YU-EMIT-STRING
    YU-CFA-INVOKE YU-EMIT-CELL
;

( node -- )
: YU-GEN-RESULT
    YU-IN-DEF @ =0 IF
        DROP
        Z" RESULT is only allowed in a function" YU-GEN-ERROR
        EXIT
    THEN
    DUP YU-ASTN-NUM-BR + @ 1 = IF
        DUP 0 YU-BRANCH YU-ASTN-TYPE + @ YU-NT-CALL =
    ELSE
        FALSE
    THEN
    IF
        \ pass on all results of a single call
        0 YU-BRANCH YU-GEN-INVOKE
    ELSE
        0
        BEGIN
            ( node i )
            OVER YU-ASTN-NUM-BR + @ OVER >
        WHILE
            2DUP YU-BRANCH YU-SUBGEN
            1+
        REPEAT
        YU-EMIT-LIT
        DROP
    THEN
    YU-CFA-SET-RESULTS YU-EMIT-CELL
    \ remove what the surrounding FOR loops keep on the stack
    YU-FOR-DEPTH @
    BEGIN
        DUP >0
    WHILE
        YU-CFA-2DROP YU-EMIT-CELL
        YU-CFA-2DROP YU-EMIT-CELL
        1-
    REPEAT
    DROP
    YU-CFA-EXIT YU-EMIT-CELL
;

\ compile a condition and a jump taken when it's false, returning the index of
\ the target cell
( node -- index )
: YU-GEN-CONDITION
    0 YU-BRANCH YU-SUBGEN
    YU-CFA-IS-FALSE YU-EMIT-CELL
    YU-CFA-CONDJUMP YU-EMIT-JUMP
;

( node -- )
: YU-GEN-IF
    DUP YU-GEN-CONDITION
    ( node jump )
    OVER 1 YU-BRANCH YU-SUBGEN
    OVER YU-ASTN-NUM-BR + @ 2 > IF
        ( node jump )
        YU-CFA-JUMP YU-EMIT-JUMP
        ( node jump end )
        SWAP YU-PATCH-HERE
        ( node end )
        SWAP 2 YU-BRANCH YU-SUBGEN
        YU-PATCH-HERE
    ELSE
        YU-PATCH-HERE
        DROP
    THEN
;

\ BREAK and CONTINUE are forward jumps, patched when their loop is complete.
\ These list the target cells which are still open.
3 ARRAY YU-BREAKS
0 YU-BREAKS !  0 YU-BREAKS 8 + !  0 YU-BREAKS 16 + !
3 ARRAY YU-CONTINUES
0 YU-CONTINUES !  0 YU-CONTINUES 8 + !  0 YU-CONTINUES 16 + !
VARIABLE YU-LOOP-DEPTH

\ patch the jumps listed after the first "base" ones, and remove them
( target base list -- )
: YU-PATCH-ALL
    BEGIN
        DUP @ 3 PICK >
    WHILE
        DUP DECR
        DUP 16 + @ OVER @ CELLS + @
        ( target base list index )
        4 PICK SWAP YU-PATCH
    REPEAT
    2DROP DROP
;

( -- breaks continues )
: YU-LOOP-BEGIN
    YU-LOOP-DEPTH INCR
    YU-BREAKS @ YU-CONTINUES @
;

( breaks continues exit-target continue-target -- )
: YU-LOOP-END
    ROT YU-CONTINUES YU-PATCH-ALL
    SWAP YU-BREAKS YU-PATCH-ALL
    YU-LOOP-DEPTH DECR
;

( list zmessage -- )
: YU-GEN-JUMP-OUT
    YU-LOOP-DEPTH @ =0 IF
        YU-GEN-ERROR
        DROP
    ELSE
        DROP
        YU-CFA-JUMP YU-EMIT-JUMP
        YU-VEC-PUSH
    THEN
;

\ where the body of the innermost loop starts, for AGAIN
VARIABLE YU-BODY

\ compile the body of a loop. It starts by leaving the loop after an error, as
\ AGAIN gets here without passing the loop's own test.
( block -- )
: YU-GEN-BODY
    YU-BODY @ SWAP
    ( old block )
    YU-CODE @ YU-BODY !
    YU-CFA-HAS-FAILED YU-EMIT-CELL
    YU-CFA-CONDJUMP YU-EMIT-JUMP
    YU-BREAKS SWAP YU-VEC-PUSH
    YU-SUBGEN
    YU-BODY !
;

: YU-GEN-AGAIN
    YU-LOOP-DEPTH @ =0 IF
        Z" AGAIN is only allowed in a loop" YU-GEN-ERROR
    ELSE
        YU-BODY @
        YU-CFA-JUMP YU-EMIT-JUMP YU-PATCH
    THEN
;

( node -- )
: YU-GEN-WHILE
    YU-LOOP-BEGIN
    YU-CODE @
    ( node breaks continues top )
    \ the body changes the line, so set it again before each test
    YU-RUN-LINE @ YU-EMIT-LIT
    YU-CFA-SET-LINE YU-EMIT-CELL
    4 PICK YU-GEN-CONDITION
    ( node breaks continues top exit )
    5 PICK 1 YU-BRANCH YU-GEN-BODY
    OVER YU-CFA-JUMP YU-EMIT-JUMP YU-PATCH
    YU-PATCH-HERE
    ( node breaks continues top )
    YU-CODE @ SWAP YU-LOOP-END
    DROP
;

( node -- )
: YU-GEN-FOREVER
    YU-LOOP-BEGIN
    YU-CODE @
    ( node breaks continues top )
    \ only BREAK or an error ends this loop
    4 PICK 0 YU-BRANCH YU-GEN-BODY
    DUP YU-CFA-JUMP YU-EMIT-JUMP YU-PATCH
    YU-CODE @ SWAP YU-LOOP-END
    DROP
;

( node -- )
: YU-GEN-FOR
    \ start, limit and step are computed once, before the variable is set
    DUP 1 YU-BRANCH YU-SUBGEN
    DUP 2 YU-BRANCH YU-SUBGEN
    DUP 3 YU-BRANCH YU-SUBGEN
    DUP YU-ASTN-DATA + @ YU-KW:DOWNTO = YU-EMIT-LIT
    DUP 0 YU-BRANCH YU-ASTN-DATA + @ YU-VARNAME
    DUP YU-EMIT-STRING
    YU-CFA-FOR-PREP YU-EMIT-CELL
    ( node name )
    YU-LOOP-BEGIN
    YU-CODE @
    ( node name breaks continues top )
    YU-RUN-LINE @ YU-EMIT-LIT
    YU-CFA-SET-LINE YU-EMIT-CELL
    4 PICK YU-EMIT-LIT
    YU-CFA-FOR-TEST YU-EMIT-CELL
    YU-CFA-CONDJUMP YU-EMIT-JUMP
    ( node name breaks continues top exit )
    YU-FOR-DEPTH INCR
    6 PICK 4 YU-BRANCH YU-GEN-BODY
    YU-FOR-DEPTH DECR
    YU-CODE @
    ( node name breaks continues top exit next )
    YU-RUN-LINE @ YU-EMIT-LIT
    YU-CFA-SET-LINE YU-EMIT-CELL
    6 PICK YU-EMIT-LIT
    YU-CFA-FOR-NEXT YU-EMIT-CELL
    3 PICK YU-CFA-JUMP YU-EMIT-JUMP YU-PATCH
    SWAP YU-PATCH-HERE
    ( node name breaks continues top next )
    YU-CODE @ ROT DROP SWAP
    ( node name breaks continues end next )
    YU-LOOP-END
    \ drop limit and increment
    YU-CFA-2DROP YU-EMIT-CELL
    YU-CFA-2DROP YU-EMIT-CELL
    2DROP
;

( node -- )
: YU-GEN-BLOCK
    0
    BEGIN
        ( node i )
        OVER YU-ASTN-NUM-BR + @ OVER >
    WHILE
        2DUP YU-BRANCH YU-SUBGEN
        1+
    REPEAT
    2DROP
;

( node -- )
: YU-GEN-STMT
    DUP YU-ASTN-DATA + @
    ( node line )
    DUP YU-RUN-LINE !
    YU-EMIT-LIT
    YU-CFA-SET-LINE YU-EMIT-CELL
    0 YU-BRANCH
    ( child )
    DUP YU-ASTN-TYPE + @ YU-NT-CALL = IF
        YU-GEN-INVOKE
        YU-CFA-PRINT-RESULTS YU-EMIT-CELL
        EXIT
    THEN
    DUP YU-SUBGEN
    \ an expression leaves a value to be printed
    YU-ASTN-TYPE + @ YU-NT-ASSIGN < IF
        YU-CFA-PRINT-STMT YU-EMIT-CELL
    THEN
;

\ compile the code for a tree
( node -- )
: YU-GEN
    UNHIDE
    DUP YU-ASTN-TYPE + @
    ( node type )
    DUP YU-NT-NUMBER = IF
        DROP
        YU-ASTN-DATA + @ YU-NUMBER
        SWAP YU-EMIT-LIT YU-EMIT-LIT
        EXIT
    THEN
    DUP YU-NT-STRING = IF
        DROP
        YU-ASTN-DATA + @ YU-UNQUOTE YU-EMIT-STRING
        YU-CFA-STRING-LIT YU-EMIT-CELL
        EXIT
    THEN
    DUP YU-NT-NAME = IF
        DROP
        YU-ASTN-DATA + @ YU-VARNAME YU-EMIT-STRING
        YU-CFA-LOAD YU-EMIT-CELL
        EXIT
    THEN
    DUP YU-NT-UNARY = IF
        DROP
        DUP YU-ASTN-DATA + @ YU-KW:ADDROF = IF
            DROP
            Z" ADDROF is not supported yet" YU-GEN-ERROR
            EXIT
        THEN
        DUP 0 YU-BRANCH YU-GEN
        Z" YU-U" YU-EMIT-OPERATOR
        EXIT
    THEN
    DUP YU-NT-STMT = IF DROP YU-GEN-STMT EXIT THEN
    DUP YU-NT-BLOCK = IF DROP YU-GEN-BLOCK EXIT THEN
    DUP YU-NT-IF = IF DROP YU-GEN-IF EXIT THEN
    DUP YU-NT-WHILE = IF DROP YU-GEN-WHILE EXIT THEN
    DUP YU-NT-FOR = IF DROP YU-GEN-FOR EXIT THEN
    DUP YU-NT-FOREVER = IF DROP YU-GEN-FOREVER EXIT THEN
    DUP YU-NT-BREAK = IF
        2DROP YU-BREAKS Z" BREAK is only allowed in a loop" YU-GEN-JUMP-OUT
        EXIT
    THEN
    DUP YU-NT-AGAIN = IF 2DROP YU-GEN-AGAIN EXIT THEN
    DUP YU-NT-CONTINUE = IF
        2DROP YU-CONTINUES Z" CONTINUE is only allowed in a loop" YU-GEN-JUMP-OUT
        EXIT
    THEN
    DUP YU-NT-ASSIGN = IF
        DROP
        DUP YU-ASTN-DATA + @ 1 > IF
            YU-HAS-ONE-CALL?
        ELSE
            FALSE
        THEN
        IF
            \ all values come from one call
            DUP DUP YU-ASTN-DATA + @ YU-BRANCH YU-GEN-INVOKE
            DUP YU-ASTN-DATA + @ YU-EMIT-LIT
            YU-CFA-TAKE-RESULTS YU-EMIT-CELL
        ELSE
            \ first all values, so that "a, b = b, a" swaps
            DUP YU-ASTN-DATA + @
            ( node i )
            BEGIN
                OVER YU-ASTN-NUM-BR + @ OVER >
            WHILE
                2DUP YU-BRANCH YU-GEN
                1+
            REPEAT
            DROP
        THEN
        \ then store them, the last one first as it's on top
        DUP YU-ASTN-DATA + @
        BEGIN
            DUP >0
        WHILE
            1-
            2DUP YU-BRANCH YU-ASTN-DATA + @
            YU-VARNAME YU-EMIT-STRING
            YU-CFA-STORE YU-EMIT-CELL
        REPEAT
        2DROP
        EXIT
    THEN
    DUP YU-NT-BINARY = IF
        DROP
        DUP YU-ASTN-DATA + @ YU-OP:.. = IF
            DROP
            Z" ranges are not supported yet" YU-GEN-ERROR
            EXIT
        THEN
        DUP 0 YU-BRANCH YU-GEN
        DUP 1 YU-BRANCH YU-GEN
        Z" YU-R" YU-EMIT-OPERATOR
        EXIT
    THEN
    DUP YU-NT-CALL = IF
        DROP
        YU-GEN-INVOKE
        YU-CFA-ONE-RESULT YU-EMIT-CELL
        EXIT
    THEN
    DUP YU-NT-RESULT = IF DROP YU-GEN-RESULT EXIT THEN
    DUP YU-NT-FUNCTION = IF
        2DROP
        Z" FUNCTION is only allowed at the top level" YU-GEN-ERROR
        EXIT
    THEN
    2DROP
    Z" arrays are not supported yet" YU-GEN-ERROR
;

'CFA YU-GEN YU-GEN-CFA !

\ free the code and its strings
: YU-CODE-RESET
    BEGIN
        YU-OWNED @ >0
    WHILE
        YU-OWNED DECR
        YU-OWNED 16 + @ YU-OWNED @ CELLS + @ XFREE
    REPEAT
    0 YU-CODE !
    0 YU-FIXUPS !
    0 YU-BREAKS !
    0 YU-CONTINUES !
    0 YU-LOOP-DEPTH !
;

( -- )
: YU-BEGIN-CODE
    YU-CODE-RESET
    \ the code field of a colon definition
    YU-CFA-DOCOL YU-EMIT-CELL
;

( -- )
: YU-END-CODE
    YU-CFA-EXIT YU-EMIT-CELL
    YU-RESOLVE-JUMPS
;

\ take the compiled code and its strings out of the buffers, as a block
( -- block )
: YU-DETACH
    3 YU-CELLS-ALLOC
    YU-CODE 16 + @ OVER !
    YU-OWNED @ OVER 8 + !
    YU-OWNED 16 + @ OVER 16 + !
    0 YU-CODE !  0 YU-CODE 8 + !  0 YU-CODE 16 + !
    0 YU-OWNED !  0 YU-OWNED 8 + !  0 YU-OWNED 16 + !
;

( block -- )
: YU-FREE-BLOCK
    DUP =0 IF
        DROP
        EXIT
    THEN
    DUP @ XFREE
    DUP 8 + @
    BEGIN
        ( block i )
        DUP >0
    WHILE
        1-
        2DUP CELLS SWAP 16 + @ + @ XFREE
    REPEAT
    DROP
    DUP 16 + @ XFREE
    XFREE
;

\ free the parameters and body of a function
( fn -- )
: YU-FREE-FUNCTION
    0
    BEGIN
        ( fn i )
        OVER 16 + @ OVER >
    WHILE
        2DUP YU-PARAM
        DUP @ XFREE
        8 + @ YU-FREE-BLOCK
        1+
    REPEAT
    DROP
    DUP 24 + @ XFREE
    32 + @ YU-FREE-BLOCK
;

VARIABLE YU-DEF-NODE
VARIABLE YU-DEF-COUNT
VARIABLE YU-DEF-PARAMS
VARIABLE YU-DEF-BODY

\ compile parameter number i of the function being defined
( i -- )
: YU-DEFINE-PARAM
    DUP 2 * CELLS YU-DEF-PARAMS @ +
    ( i entry )
    SWAP YU-DEF-NODE @ SWAP YU-BRANCH
    ( entry pnode )
    DUP YU-ASTN-DATA + @ YU-STRDUP DUP YU-UPCASE
    ( entry pnode zname )
    3 PICK !
    DUP YU-ASTN-NUM-BR + @ >0 IF
        YU-BEGIN-CODE
        0 YU-BRANCH YU-GEN
        YU-END-CODE
        YU-DETACH
    ELSE
        DROP 0
    THEN
    SWAP 8 + !
;

\ compile a function and add it to the list
( node -- )
: YU-DEFINE
    YU-DEF-NODE !
    YU-DEF-NODE @ YU-ASTN-NUM-BR + @ 1- YU-DEF-COUNT !
    YU-DEF-COUNT @ 1+ 2 * YU-CELLS-ALLOC YU-DEF-PARAMS !
    TRUE YU-IN-DEF !
    0
    BEGIN
        DUP YU-DEF-COUNT @ <
    WHILE
        DUP YU-DEFINE-PARAM
        \ the name must differ from those before
        0
        BEGIN
            ( i j )
            2DUP >
        WHILE
            DUP 2 * CELLS YU-DEF-PARAMS @ + @
            3 PICK 2 * CELLS YU-DEF-PARAMS @ + @
            YU-STRCMP =0 IF
                Z" two parameters have the same name" YU-GEN-ERROR
            THEN
            1+
        REPEAT
        DROP
        1+
    REPEAT
    DROP
    YU-BEGIN-CODE
    YU-DEF-NODE @ YU-DEF-COUNT @ YU-BRANCH YU-GEN
    \ falling off the end gives no results
    0 YU-EMIT-LIT
    YU-CFA-SET-RESULTS YU-EMIT-CELL
    YU-END-CODE
    YU-DETACH YU-DEF-BODY !
    FALSE YU-IN-DEF !
    \ make a node, as a new one or to replace the old definition
    5 YU-CELLS-ALLOC
    ( fn )
    0 OVER !
    YU-DEF-NODE @ YU-ASTN-DATA + @ YU-VARNAME OVER 8 + !
    YU-DEF-COUNT @ OVER 16 + !
    YU-DEF-PARAMS @ OVER 24 + !
    YU-DEF-BODY @ OVER 32 + !
    YU-GEN-FAILED @ IF
        DUP YU-FREE-FUNCTION
        DUP 8 + @ XFREE
        XFREE
        EXIT
    THEN
    DUP 8 + @ YU-FUNCTIONS YU-FIND-IN
    ( fn old )
    DUP <>0 IF
        \ keep the old node in the list, with the new content
        DUP YU-FREE-FUNCTION
        OVER 16 + @ OVER 16 + !
        OVER 24 + @ OVER 24 + !
        OVER 32 + @ OVER 32 + !
        DROP
        DUP 8 + @ XFREE
        XFREE
    ELSE
        DROP
        YU-FUNCTIONS @ OVER !
        YU-FUNCTIONS !
    THEN
;

( node -- bool )
: YU-IS-DEFINITION?
    DUP YU-ASTN-TYPE + @ YU-NT-STMT = IF
        0 YU-BRANCH YU-ASTN-TYPE + @ YU-NT-FUNCTION =
    ELSE
        DROP FALSE
    THEN
;

\ compile a tree into code. The code of an expression leaves its value, that of
\ a statement leaves nothing.
( node -- bool )
: YU-COMPILE
    FALSE YU-GEN-FAILED !
    FALSE YU-IN-DEF !
    0 YU-FOR-DEPTH !
    YU-TOK-LINE @ YU-RUN-LINE !
    DUP YU-IS-DEFINITION? IF
        \ define the function now; there's nothing to run
        DUP YU-ASTN-DATA + @ YU-RUN-LINE !
        0 YU-BRANCH YU-DEFINE
        YU-BEGIN-CODE
    ELSE
        YU-BEGIN-CODE
        YU-GEN
    THEN
    YU-END-CODE
    YU-GEN-FAILED @ NOT
;

\ run the compiled code
: YU-RUN
    FALSE YU-RUN-FAILED !
    YU-CODE 16 + @ RUNCODE
;

\ print the name of the word with the given code field address
\ is the literal before this word the address of a string?
( cfa -- bool )
: YU-TAKES-STRING?
    DUP YU-CFA-STRING-LIT = OVER YU-CFA-LOAD = OR OVER YU-CFA-STORE = OR
    OVER YU-CFA-FOR-PREP = OR OVER YU-CFA-FOR-TEST = OR
    OVER YU-CFA-FOR-NEXT = OR OVER YU-CFA-INVOKE = OR
    SWAP YU-CFA-ARG-NAME = OR
;

( cfa -- )
: YU-PRINT-WORD
    >LATEST @
    BEGIN
        ( cfa entry )
        DUP <>0 IF
            2DUP >CFA <>
        ELSE
            FALSE
        THEN
    WHILE
        @
    REPEAT
    SWAP DROP
    DUP <>0 IF
        DUP 9 + SWAP 8 + C@ 31 AND TYPE
    ELSE
        DROP ." ?"
    THEN
;

\ print the compiled code as FORTH words
: YU-CODE-PRINT
    1
    BEGIN
        ( index )
        DUP YU-CODE @ 1- <
    WHILE
        DUP CELLS YU-CODE 16 + @ + @
        ( index cfa )
        DUP YU-CFA-LIT = IF
            DROP
            1+
            DUP CELLS YU-CODE 16 + @ + @
            ( index value )
            OVER 1+ CELLS YU-CODE 16 + @ + @
            ( index value next )
            YU-TAKES-STRING? IF
                34 EMIT Z. 34 EMIT 32 EMIT
            ELSE
                .
            THEN
        ELSE
            DUP YU-CFA-JUMP = OVER YU-CFA-CONDJUMP = OR IF
                \ print the target as an index
                YU-PRINT-WORD 32 EMIT
                1+
                DUP CELLS YU-CODE 16 + @ + @
                YU-CODE 16 + @ - 8 /
                ." >" YU-PRINT-NUM 32 EMIT
            ELSE
                YU-PRINT-WORD 32 EMIT
            THEN
        THEN
        1+
    REPEAT
    DROP
    LF
;

\ set to print the code before it's run
VARIABLE YU-SHOW-CODE
FALSE YU-SHOW-CODE !

\ compile and run a tree; the value of an expression is printed
( node -- )
: YU-EVAL-TREE
    DUP YU-ASTN-TYPE + @ YU-NT-STMT =
    SWAP YU-COMPILE IF
        ( statement )
        YU-SHOW-CODE @ IF YU-CODE-PRINT THEN
        IF
            YU-RUN
        ELSE
            YU-RUN YU-PRINT-STMT
        THEN
    ELSE
        DROP
    THEN
;

\ read and run statements until END or the end of the input. The value of an
\ expression is printed.
: YU-CALC
    YU-LEX-BEGIN
    BEGIN
        YU-NEXT-TOKEN
        YU-TOK-TYPE @ YU-TT-EOF <> YU-TOK-ID @ YU-KW:END <> AND
    WHILE
        YU-TOK-TYPE @ YU-TT-NEWLINE <> IF
            YU-PARSE-STATEMENT
            DUP <>0 IF
                DUP YU-EVAL-TREE
                YU-TREE-FREE
            ELSE
                DROP
            THEN
        THEN
    REPEAT
;

: YU-BANNER
    YU-IS-A-TTY @ IF
        BOLD ." Yulark initialized." REGULAR LF
    THEN
;

YU-BANNER
FREEMSG
OKAY
