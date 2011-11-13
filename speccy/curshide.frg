; ======================================================================
; CamelForth: Software cursor hide code fragment (system-dependent)
; System: ZX Spectrum (generic 48K+)
; ======================================================================


; This file contains a code fragment which hides a cursor at the
; current screen position. The current position must be preserved.
; It must preserve BC/IX/IY.


; ZX Spectrum version

        call    zx_cursor               ; we use the same routine for
                                        ; cursor on/off (in startup.dep)
