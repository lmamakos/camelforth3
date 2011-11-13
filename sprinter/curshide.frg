; ======================================================================
; CamelForth: Software cursor hide code fragment (system-dependent)
; System: Sprinter
; ======================================================================


; This file contains a code fragment which hides a cursor at the
; current screen position. The current position must be preserved.
; It must preserve BC/IX/IY.


; Sprinter version

        call    sprinter_cursor         ; we use the same routine for
                                        ; cursor on/off (in startup.dep)
