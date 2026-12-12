# FORTH word reference

Stack notation: `( before -- after )`, top of stack on the right. All cells are
64 bits. True is `-1`, false is `0`. `f` denotes a double, `zaddr` a
NUL-terminated string. `WORDS` lists everything that is defined.

Differences from common FORTH dialects:

- `PICK` and `ROLL` count from 1: `1 PICK` is `DUP`, `3 ROLL` is `ROT`.
- `'CFA name` corresponds to the usual `' name`. `'` itself returns the
  **parameter field** address and works only for `CREATE`d words.
- `NOT`, `AND`, `OR` are bitwise.
- `UNLESS` is available as the negation of `IF`.

## Stack

| Word | Stack effect |
|---|---|
| `DUP` | `( a -- a a )` |
| `?DUP` | `( a -- a a )` if `a` is non-zero, else unchanged |
| `DROP` | `( a -- )` |
| `SWAP` | `( a b -- b a )` |
| `OVER` | `( a b -- a b a )` |
| `ROT` | `( a b c -- b c a )` |
| `2DUP` | `( a b -- a b a b )` |
| `2DROP` | `( a b -- )` |
| `2ROT` | `( a b c -- c a b )` (`ROT ROT`) |
| `PICK` | `( ... n -- x )` copy the n-th item |
| `ROLL` | `( ... n -- ... )` rotate n items; negative n reverses |
| `>R` | `( a -- )` to the return stack |
| `R>` | `( -- a )` from the return stack |

## Integer arithmetic

| Word | Stack effect |
|---|---|
| `+` `-` `*` | `( a b -- r )` |
| `/` `U/` | `( a b -- quot )` signed, unsigned |
| `MOD` `UMOD` | `( a b -- rem )` |
| `/MOD` `U/MOD` | `( a b -- quot rem )` |
| `*/` `U*/` | `( a b c -- a*b/c )` with 128-bit intermediate |
| `1+` `1-` | `( a -- r )` |
| `NEG` | `( a -- -a )` |
| `AND` `OR` `XOR` `NAND` `NOR` `XNOR` | `( a b -- r )` |
| `NOT` | `( a -- r )` |

## Comparison

| Word | Stack effect |
|---|---|
| `=` `<>` `<` `<=` `>` `>=` | `( a b -- flag )` signed |
| `U<` `U<=` `U>` `U>=` | `( a b -- flag )` unsigned |
| `=0` `<>0` `<0` `<=0` `>0` `>=0` `U>0` | `( a -- flag )` |
| `?TRUE` `?FALSE` | `( a -- flag )` non-zero, zero |
| `TRUE` `FALSE` | `( -- flag )` |

## Floating point

| Word | Stack effect |
|---|---|
| `I2F` | `( n -- f )` |
| `F2I` | `( f -- n )` using the current rounding mode |
| `F2IN` `F2ID` `F2IU` `F2IT` | `( f -- n )` nearest, down, up, truncate |
| `FRNDMODE` | `( mode -- old )` 0 nearest, 1 down, 2 up, 3 truncate |
| `FRNDINT` `FTRUNC` | `( f -- f )` |
| `F+` `F-` `F*` `F/` `FMOD` | `( f f -- f )` |
| `FNEG` `FABS` | `( f -- f )` |
| `FCOMP` | `( f1 f2 -- r )` -1 less, 0 equal, 1 greater, -2 unordered |
| `FPOW` | `( x y -- f )` x to the power y |
| `FPOWL` | `( x y -- f )` same, for x > 0 only |
| `FLOG` | `( base x -- f )` |
| `FEXTRACT` | `( f -- significand exponent )` base 2 |
| `FEXAM` | `( f -- class )` 1 NaN, 2 normal, 3 infinity, 4 zero, 5 empty, 6 denormal |
| `?FSIGN` `?FUNS` `?FNAN` `?FNORM` `?FINF` `?FZERO` `?FEMP` `?FDEN` | `( f -- flag )` |

## Memory

