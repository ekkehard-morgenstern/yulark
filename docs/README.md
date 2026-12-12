# YULARK documentation

YULARK is a programming language system under construction. It consists of
two layers:

1. **FORTH engine** ("FVM"): an indirect-threaded FORTH for x86-64 Linux,
   written in NASM assembly, with a library written in FORTH and a few C
   support functions. This layer is functional.
2. **YULARK language front end**: a BASIC-like language that is to be parsed
   into syntax trees and compiled to FORTH threaded code. It is written in
   FORTH and runs on the engine. At present it has a tokenizer and syntax tree
   helpers; there is no parser or code generator yet.

The project is licensed under GPL v3 or later (see `../LICENSE`). According to
the source headers, programs created with YULARK do not fall under that
license.

## Documents

| Document | Content |
|---|---|
| [building.md](building.md) | Requirements, build scripts, running the programs |
| [architecture.md](architecture.md) | Engine internals, memory layout, build pipeline |
| [forth-reference.md](forth-reference.md) | Words provided by the engine and library |
| [yulark.md](yulark.md) | The YULARK front end and the planned language |
| [known-issues.md](known-issues.md) | Defects and limitations found while documenting |

## Source layout

### FORTH engine

| File | Content |
|---|---|
| `fvm_asm.nasm` | Nucleus: inner and outer interpreter, compiler, primitives |
| `fvm_aux.c` | C helpers: heap allocation, POSIX regular expressions, debug output |
| `fvm_library.f` | FORTH library: strings, regex literals, ANSI terminal control, hex dump |
| `compressf.c` | Build tool: strips comments and excess whitespace from FORTH source |
| `compf2src.c` | Build tool: turns FORTH text into a C string constant |
| `run_tests.sh`, `tests/` | Regression tests, see [building.md](building.md#testing) |
| `test_fvm.c` | Stand-alone driver for the engine |

### YULARK front end

| File | Content |
|---|---|
| `fvm_yulark.f` | Tokenizer and syntax tree helpers |
| `test_yulark.c` | Driver: loads the library, then the front end |
| `language.txt` | Design notes and expression grammar (mostly German) |

### Earlier C++ code and experiments

None of these are part of `test_fvm` or `test_yulark`.

| File | Content |
|---|---|
| `buffer.*`, `iobuffer.*`, `infile.*`, `textinfile.*`, `utilities.*` | Buffered line-oriented file input, exercised by `test_textinfile.cpp` |
| `keyword.*` | Keyword table of the planned language |
| `forthvm.*`, `types.hpp` | Early C++ VM declarations; the README-level design moved to assembly |
| `test_fpowl_*` | Experiment for floating-point power |
| `test_nconv*` | Experiment for floating-point to text conversion |
| `test_outn.c`, `sizes.c` | Small scratch programs |
| `test.f`, `fvm_retest.f` | Sample FORTH input |
| `abinotes.txt` | Notes on the x86-64 System V calling convention |
