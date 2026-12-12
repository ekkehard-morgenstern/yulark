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
| Tokenizer for identifiers, numbers, strings, white space | present, see [known issues](known-issues.md) |
| Syntax tree nodes (create, add branch, delete) | present, see known issues; not yet used |
| Parser | not written (`YU-EXPR-CFA` is reserved for the expression parser) |
| Code generation | not written |
| Keywords, operators, punctuation | no tokenizer words yet |

Loading `test_yulark` therefore gives you a FORTH prompt with the `YU-*` words
available, not a YULARK interpreter.

## Tokenizer

Input characters are collected in the "trough" (`YU-TROUGH`, up to 1023
characters) and matched against regular expressions from the front. When input
is a terminal the trough is filled up to a line end; otherwise it takes as much
as fits.

Each of these words skips white space, then returns a heap copy of the token
(free it with `XFREE`) or 0:

| Word | Matches |
|---|---|
| `YU-EAT-IDENT` | identifier |
| `YU-EAT-NUM` | any number form below |
| `YU-EAT-HEX` `-BIN` `-OCT` `-DEC` `-BASE` | one number form |
| `YU-EAT-STR` | string in either quote style |
| `YU-EAT-STRSEQ1` `-STRSEQ2` | double, single quoted |

Lower-level words: `YU-RDCH`, `YU-FILL-TROUGH`, `?YU-TROUGH-EMPTY`,
`YU-CHOMP ( len -- zaddr )`, `YU-CHUCK ( len -- )`,
`YU-TROUGH-EAT? ( regex -- zaddr|0 )`.

To try the tokenizer, call it from a definition and put the text on the
following lines. Otherwise it consumes the rest of your command line as its
input.

```forth
: T YU-EAT-IDENT DUP IF DUP Z. XFREE ELSE . THEN LF ;
T
alpha
```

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
