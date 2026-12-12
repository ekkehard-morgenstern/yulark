# Known issues and limitations

Found while documenting the source at commit `a5564d8`. "Reproduced" means the
behaviour was observed with a fresh build. Nothing has been changed in the
code.

## Defects

### 1. A new definition cannot use the previous word of the same name

```forth
: X 1 . ;
: X X 2 . ;
X               \ ? return stack overflow   (expected: 1 2)
```

Reproduced. In `COLON` (`fvm_asm.nasm`), `CCREATE` leaves the address of the
code field, not of the entry header. Adding 8 to it sets the hidden flag in the
first body cell (later overwritten) instead of in the flags byte, so the word
is visible while being defined.

Possible fix: take the entry from `>LATEST @` before adding 8, as `;` does.
Recursive words, which currently work without `UNHIDE`, would then need it.

### 2. `FRNDMODE` returns the new mode instead of the old one

```forth
3 FRNDMODE .  0 FRNDMODE .   \ prints 3 0, expected 0 3
2.7 F2IT .  2.7 F2I .        \ prints 2 2, expected 2 3
```

Reproduced. `shr rax,10` extracts the RC bits of the newly written control
word; the saved old word is 16 bits higher (`shr rax,26`). As a result `F2IN`,
`F2ID`, `F2IU` and `F2IT` leave the rounding mode changed, which also affects
later floating-point arithmetic.

### 3. `-0.x` literals lose their sign

`-0.5 F.` prints `0.5`. Reproduced. The sign is taken from the integer part,
and `-0` is not negative (`_multMantFract`).

### 4. `CALLC` swaps stack arguments from the seventh on

Calling an 8-argument function with `1` to `8` delivers
`1 2 3 4 5 6 8 7`. Reproduced with a C harness. Stack arguments are pushed
seventh first, but the ABI requires the seventh to be pushed last. Up to seven
arguments are correct.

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

- The README says a definition is hidden while being compiled so that the
  previous one can be referenced; see defect 1.
- The C++ VM mentioned in the tagline is not what runs today: the engine is
  assembly with C helpers.
