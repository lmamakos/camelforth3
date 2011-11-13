; ======================================================================
; CamelForth Extras - Sprinter version
; ======================================================================

; This file defines extra modules for the Sprinter version of CamelForth.
; WORDSET_ZSTRING is required for standard ANS file wordset on the Sprinter.


define  SPRINTER_WINDOWS
define  SPRINTER_GRAPHICS
define  SPRINTER_DIRS

; ======================================================================
; DO NOT MODIFY BEYOND HERE
; ======================================================================

; A project file is now built based on the options selected

if BUILD_PRJFILE


if SPRINTER_WINDOWS
        defm    "windows.spr"&$0d&$0a
endif
if SPRINTER_GRAPHICS
        defm    "graphics.spr"&$0d&$0a
endif
if SPRINTER_DIRS
        defm    "dirs.spr"&$0d&$0a
endif
        defm    "exeend.spr"&$0d&$0a


endif ; BUILD_PRJFILE
