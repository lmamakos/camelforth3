CR .( Loading map words...)

HEX
CODE getmap ( caddr -- )
  D5 C,         \ push de
  3A C, 04D3 ,  \ ld a,($04d3)
  F5 C,         \ push af
  3A C, GBASE 2 + , \ ld a,(basegr+2)
  A7 C,         \ and a
  28 C, 13 C,   \ jr z,done
  32 C, 04D3 ,  \ ld ($04d3),a
  D3 C, D3 C,   \ out ($d3),a
  2A C, GBASE , \ ld hl,(basegr)
  CB C, FC C,   \ set 7,h
  CB C, F4 C,   \ set 6,h
  50 C,         \ ld d,b
  59 C,         \ ld e,c
  01 C, 0800 ,  \ ld bc,2048
  ED C, B0 C,   \ ldir
  F1 C,         \ done: pop af
  32 C, 04D3 ,  \ ld ($04d3),a
  D3 C, D3 C,   \ out ($d3),a
  D1 C,         \ pop de
  C1 C,         \ pop bc
NEXT

CODE putmap ( caddr -- )
  D5 C,         \ push de
  3A C, 04D3 ,  \ ld a,($04d3)
  F5 C,         \ push af
  3A C, GBASE 2 + , \ ld a,(basegr+2)
  A7 C,         \ and a
  28 C, 14 C,   \ jr z,done
  32 C, 04D3 ,  \ ld ($04d3),a
  D3 C, D3 C,   \ out ($d3),a
  ED C, 5B C, GBASE , \ ld de,(basegr)
  CB C, FA C,   \ set 7,d
  CB C, F2 C,   \ set 6,d
  60 C,         \ ld h,b
  69 C,         \ ld l,c
  01 C, 0800 ,  \ ld bc,2048
  ED C, B0 C,   \ ldir
  F1 C,         \ done: pop af
  32 C, 04D3 ,  \ ld ($04d3),a
  D3 C, D3 C,   \ out ($d3),a
  D1 C,         \ pop de
  C1 C,         \ pop bc
NEXT
DECIMAL
