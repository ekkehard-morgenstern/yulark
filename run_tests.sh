#!/bin/bash
# Regression tests for the FORTH engine, the YULARK words and compressf.
#
#   ./run_tests.sh              run all tests
#   ./run_tests.sh NAME...      run only the named tests (e.g. hiding astn)
#   ./run_tests.sh -u [NAME...] write the current output as the expected output
#                               (check the result with git diff)
#
# The binaries are built from the current sources in tmp/test-build, so those
# in the project directory are left alone.
#
#   tests/NAME.f           fed to test_yulark, output must match tests/NAME.out
#   tests/NAME.c           C program linked with the engine, same comparison
#   tests/compress/NAME.f  run as is and after compressf, both must match
#                          tests/compress/NAME.out

root=$(cd "$(dirname "$0")" && pwd)
build=$root/tmp/test-build

update=
if [ "$1" == "-u" ]; then
    update=1
    shift
fi
selected=" $* "

rm -rf "$build"
mkdir -p "$build" || exit 1
cp "$root"/*.f "$root"/*.c "$root"/*.nasm "$root"/build_test_*.sh "$build" || exit 1

export TMPDIR=$build
cd "$build" || exit 1
if ! bash -e ./build_test_yulark.sh >build.log 2>&1; then
    cat build.log
    echo "BUILD FAILED"
    exit 1
fi

passed=0
failed=0

wanted() {
    [ "$selected" == "  " ] || [[ "$selected" == *" $1 "* ]]
}

# check NAME EXPECTED-FILE STATUS: compare the output in ./actual
check() {
    local name=$1 expected=$2 status=$3
    if [ -n "$update" ] && [ "$status" == 0 ]; then
        cp actual "$expected"
    fi
    if [ "$status" == 0 ] && cmp -s "$expected" actual; then
        passed=$((passed + 1))
        echo "ok    $name"
    else
        failed=$((failed + 1))
        echo "FAIL  $name (exit status $status)"
        diff <(cat -v "$expected") <(cat -v actual) | head -20
    fi
}

for src in "$root"/tests/*.f; do
    name=$(basename "$src" .f)
    wanted "$name" || continue
    timeout 10 ./test_yulark <"$src" >actual 2>&1
    check "$name" "${src%.f}.out" $?
done

for src in "$root"/tests/*.c; do
    name=$(basename "$src" .c)
    wanted "$name" || continue
    if gcc -Wall -Werror -O2 -no-pie -o "$name" "$src" \
        fvm_asm.o fvm_aux.o fvm_library_c.o -lm >actual 2>&1; then
        timeout 10 "./$name" </dev/null >actual 2>&1
    fi
    check "$name" "${src%.c}.out" $?
done

for src in "$root"/tests/compress/*.f; do
    name=$(basename "$src" .f)
    wanted "$name" || continue
    expected=${src%.f}.out
    timeout 10 ./test_yulark <"$src" >actual 2>&1
    check "$name (source)" "$expected" $?
    if ./compressf <"$src" >compressed.f 2>actual; then
        timeout 10 ./test_yulark <compressed.f >actual 2>&1
    fi
    check "$name (compressed)" "$expected" $?
done

# compressf must reject unterminated input
if wanted compress-errors; then
    status=0
    for input in '." open' '( open' 'RE/ open'; do
        if printf '%s' "$input" | ./compressf >/dev/null 2>&1; then
            echo "accepted: $input"
            status=1
        fi
    done >actual
    : >empty
    check compress-errors empty $status
fi

echo "$passed passed, $failed failed"
[ $failed == 0 ] && [ $passed != 0 ]
