# The YULARK front end

## Goal

YULARK source text is to be turned into syntax trees on the fly and then
compiled by the FORTH engine into indirect threaded code. The design notes are
in `../language.txt`.

## Current state (`fvm_yulark.f`)

| Part | State |
|---|---|
| Character input with putback and line counting | present |
| Ring buffer of the last 63 characters read | present |
| Lexer: identifiers, keywords, numbers, strings, operators | present |
| Syntax tree nodes (create, add branch, delete) | present; not yet used |
| Parser | expressions, assignments, `IF`, `WHILE`, `FOR`, functions |
| Code generation | all that is parsed, except arrays and ranges |

Loading `test_yulark` gives you a FORTH prompt with the `YU-*` words. `YU-CALC`
runs YULARK statements until `END` or the end of input. A statement is an
assignment, `IF`, `WHILE`, `FOR`, a function definition, or an expression, whose value is printed:

```
YU-CALC
x = 3 * 4
2 + x
14
"ab" + "c"
abc
END
```

## Lexer

`YU-NEXT-TOKEN` reads one token and makes it the current one. A parser decides
what to do by looking at the current token, so it has one token of lookahead.

| Word | Meaning |
|---|---|
| `YU-LEX-BEGIN` | discard the rest of the current line; the next one is line 1 |
| `YU-NEXT-TOKEN` | advance to the next token |
| `YU-TOK-TYPE` | variable: token type |
| `YU-TOK-ID` | variable: keyword or operator id, else 0 |
| `YU-TOK-TEXT` | variable: the token as written, 0 at the end of input |
| `YU-TOK-LINE` | variable: line on which the token starts |
| `YU-TOK-PRINT` | print line, type, id and text, for debugging |

`YU-TOK-TEXT` is freed by the next `YU-NEXT-TOKEN`; copy it to keep it. It is
the raw text: strings keep their quotes and escapes, numbers are not converted.
Line breaks and the end of input have no text.

| Type | Value |
|---|---|
| `YU-TT-EOF` | 0 |
| `YU-TT-IDENT` | 1 |
| `YU-TT-KEYWORD` | 2 |
| `YU-TT-NUMBER` | 3 |
| `YU-TT-STRING` | 4 |
| `YU-TT-OPERATOR` | 5 |
| `YU-TT-ERROR` | 6: a character no token starts with, or a token too long |
| `YU-TT-NEWLINE` | 7: a line break, which ends a statement |

Each keyword and operator is a constant, so a test reads like this:

```forth
YU-TOK-ID @ YU-KW:IF =
YU-TOK-ID @ YU-OP:<= =
```

- Keywords are those of `keyword.hpp`, with the same ids, followed by `ADDROF`
  `AND` `LSH` `MOD` `NAND` `NOR` `NOT` `OR` `RSH` `XNOR` `XOR`. Case does not
  matter.
- `HTTP`, `INSERT`, `TO_JSON` and `FROM_JSON` are keywords only when `(`
  follows directly. Otherwise, as in `STATUS HTTP`, they are identifiers.
- Operators: `+ - * ** / = <> < <= > >= ( ) [ ] , . .. : ::`. The longest one
  matches.
- The line break is the statement delimiter: expressions, argument lists and
  so on end on the line they start on. There is no line continuation yet.
- Every line break is a token, so blank lines give several in a row. The last
  line need not have one. A carriage return before it is white space.
- No token spans lines. A string without its closing quote on the same line
  gives an error token for the quote.
- A line whose first character other than white space starts `#`, `;`, `--`,
  `//` or `*` is a comment, and reads as an empty line: only its line break
  becomes a token. Elsewhere on a line these characters have their usual
  meaning; there are no comments after code.
- A token can have up to 1022 characters.

To try the lexer, call it from a definition and put the text on the following
lines.

```forth
: T YU-LEX-BEGIN BEGIN YU-NEXT-TOKEN YU-TOK-PRINT YU-TOK-TYPE @ =0 UNTIL ;
T
IF a <= 10 THEN
```

At a terminal no end of input follows, so stop on a token instead, for example
`YU-TOK-ID @ YU-KW:END =`.

### Lower-level words

The lexer is built on words that match regular expressions against the front of
the "trough" (`YU-TROUGH`, up to 1023 characters). The trough holds at most one
line with its linefeed, so the lexer never reads beyond the current line, and
FORTH input continues on the line after `END`.

Each of these words skips white space, line breaks included, then returns a heap copy of the token
(free it with `XFREE`) or 0:

| Word | Matches |
|---|---|
| `YU-EAT-IDENT` | identifier |
| `YU-EAT-NUM` | any number form below |
| `YU-EAT-HEX` `-BIN` `-OCT` `-DEC` `-BASE` | one number form |
| `YU-EAT-STR` | string in either quote style |
| `YU-EAT-STRSEQ1` `-STRSEQ2` | double, single quoted |

