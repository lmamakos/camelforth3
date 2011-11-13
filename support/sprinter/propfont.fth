CR .( Loading proportional font conversion code...)
\ Code to convert Anton Enin's 640-mode proportional fonts (see aprint
\ example) into fonts used by CamelForth
\ Doesn't clip wide glyphs (they may be usable in 640 mode) but does
\ show warning

HEX
CODE CNVGLYPH ( src dest bytewidth -- )   \ Convert a single glyph
  E1 C,         \ pop hl        \ HL=dest
  DD C, E3 C,   \ ex (sp),ix    \ IX=src
  D5 C,         \ push de
                \ .lineloop
  06 C, 08 C,   \ ld b,8        \ 8 rows
                \ .rowloop
  DD C, 7E C, 00 C, \ ld a,(ix+0)
  DD C, 23 C,   \ inc ix
  17 C,         \ rla           \ Fc=left column
  CB C, 12 C,   \ rl d          \ rotate into D
  1F C,         \ rra
  1F C,         \ rra           \ Fc=right column
  CB C, 13 C,   \ rl e          \ rotate into E
  10 C, F2 C,   \ djnz rowloop
  72 C,         \ ld (hl),d
  23 C,         \ inc hl
  73 C,         \ ld (hl),e
  23 C,         \ inc hl
  0D C,         \ dec c
  20 C, E9 C,   \ jr nz,lineloop
  D1 C,         \ pop de
  DD C, E1 C,   \ pop ix
  C1 C,         \ pop bc
NEXT
DECIMAL

: CNVFONT ( src dest -- )       \ Convert font
   DUP >R
   256 0 DO  OVER I + C@ 2*
             DUP 8 > IF  CR ." WARNING: Wide glyph " I . DUP .  THEN
             OVER I + C!
         LOOP
   256 +
   256 0 DO  OVER DUP I + >R
             R@ 256 + C@  R@ 512 + C@  256 * + +
             OVER R@ C@ CNVGLYPH
             R> C@ 2* +
         LOOP
   NIP CR ." Final font size in bytes: " R> - . ;
