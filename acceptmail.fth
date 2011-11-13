CR .( Loading filename handler...)
\ Filename handling via ACCEPT

: bss
   0 ?DO  8 EMIT  LOOP ;

\ A mail handler

: NAME  0" NAME" ;

: rinput ( ..in accept..: a u -- )
   2>R  bss  OVER SPACES  SWAP bss  OVER 2R>
   ROT UMIN 2DUP TYPE >R OVER R@ CMOVE R> TUCK ;

: fmail
   NAME CHECKMAIL IF  1- rinput  THEN ;

\ A filename requester, uses mail handler if flag is true

: getfname ( f -- a u )
   IF  ['] fmail IS (ACC_MAIL)  THEN
   PAD DUP 80 ACCEPT CR
   ['] NOOP IS (ACC_MAIL) ;
