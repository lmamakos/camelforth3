; ======================================================================
; CamelForth: Software cursor display code fragment (system-dependent)
; System: Sprinter
; ======================================================================


; This file contains a code fragment which displays a cursor at the
; current screen position. The current position must be preserved.
; Ideally, the cursor should not obliterate the underlying character,
; but if so it must save this so it can be replaced when the cursor
; is hidden again (in the "curshide.frg" fragment).
; It must preserve BC/IX/IY.


; Sprinter version

        call    sprinter_cursor         ; we use the same routine for
                                        ; cursor on/off (in startup.dep)
