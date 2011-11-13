; ======================================================================
; CamelForth: Character Output code fragment (system-dependent)
; System: Sprinter
; ======================================================================


; This file contains a code fragment which outputs the character
; in A to the standard output, and is used in the file "io.dep"
; It must preserve BC/DE/HL/IX/IY.

; As this file will be "include"d multiple times, no labels can be
; used; if this is necessary, it should simply be a "call" to a routine
; defined elsewhere ("startup.dep" is a good place).


; Sprinter version
; The sprinter_charout routine is defined in startup.dep

        call    sprinter_charout