Others: `YU-RDCH`, `YU-FILL-TROUGH`, `YU-REFILL ( -- more )`,
`YU-EAT-BLANKS` (stops at a line break), `YU-EAT-WHTSPC`, `YU-CHOMP ( len -- zaddr )`, `YU-CHUCK ( len -- )`,
`YU-TROUGH-EAT? ( regex -- zaddr|0 )`.

## Expression parser

The parser follows the expression grammar in `../language.txt`, one word per
rule. It starts at the current token, so call `YU-NEXT-TOKEN` first.

| Word | Stack effect | Meaning |
|---|---|---|
| `YU-PARSE-LINE` | `( -- node )` | an expression making up the rest of the line; 0 after an error |
| `YU-PARSE-EXPR` | `( -- node )` | an expression, leaving the token after it; for use by a statement parser, which checks `YU-FAILED` |
| `YU-PARSE-STATEMENT` | `( -- node )` | a statement, which may span several lines; 0 after an error |
| `YU-TREE-PRINT` | `( node -- )` | print as a nested list |
| `YU-TREE-FREE` | `( node -- )` | free the tree and its strings |

```forth
: T YU-LEX-BEGIN YU-NEXT-TOKEN YU-PARSE-LINE DUP YU-TREE-PRINT LF YU-TREE-FREE ;
T
a + 2 * f(x, n = 1)
```

prints `(+ a (* 2 (call f x n=1)))`.

| Node type | Data | Branches |
|---|---|---|
| `YU-NT-NUMBER`, `YU-NT-STRING` | text as written | none |
| `YU-NT-NAME` | name, qualified as written, such as `::a.b` | none |
| `YU-NT-UNARY` | operator id | operand |
| `YU-NT-BINARY` | operator id, `YU-OP:..` for a range | left, right |
| `YU-NT-CALL` | function name | arguments |
| `YU-NT-INDEX` | array name | indices |
| `YU-NT-NAMEDARG` | argument name | value |

A syntax error prints the line, what was expected and what was found. The rest
of the line is skipped, so parsing can go on with the next one.

Consequences of the grammar that may be unexpected:

- `**` binds like `*` and `/` and groups from the left: `2 * 3 ** 2` is
  `(2 * 3) ** 2`, and `-x ** 2` is `(-x) ** 2`.
- A unary operator applies to the operand next to it: `NOT a = b` is
  `(NOT a) = b`.
- Only one unary operator: `- -x` is an error, `-(-x)` is not.
- Comparisons and shifts don't chain: `a < b < c` is an error.
- `::` needs a qualified name, as in `::a.b`; `::a` is an error.
- A call or index can't be followed by another one, or by `.`.
- Keywords can't be used as names, so `obj.mod` is an error.
- `NEW` and `ARRAY` expressions are not in the grammar yet.

Very deep nesting, somewhere above 500 parentheses, ends the interpreter with
"return stack overflow".

## Statements

```
statement := assignment | if | while | for | forever | 'BREAK' | 'CONTINUE'
           | 'AGAIN' | function | result | expr .
function := 'FUNCTION' name '(' [ param { ',' param } ] ')' EOL block
            'END' [ 'FUNCTION' ] .
param := identifier [ '=' expr ] .
result := 'RESULT' [ expr { ',' expr } ] .
if := 'IF' expr EOL block [ 'ELSE' EOL block ] 'ENDIF' .
while := 'WHILE' expr EOL block 'WEND' .
for := 'FOR' target '=' expr ( 'TO' | 'DOWNTO' ) expr [ 'STEP' expr ] EOL
       block end .
forever := ( 'FOR' ( 'EVER' | 'FOREVER' ) | 'FOREVER' ) EOL block end .
end := 'END' [ 'FOR' ] .
block := { [ statement ] EOL } .
assignment := [ 'LET' ] target { ',' target } '=' expr { ',' expr } .
```

The value of an expression statement is printed, also inside a block.

### Assignment

A target is a variable name, which may be qualified. There must be as many
values as targets. All values are computed before the first one is stored, so
`a, b = b, a` swaps, and nothing is assigned if one of them fails. A name given
twice gets the leftmost of its values.

A line is an assignment if it starts with `LET`, or with a name followed by `=`
or `,`. So `x = 6` assigns. To print the result of that comparison, write
`(x) = 6` or `x + 0 = 6`.

### `IF` and `WHILE`

```
n = 0
WHILE n < 3
    n = n + 1
    IF n = 2
        "two"
    ELSE
        n
    ENDIF
WEND
```

prints `1`, `two` and `3`.