| Word | Stack effect |
|---|---|
| `@` | `( addr -- x )` |
| `!` | `( x addr -- )` |
| `C@` | `( addr -- c )` |
| `C!` | `( c addr -- )` |
| `INCR` `DECR` | `( addr -- )` add or subtract 1 from a cell |
| `CINCR` `CDECR` | `( addr -- )` same for a byte |
| `CELL` | `( -- 8 )` |
| `CELLS` | `( n -- n*8 )` |
| `CMOVE` | `( src dst bytes -- )` overlap-safe |
| `MOVE` | `( src dst cells -- )` overlap-safe, addresses aligned down |
| `?` `U?` `F?` | `( addr -- )` print cell as signed, unsigned, double |
| `DUMP` | `( addr len -- )` hex and ASCII dump |
| `XALLOC` | `( size -- addr )` heap allocation |
| `XREALLOC` | `( addr size -- addr )` |
| `XFREE` | `( addr -- )` |

Addresses are not validated; a bad one crashes the process.

## Definitions and dictionary

| Word | Stack effect and meaning |
|---|---|
| `: name ... ;` | define a word |
| `IMMEDIATE` | mark the latest word immediate |
| `HIDE` `UNHIDE` | set or clear the hidden flag of the latest word; `UNHIDE` enables recursion |
| `VARIABLE name` | cell initialized to 0; `name ( -- addr )` |
| `CONSTANT name` | `( x -- )`; `name ( -- x )` |
| `ARRAY name` | `( n -- )` reserve n cells; `name ( -- addr )` |
| `CREATE name` | new word returning its parameter address |
| `DOES>` | give the latest `CREATE`d word a run-time action |
| `,` | `( x -- )` append a cell |
| `ALLOT` | `( cells -- )` reserve space; counts cells, not bytes |
| `HERE` | `( -- addr )` |
| `?FREEDSP` | `( -- bytes )` free dictionary space |
| `[` `]` | leave, enter compile mode |
| `LITERAL` | `( x -- )` compile x as a literal; drops it when interpreting |
| `COMPILE word` | at run time, append `word` to the dictionary |
| `[COMPILE] word` | compile `word` even if it is immediate |
| `'CFA name` | `( -- cfa )` |
| `'USR name` | `( -- paraddr )` |
| `' name` | like `'USR`; compiles the address inside a definition |
| `RUNCODE` | `( cfa -- )` execute a word |
| `>CFA` | `( entry -- cfa )` |
| `FIND` | `( addr len -- entry )` 0 if not found |
| `WORDS` | list all words, oldest first |

## Control flow

Inside definitions only: `IF`, `UNLESS`, `ELSE`, `THEN`, `BEGIN`, `AGAIN`,
`UNTIL ( flag -- )`, `WHILE ( flag -- )`, `REPEAT`, `EXIT`.

A definition is hidden until `;`, so its own name refers to the previous word
of that name. Use `UNHIDE` inside the definition to allow recursion.

```forth
: COUNTDOWN UNHIDE DUP . 1- DUP IF COUNTDOWN ELSE DROP THEN ;
```

## Input and parsing

| Word | Stack effect |
|---|---|
| `( ...)` `\ ...` | comments |
| `EVAL` | `( addr len -- )` interpret a string |
| `INPGETCH` | `( -- c )` next input character, -1 at end |
| `SKIPSPC` | `( -- )` skip white space |
| `?WORD` | `( -- addr len )` next word, `0 0` at end |
| `WORD` | `( -- addr len )` next word, quits at end |
| `?MATCHNUM` | `( addr len -- n flag )` |
| `?PUTBACK` `>PUTBACK` | get, set the putback character |
| `EOF` `?EOF` | `( -- -1 )`, `( c -- flag )` |
| `?SPC` | `( c -- flag )` |
| `>UPPER` `>LOWER` | `( c -- c )` |

## Output and number base

