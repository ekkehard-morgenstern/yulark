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
| Parser | not written (`YU-EXPR-CFA` is reserved for the expression parser) |
| Code generation | not written |

Loading `test_yulark` therefore gives you a FORTH prompt with the `YU-*` words
available, not a YULARK interpreter.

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
the "trough" (`YU-TROUGH`, up to 1023 characters). At a terminal the trough
holds one line, with its linefeed; otherwise it is kept full.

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

The following summarizes `language.txt`. **None of it is implemented**, and
the design may still change.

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