- A condition is a number; anything but zero is true. A string is an error.
- Every keyword goes on a line of its own. There is no `THEN`, no one-line
  form and no `ELSEIF`.
- The whole statement is read and compiled before any of it runs. After a
  syntax error in it, the lines up to its end are still checked, but nothing is
  run.
- `END` closes an open block with an error. Type it again to leave `YU-CALC`.
- A runtime error ends the statement, including its loops.
- A loop which never ends has to be interrupted with Ctrl-C, which also ends
  the interpreter.

### `FOR`

```
FOR i = 1 TO 10 STEP 2
    i
END FOR
```

- Start, limit and step are computed once, before the variable is set. All must
  be numbers, and the step, 1 if not given, must not be zero.
- `TO` adds the step and `DOWNTO` subtracts it. When counting up, the loop runs
  while the variable is not above the limit, when counting down while it is not
  below. So `TO 1 STEP -1` counts down too.
- The body may change the variable. After the loop, it holds the first value
  which was out of range.
- `FOR EVER`, `FOR FOREVER` and `FOREVER` loop until `BREAK` or an error.
- `BREAK` leaves the innermost loop, `CONTINUE` starts its next round. Both work
  in `WHILE` too.
- `AGAIN` repeats the body of the innermost loop. The counter is not stepped and
  no condition is tested, so it works like `redo` in other languages.
- `FOR ... IN` needs arrays and is not supported yet.

### Functions

```
FUNCTION power(x, n = 2)
    r = 1
    FOR i = 1 TO n
        r = r * x
    END
    RESULT r, n
END
value, used = power(3)
power(n = 3, x = 2)
```

- A definition is only allowed at the top level. It takes effect when it is
  compiled, and a later definition of the same name replaces it. A definition
  with a compile error is discarded. A function can call one that is defined
  later, as long as that happens before the call runs.
- Arguments are positional, then named (`name = value`). A parameter without an
  argument gets its default value, which is computed at each call and may use
  the parameters before it.
- `RESULT` leaves the function at once, from any depth of loops. It gives any
  number of values, up to 32. Without `RESULT` a function has none.
- `RESULT f(x)`, a call alone, passes on all results of that call.
- In an expression a call must give exactly one value. An assignment with
  several targets and a single call takes one result for each target. A call as
  a statement prints its results, one per line.
- **Scope:** parameters and variables set in a function are local to the call.
  Reading a name that is not local finds the global variable, but assigning
  never changes a global. Qualified names such as `a.b` are always global, and
  `::name` can be used for a name with a dot. A plain global variable can't be
  set from inside a function.
- Calls can be nested 500 deep.

`print(...)` is built in. It prints its arguments on one line. A built-in
function is a FORTH word named `YU-FN:` and the name in upper case; it takes
pairs of value and type followed by their number, and leaves its results in the
same form. A YULARK function of the same name takes precedence.

The command syntax without parentheses (`name a, b` or `CALL name a, b`) is not
supported yet.

### Trees

A statement is a `YU-NT-STMT` node with its line number as data and one branch:

| Node type | Branches |
|---|---|
| `YU-NT-ASSIGN` | targets, then values; the data is the number of targets |
| `YU-NT-IF` | condition, block, and optionally the `ELSE` block |
| `YU-NT-WHILE` | condition, block |
| `YU-NT-FOR` | variable, start, limit, step, block; the data is the id of `TO` or `DOWNTO` |
| `YU-NT-FOREVER` | block |
| `YU-NT-BREAK`, `YU-NT-CONTINUE`, `YU-NT-AGAIN` | none |
| `YU-NT-FUNCTION` | parameters, then the block; the data is the name |
| `YU-NT-PARAM` | the default value, if any; the data is the name |
| `YU-NT-RESULT` | values |
| `YU-NT-BLOCK` | statements |
| an expression node | |

They print as `(let x y = 1 2)`, `(if c (do ...) (do ...))` and
`(while c (do ...))`. Labels and line numbers are not supported yet.

## Code generator

`YU-COMPILE` turns a tree into threaded code in a heap block, laid out like the
body of a colon definition, and `YU-RUN` executes it with `RUNCODE`.

| Word | Stack effect | Meaning |
|---|---|---|
| `YU-CALC` | `( -- )` | read and run statements until `END` |
| `YU-EVAL-TREE` | `( node -- )` | compile and run a tree, print the value of an expression |
| `YU-COMPILE` | `( node -- flag )` | compile; false after an error |
| `YU-RUN` | `( -- )` or `( -- value type )` | run the compiled code; only a bare expression leaves a value; check `YU-RUN-FAILED` |
| `YU-SETVAR` | `( value type zname -- )` | set a variable |
| `YU-LOAD` | `( zname -- value type )` | read a variable; `zname` in upper case |
| `YU-CODE-PRINT` | `( -- )` | list the compiled code |
| `YU-SHOW-CODE` | variable | when true, list code before running it |

