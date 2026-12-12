/*
*   YULARK - a virtual machine written in C++
*   Copyright (C) 2025  Ekkehard Morgenstern
*
*   This program is free software: you can redistribute it and/or modify
*   it under the terms of the GNU General Public License as published by
*   the Free Software Foundation, either version 3 of the License, or
*   (at your option) any later version.
*
*   This program is distributed in the hope that it will be useful,
*   but WITHOUT ANY WARRANTY; without even the implied warranty of
*   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
*   GNU General Public License for more details.
*
*   You should have received a copy of the GNU General Public License
*   along with this program.  If not, see <https://www.gnu.org/licenses/>.
*
*   NOTE: Programs created with YULARK do not fall under this license.
*
*   CONTACT INFO:
*       E-Mail: ekkehard@ekkehardmorgenstern.de
*       Mail: Ekkehard Morgenstern, Mozartstr. 1, D-76744 Woerth am Rhein,
*             Germany, Europe
*/
#include <stdlib.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>
#include <strings.h>

// Removes comments and excess white space from FORTH source. It reads word by
// word, like the interpreter does, so that the contents of string and regular
// expression literals are copied unchanged.

#define MAXWORD 256

static bool isspc( int c ) {
    return c == ' ' || c == '\t' || c == '\r' || c == '\n' || c == '\0';
}

static void fail( const char* msg ) {
    fprintf( stderr, "compressf: %s\n", msg );
    exit( EXIT_FAILURE );
}

// read the next word; returns the character that ended it
static int rdword( char* buf ) {
    size_t len = 0;
    int c;
    do { c = fgetc( stdin ); } while ( c != EOF && isspc(c) );
    while ( c != EOF && !isspc(c) ) {
        if ( len >= MAXWORD-1 ) fail( "word too long" );
        buf[len++] = (char) c;
        c = fgetc( stdin );
    }
    buf[len] = '\0';
    return c;
}

// copy the next character, which must exist
static int copych( const char* errmsg ) {
    int c = fgetc( stdin );
    if ( c == EOF ) fail( errmsg );
    fputc( c, stdout );
    return c;
}

// copy a string literal up to and including the closing quote
static void copystr( void ) {
    while ( copych( "unterminated string" ) != '"' );
}

// copy a regular expression literal, including the options after the slash
static void copyregex( void ) {
    for (;;) {
        int c = copych( "unterminated regular expression" );
        if ( c == '/' ) break;
        if ( c == '\\' ) copych( "unterminated regular expression" );
    }
    for (;;) {
        int c = fgetc( stdin );
        if ( c == EOF || isspc(c) ) break;
        fputc( c, stdout );
    }
}

static bool isword( const char* word, const char* const* list ) {
    for ( ; *list; ++list ) {
        if ( strcasecmp( word, *list ) == 0 ) return true;
    }
    return false;
}

int main( int argc, char** argv ) {
    // words followed by a string literal
    static const char* const strwords[] = { ".\"", "S\"", "Z\"", "C\"", 0 };
    // words that read a name when executed outside of a definition
    static const char* const namewords[] = {
        "CREATE", "CCREATE", "VARIABLE", "CONSTANT", "ARRAY", "'CFA", 0
    };

    bool indef = false;     // inside a colon definition
    bool isname = false;    // next word is a name, don't interpret it

    for (;;) {
        char word[MAXWORD];
        int delim = rdword( word );
        if ( word[0] == '\0' ) break;

        if ( !isname && strcmp( word, "\\" ) == 0 ) {
            while ( delim != '\n' && delim != EOF ) delim = fgetc( stdin );
            continue;
        }
        if ( !isname && strcmp( word, "(" ) == 0 ) {
            int c;
            do { c = fgetc( stdin ); } while ( c != ')' && c != EOF );
            if ( c == EOF ) fail( "unterminated comment" );
            continue;
        }

        fputs( word, stdout );

        if ( isname ) {
            isname = false;
        } else if ( isword( word, strwords ) ) {
            // the one space character after the word is not part of the string
            fputc( ' ', stdout );
            copystr();
        } else if ( strcasecmp( word, "RE/" ) == 0 ) {
            fputc( ' ', stdout );
            copyregex();
        } else if ( strcmp( word, ":" ) == 0 ) {
            indef = isname = true;
        } else if ( strcmp( word, ";" ) == 0 ) {
            indef = false;
        } else if ( !indef && isword( word, namewords ) ) {
            isname = true;
        }

        fputc( ' ', stdout );
    }

    return EXIT_SUCCESS;
}
