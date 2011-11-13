; ======================================================================
; CamelForth: EXE header (Sprinter-specific)
; ======================================================================

; This fragment is included twice: once for the EXE header itself,
; and once for a copy used by SAVE-EXE

        defm    "EXE"                           ; EXE ID
        defb    $00                             ; EXE version
        defw    loadaddr-exeheader              ; code offset low
        defw    $0000                           ; code offset high
if SPRINTER_GRAPHICS
        defw    gsubsysst-loadaddr
else
        defw    exeend-loadaddr                 ; end-beg; primary loader
endif ; SPRINTER_GRAPHICS
        defw    0,0,0                           ; 3 reserved words
        defw    $8100                           ; load address
        defw    binary_start+$8100-$c100        ; start address
        defw    $bfee                           ; stack address
