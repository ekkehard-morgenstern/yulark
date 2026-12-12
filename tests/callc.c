// CALLC must pass more than six arguments in the right order
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <stdint.h>

extern const char fvm_library[];
extern size_t fvm_library_size;

extern void fvm_run( void* mem, size_t siz, size_t rsz,
    const char* lib, size_t szlib );

#define MEMSIZE     1048576U
#define RSTKSIZE    65536U

static char memory[MEMSIZE];

// one function per argument count, each printing only what it was passed
static long show1( long a ) {
    printf( "%ld\n",
        a );
    fflush( stdout );
    return a;
}

static long show7( long a, long b, long c, long d, long e, long f, long g ) {
    printf( "%ld %ld %ld %ld %ld %ld %ld\n",
        a, b, c, d, e, f, g );
    fflush( stdout );
    return a;
}

static long show8( long a, long b, long c, long d, long e, long f, long g, long h ) {
    printf( "%ld %ld %ld %ld %ld %ld %ld %ld\n",
        a, b, c, d, e, f, g, h );
    fflush( stdout );
    return a;
}

static long show11( long a, long b, long c, long d, long e, long f, long g, long h, long i, long j, long k ) {
    printf( "%ld %ld %ld %ld %ld %ld %ld %ld %ld %ld %ld\n",
        a, b, c, d, e, f, g, h, i, j, k );
    fflush( stdout );
    return a;
}

int main( int argc, char** argv ) {
    static const struct { int count; uintptr_t func; } calls[] = {
        { 1, (uintptr_t) show1 }, { 7, (uintptr_t) show7 },
        { 8, (uintptr_t) show8 }, { 11, (uintptr_t) show11 }
    };
    static char code[4096];

    // 99 must still be on the stack after the calls
    int len = snprintf( code, sizeof(code), " 99 " );
    for ( size_t n = 0; n < sizeof(calls)/sizeof(calls[0]); ++n ) {
        for ( int a = 1; a <= calls[n].count; ++a ) {
            len += snprintf( code+len, sizeof(code)-len, "%d ", a );
        }
        len += snprintf( code+len, sizeof(code)-len, "%d %ju CALLC . LF ",
            calls[n].count, (uintmax_t) calls[n].func );
    }
    len += snprintf( code+len, sizeof(code)-len, ". LF " );

    char* src = (char*) malloc( fvm_library_size + len );
    if ( src == 0 ) return EXIT_FAILURE;
    memcpy( src, fvm_library, fvm_library_size );
    memcpy( src + fvm_library_size, code, len );

    fvm_run( memory, MEMSIZE, RSTKSIZE, src, fvm_library_size + len );

    free( src );
    return EXIT_SUCCESS;
}
