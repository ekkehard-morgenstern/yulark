# Known issues and limitations

Found while documenting the source at commit `a5564d8`. "Reproduced" means the
behaviour was observed with a fresh build.

## Defects

All eight defects of the original list have been fixed: hiding of definitions,
`FRNDMODE`, the sign of `-0.x` literals and `CALLC` stack argument order in
`fvm_asm.nasm`, the YULARK white space pattern and the branch array overflow in
`fvm_yulark.f`, color 0 in `PEN256`/`PAPER256` in `fvm_library.f`, and
backslashes in string literals in `compressf.c`.

## Limitations

- `F.` prints large numbers wrongly: `1.0E300 F.` gives `10000000000000030`,
  and digits are inexact from about `1.0E16`.
- `LITERAL` is not immediate, so `[ x ] LITERAL` does not compile `x` into a
  definition. Use a `CONSTANT`.
- `EVAL` inside a definition takes effect only after the definition returns.

- Any error ends the interpreter; there is no recovery to the prompt.
- The exit status is 0 after errors.
- `EVAL` nests three levels; a fourth reports "evaluation stack overflow".
- Words longer than 31 characters are split into two words.
- The YULARK tokenizer treats a token cut off by the 1023-character trough
  limit as two tokens (from reading the code).
- Floating-point arguments cannot be passed to C functions in registers.
- Memory words do not validate addresses.
- `UNTIL`, `IF` and other control words are not rejected outside definitions.
- `INT64_MIN -1 /` is not guarded and would fault in `idiv` (from reading the
  code).

## Differences from the top-level README

- The C++ VM mentioned in the tagline is not what runs today: the engine is
  assembly with C helpers.
