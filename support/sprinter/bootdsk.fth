CR .( Loading BOOTDSK code word example...)
\ An example of creating a code word accessing DSS/BIOS calls

\ There is currently no assembler, so you must hand-assemble the
\ code for now...

HEX
CODE BOOTDSK ( -- n ior )       \ Begin with CODE (or FCODE, see FASTCODE.TXT)
  C5 C,         \ push bc       \ Push BC (current TOS) on stack
  FD C, E5 C,   \ push iy       \ must preserve IY, IX, DE
  DD C, E5 C,   \ push ix
  D5 C,         \ push de
  06 C, 00 C,   \ ld b,0        \ set B=0 for BOOTDSK
  0E C, 09 C,   \ ld c,$09      \ BOOTDSK call number
  D7 C,         \ rst $10       \ execute DSS call
  D1 C,         \ pop de        \ restore DE, IX, IY
  DD C, E1 C,   \ pop ix
  FD C, E1 C,   \ pop iy
  6F C,         \ ld l,a        \ HL=n, bootdisk number
  26 C, 00 C,   \ ld h,0
  E5 C,         \ push hl       \ place n at 2OS position
  01 C, 0000 ,  \ ld bc,0       \ BC (TOS) = 0 for no error
  30 C, 05 C,   \ jr nc,X       \ move on if no error
  ED C, 44 C,   \ neg
  4F C,         \ ld c,a
  06 C, FE C,   \ ld b,$fe      \ BC (TOS) = -256-DSSerr
                \ X:
NEXT                            \ end with NEXT (or FNEXT, see FASTCODE.TXT)
DECIMAL

