# Building and running

## Requirements

- x86-64 CPU with FPU, Linux (the engine issues Linux system calls directly)
- NASM, GCC, binutils (`objdump`, `nm`); G++ for the C++ test program
- glibc (for `regcomp`/`regexec` with `REG_STARTEND`)

Checked with NASM 2.16.01 and GCC 12.2.0 (Debian).

## Build scripts

Run them from the project root.

| Script | Result |
|---|---|
| `./build_test_fvm.sh` | `test_fvm`: engine plus FORTH library |
| `./build_test_yulark.sh` | `test_yulark`: engine, library and YULARK front end (runs the script above first) |
| `./build_fvm_asm.sh` | Assembles `fvm_asm.o` only, without the `-w+error` flags |
| `./build_test_textinfile.sh` | `test_textinfile` (C++ file input) |
| `./build_test_fpowl.sh` | `test_fpowl` |
| `./build_test_nconv.sh` | `test_nconv` |

Pass `DEBUG` to `build_test_fvm.sh` or `build_test_yulark.sh` for DWARF
symbols and an unstripped binary:

```sh
./build_test_yulark.sh DEBUG
```

In release builds the binaries are stripped, so `nm` reports "no symbols" and
the `.lst` symbol files stay empty. This is harmless.

The scripts do not use `set -e`: after a failed step they continue, possibly
linking stale object files. Read the output from the top.

C code is compiled with `-march=native`, so binaries may not run on other CPUs.

## Running

```sh
./test_fvm                 # interactive FORTH
./test_fvm < script.f      # run a script
./test_yulark              # interactive, with the YULARK words loaded
```

Command line arguments are ignored. Input comes from standard input. When it is
a terminal, a banner is shown and `ok` is printed at each line end.

Leave with `BYE`, `QUIT` or end of input (Ctrl-D).

Most errors (unknown word, stack underflow, division by zero, ...) print a
message to standard error and **end the interpreter**. The exit status is 0
even then.

## A short session

```forth
: SQ DUP * ;
7 SQ .                      \ 49
16 BASE ! FF . DECIMAL      \ FF
0.1 0.2 F+ F.               \ 0.3
S" 2 3 + . " EVAL           \ 5
: HELLO ." Hello" LF ;
HELLO
WORDS
```

## Testing

There is no automated test suite. `test.f` and `fvm_retest.f` (regular
expressions) can be piped into `test_fvm` and checked by eye.