There is one code block for the statement being run; compiling again replaces
it. The body and each default value of a function have blocks of their own,
which stay until the function is redefined. A call runs them with `RUNCODE`,
through `YU-INVOKE`, which keeps the local variables of the caller on the return
stack.

```forth
TRUE YU-SHOW-CODE !
YU-CALC
x = 10
1 + 2 * x
END
```

prints `1 YU-SET-LINE 10 1 "X" YU-STORE`, then
`2 YU-SET-LINE 1 1 2 1 "X" YU-LOAD YU-R* YU-R+ YU-PRINT-STMT` and `21`.
`YU-SET-LINE` records the line for error messages; the other numbers are pairs
of value and type. `IF` and `WHILE` compile to the engine's `JUMP` and `?JUMP`,
whose targets are listed as cell indices, such as `>22`.

### Values

A value is two cells on the stack, the value below its type: `YU-VT-INT` (1),
`YU-VT-FLOAT` (2) or `YU-VT-STRING` (3, a heap string). Operators free their
string operands. Variable names ignore case. A qualified name such as `a.b` is
a variable of its own.

| Operators | Rules |
|---|---|
| `+` | numbers; two strings are joined |
| `-` `*` | numbers; an integer and a float give a float |
| `/` | integers give an integer if nothing remains, else a float |
| `MOD` | numbers; the sign follows the left operand |
| `**` | integers with an exponent of 0 or more give an integer, else a float |
| `=` `<>` `<` `>` `<=` `>=` | two numbers or two strings; true is -1, false 0 |
| `AND` `OR` `XOR` `NAND` `NOR` `XNOR` `NOT` | integers, bit by bit |
| `LSH` `RSH` | integers; zeros are shifted in |

Integer overflow wraps around. A literal too large for 64 bits is an error.
Division by zero, a type mismatch and reading an unset variable are runtime
errors, reported with the line number.

Arrays, ranges and `ADDROF` can be parsed but not yet compiled.

## Syntax tree nodes

A node is five cells on the heap:

| Offset word | Content |
|---|---|
| `YU-ASTN-TYPE` | node type |
| `YU-ASTN-DATA` | type-specific data |
| `YU-ASTN-NUM-BR` | number of branches |
| `YU-ASTN-ALO-BR` | allocated branch slots |
| `YU-ASTN-PTR-BR` | pointer to the branch array |

| Word | Stack effect |
|---|---|
| `YU-ASTN-CREATE` | `( type data -- node )` |
| `YU-ASTN-ADDBR` | `( node branch -- )` |
| `YU-ASTN-DELETE` | `( node -- )` frees the node and its branches, not the data |

## Planned language

The following summarizes `language.txt`. Apart from what is described
above, **none of it is implemented**, and the design may still change.

- Free-form, BASIC-like, with optional line numbers or labels
- Commands (`COMMAND ... END`) and functions (`FUNCTION ... RESULT ... END`)
  with named and default arguments, multiple results
- Classes with properties, `EXTENDS`, `IMPLEMENTS`, `INIT`/`DESTROY`, `NEW`,
  `DELETE`
- Arrays: multi-dimensional, `DYNAMIC`, `ASSOC`
- `IF`, `FOR`, `WHILE`, `REPEAT`, `SWITCH`, `GOTO`, `GOSUB`
- `INCLUDE`, `IMPORT`/`EXPORT`, `DEFINE`/`CONST`/`ENUM`, conditional
  compilation, `VERBATIM` sections with `{{var}}` expansion
- Built-ins for HTTP, JSON and databases, `STATUS` blocks for error handling

### Number and string literals

| Form | Example |
|---|---|
| decimal | `12.5E-3` |
| hexadecimal (`'` starts the exponent) | `$1F.8'2` |
| octal | `@17` |
| binary | `%1011` |
| any base | `#36#ZZ` |
| string | `"text"` or `'text'`, with backslash escapes |

### Operator precedence in the draft grammar

From tightest to loosest: unary `-` `NOT` `ADDROF`; `*` `**` `/` `MOD`;
`+` `-`; `LSH` `RSH`; comparisons; `AND` `NAND`; `OR` `NOR` `XOR` `XNOR`.

Two points in the grammar need attention before a parser is written from it:

- `add-expr` is defined as `mult-op { add-op mult-op }`; `mult-expr` is
  presumably meant.
- `**` is listed among the multiplicative operators, so power would not bind
  tighter than `*`.

`keyword.cpp` contains the keyword list from an earlier C++ approach.
