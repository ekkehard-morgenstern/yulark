# Known issues and limitations

Found while documenting the source at commit `a5564d8`. "Reproduced" means the
behaviour was observed with a fresh build.

## Defects

Issues 1 to 4 of the original list (hiding of definitions, `FRNDMODE`, the
sign of `-0.x` literals, `CALLC` stack argument order) have been fixed in
`fvm_asm.nasm`. The remaining numbers are unchanged.

### 5. The YULARK white space pattern is wrong

`YU-RE-WHTSPC` is `^[ \t\r\n]*`. In a POSIX bracket expression the backslash
is literal, so this matches space, `\`, `t`, `r`, `n`, but not tab or newline.
Reproduced: `   test1` is read as `est1`, and a leading tab stops the
tokenizer. The pattern needs the actual control characters or `[[:space:]]`.

### 6. `YU-ASTN-ADDBR` overflows the branch array

`2 PICK YU-ASTN-ALO-BR + @` reads the allocation count from the new branch, not
from the parent (`3 PICK`). The array stays at 10 slots. Reproduced: after 11
branches, `NUM-BR` is 11 and `ALO-BR` is 10, so the 11th write is out of
bounds.

### 7. `PEN256` and `PAPER256` cannot select color 0

`0 PEN256` sends `ESC[38;5m`. Reproduced. `CSA` drops zero arguments.

### 8. `compressf` cuts lines at a backslash inside a string

In library source, `." a\b"` loses everything from the backslash to the end of
the line. Reproduced with `compressf`. Input typed at the prompt is not
affected. The existing regex literals survive because of how their quotes are
balanced.

## Limitations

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