| Word | Stack effect |
|---|---|
| `.` `U.` | `( n -- )` |
| `F.` | `( f -- )` |
| `EMIT` | `( c -- )` |
| `TYPE` | `( addr len -- )` |
| `LF` | `( -- )` |
| `BASE` | `( -- addr )` |
| `HEX` `DECIMAL` `OCTAL` `BINARY` | `( -- )` |

## Strings

All literals skip one space after the word and end at the next `"`. There are
no escape sequences. They share one buffer (`STRBUF`), limited to 255
characters; copy a result before reading another literal when interpreting.

| Word | Stack effect |
|---|---|
| `." text"` | print |
| `S" text"` | `( -- addr len )` |
| `Z" text"` | `( -- zaddr )` |
| `C" text"` | `( -- addr )` counted string (length byte first) |
| `COUNT` | `( addr -- addr+1 len )` |
| `Z.` | `( zaddr -- )` |
| `ZSTRLEN` | `( zaddr -- len )` |
| `ZSTRCRT` | `( addr len -- zaddr )` heap copy, free with `XFREE` |

## Regular expressions

POSIX extended expressions from glibc.

| Word | Stack effect |
|---|---|
| `RE/ pattern/flags` | `( -- regex )` flags `I` ignore case, `M` `REG_NEWLINE` |
| `REINIT` | `( flags caddr -- regex )` from a counted string |
| `REEXEC` | `( regex addr len nsub eflags -- matches )` 0 if no match |
| `REFREE` | `( regex -- )` |

`matches` is a heap block of `nsub+1` pairs (start, end offsets); free it with
`XFREE`. Inside brackets a backslash is an ordinary character, so `[\t]` does
not mean tab.

```forth
RE/ [a-z]+/I  S" 12 abc" 0 0 REEXEC
DUP @ .  DUP CELL + @ .  XFREE      \ 3 6
```

## Terminal (ANSI escape sequences)

| Word | Stack effect |
|---|---|
| `PEN` `PAPER` | `( color -- )` colors 0-15 |
| `PEN256` `PAPER256` | `( color -- )` colors 0-255 |
| `COLOR` `COLOR256` | `( paper pen -- )` |
| `MODE` `MODEOFF` | `( n -- )` |
| `REGULAR` `BOLD` `FAINT` `ITALIC` `UNDERLINE` `SLOWBLINK` `RAPIDBLINK` `REVERSE` `CONCEALED` `CROSSEDOUT` | `( -- )` |
| `BOLDOFF` `DOUBLEUNDERLINE` `FAINTOFF` `ITALICOFF` `UNDERLINEOFF` `BLINKOFF` `REVERSEOFF` `CONCEALEDOFF` `CROSSEDOUTOFF` | `( -- )` |
| `ATTRDEF` `ATTRDEF256` | `( index mode fg bg -- )` store one of 64 attributes |
| `ATTR` `ATTR256` | `( index -- )` apply it |
| `HOME` `LOCATE` | `( y x -- )` |
| `CLS` | `( -- )` |
| `JUNK` | `( mode -- )` erase in display |
| `KILL` | `( mode -- )` erase in line |
| `SCROLL` | `( n -- )` positive up, negative down |

Color names: `BLACK RED GREEN YELLOW BLUE MAGENTA CYAN WHITE GRAY BRIGHTRED
BRIGHTGREEN BRIGHTYELLOW BRIGHTBLUE BRIGHTMAGENTA BRIGHTCYAN BRIGHTWHITE`.

## System

| Word | Stack effect |
|---|---|
| `CALLC` | `( args... n func -- result )` |
| `SYSREAD` `SYSWRITE` | `( fd addr len -- result )` |
| `SYSISATTY` | `( fd -- flag )` |
| `>INP` `>OUT` | `( -- addr )` of the input and output file handles |
| `SX3264` `ZX3264` | `( n -- n )` sign, zero extend 32 bits |
| `BYE` `QUIT` | leave the interpreter |
| `SHOW_W` `SHOW_C` | show warranty and license text |

The remaining words in the `WORDS` list are internal helpers of the compiler,
number conversion and output formatting.
