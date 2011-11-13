; Z88 CamelForth
; camelini.s (Z88 Initialisation & Reset routines)
	module camel
	include	"#packages.def"
        ORG     $C000     ; ROM start in segment 3
; We store some information here, so the application creation utilities
; can access it when making Forth package clients.
	defw	rejoincfentry	; where to enter the code
	defw	cfver		; our version
	defw	cam_dor		; where our DOR is
; The reset routines for Z88
; These are entered from jumps in the card header - any application which
; is a client of CamelForth must have their entry point in the card header
; as well.
; CamelForth only enters here
.mainentry
IF CF_DEBUG
	call	$8000		; invoke Intuition from segment 2
ENDIF
        ld      hl,clients
        inc     (hl)            ; even standard CF is a client
        ld      hl,stduinit
; Applications join the code here
.rejoincfentry
        ld      (uinitadd),hl
	push	bc		; ensure extra dummy cell on stack
	ld	(initsp),sp	; save initial parameter SP
                                ; (left in segment 0 as initialised by OZ)
	jp	COLD		; enter top-level Forth word
; Application DOR
defc    in_bank =     $3F
.cam_dor        defb      0,0,0   ; links to parent, brother, son
	defb	0,0,0
	defw	pkg_block	; we've got a package
	defb	in_bank
	defb	$83	; DOR type - application
	defb	indorend-indorstart
.indorstart     defb      '@'     ; key to info section
	defb	ininfend-ininfstart
.ininfstart     defw      0
	defb	'C'	; application key
IF CF_DEBUG
	defb	95	; 23.75K contigious RAM for debug builds
ELSE
	defb	0	; default contigious RAM (8K or 40K)
ENDIF
	defw	0	; overhead
        defw    0       ; unsafe workspace
     	defw   	0	; safe workspace
	defw	fake_entry
IF CF_DEBUG
	defb	0	; bank bindings
	defb	in_bank	; if only 8K RAM, segment 2 is ROM
	defb	in_bank-1	; Intuition debugger
	defb	in_bank	; CamelForth
ELSE
	defb	0	; bank bindings
	defb	in_bank	; if only 8K RAM, segments 2 & 3 are ROM
	defb	in_bank	; to help prevent memory corruption
	defb	in_bank
ENDIF
	defb	$22	; BAD application, preserve screen on preemption
	defb	1	; caps lock ON
.ininfend       defb      'H'     ; key to help section
	defb	inhlpend-inhlpstart
.inhlpstart     defw      cam_dor ; no topics
	defb	in_bank
	defw	cam_dor		; no commands
	defb	in_bank
	defw	in_help		; help screen
	defb	in_bank
	defw	cam_dor		; no tokens
	defb	in_bank
.inhlpend       defb      'N'     ; key to name section
	defb	innamend-innamstart
IF CF_DEBUG
.innamstart     defm      "CamelDebug"&0
ELSE
.innamstart	defm	  "CamelForth"&0
ENDIF
.innamend       defb      $FF
.indorend
; Help entries
.in_help        defm      $7F&$7F
.versionmsg     defm	"Z88 CamelForth v"
	defm	((cfver/$100)+'0')&"."&(((cfver/$10)~$f)+'0')&((cfver~$f)+'0')&" "
.endversionmsg
	include	"camelver.def"
	defb	0
; Package Information Block
.pkg_block
	defb	$1E		; package ID
	defm	"P"
        defb      $0E             ; highest routine number
	defw	call_inf	; fth_inf (00)
	defw	call_ayt	; fth_ayt (02)
	defw	call_bye	; fth_bye (04)
	defw	call_dat	; fth_dat (06)
	defw	call_exp	; fth_exp (08)
	defw	call_in		; fth_in (0a)
	defw	call_reg	; fth_reg (0c)
	defw	call_drg	; fth_drg (0e)
; The standard package calls
defc    seg3    =     $04D3
defc    seg3p   =     $0D3
defc	seg2    =     $04D2
defc	segp2   =     $0D2
defc    clients =     $04EA           ; our byte in segment 0
defc	datbank =     $04E9           ; our other byte
.call_inf
	ld	a,(seg3)
	ld	b,a	
	ld	hl,inf_mess	; BHL=package name
	ld	c,$01		; need version 1.0
        ld      de,cfver	; our version number
.call_ayt
	and	a		; plug in call_ayt here, as always okay
	ret
.inf_mess
	defm	"Forth"&0
.call_bye
	ld	a,(clients)
	and	a
	jr	z,byeok		; continue if no current clients
	ld	a,rc_use
	scf			; else "in use" error
	ret
.byeok	ld	a,(datbank)
	and	a
	ret	z		; success if no bank allocated
	call_pkg(pkg_bfr)	; else deallocate (Packages must be available
				; when _bye is called, so this always succeeds)
	xor	a		; "success"
	ld	(datbank),a	; and clear away bank
	ret
.call_dat
	ld	bc,0
	ld	d,b
	ld	e,b		; no resources used
	ld	a,(datbank)
	and	a
	jr	z,datok		; valid if no bank allocated
	ex	af,af'
	ld	a,(seg2)
	ex	af,af'
	ld	(seg2),a
	out	(segp2),a	; bind it in
	push	hl
	ld	de,($8002)	; DE=bytes "let out"
	ld	hl,16384
	and	a
	sbc	hl,de
	ex	de,hl		; DE=bytes in use by Forth itself
	pop	hl
	ex	af,af'
	ld	(seg2),a
	out	(segp2),a	; rebind seg2
.datok	ld	a,(clients)	; number of clients
	and	a
	ret
.call_exp
	ld	a,rc_unk
	scf
	ret
; Registration of client applications (BYE deals with deregistration)
; This is now moved to romheader.asm to save space
; Registration and deregistration of client packages (they do most of the
; work - we do the bare minimum here)
.call_reg
	ld	hl,datbank
	ld	a,(hl)
	and	a
	jr	nz,regok	; okay if bank already available
	ld	a,bnk_even
	call_pkg(pkg_bal)	; get an even bank
	ret	c		; exit if error
	ld	(hl),a		; store it
	ld	a,(seg2)
	ex	af,af'		; save current seg2
	ld	a,(hl)
	ld	(seg2),a
	out	(segp2),a	; bind our new bank in
	push	hl
	ld	hl,$8000	; start of seg2
	xor	a
	ld	b,a
	ld	(hl),3		; data layout version "3"
.bnkclr	inc	hl
	ld	(hl),a
	djnz	bnkclr		; clear the next 256 bytes
	pop	hl
	ex	af,af'
	ld	(seg2),a
	out	(segp2),a	; restore seg2 binding
.regok	inc	hl
	inc	(hl)		; increment number of clients
	ret			; carry will be clear at this point
.call_drg
	ld	hl,clients
	dec	(hl)		; decrement number of clients
	and	a
	ret
; Z88 CamelForth
; cameldep.s (model-dependent words)
; Note that although the original Z80 CamelForth released by Bradford J.
; Rodriguez was fairly easily portable to other machines and even processors,
; this is no longer really the case due to the massive amount of extra
; Z80 & Z88-specific words and optimisations added.
;C ALIGN    --                         align HERE
defw 0
.word_link_1
defb 5
defm "ALIGN"
defb 128+0
.ALIGN
call docolon
	defw EXIT
;C ALIGNED  addr -- a-addr       align given addr
defw word_link_1
.word_link_2
defb 7
defm "ALIGNED"
defb 128+0
.ALIGNED
call docolon
	defw EXIT
;C CELL+    a-addr1 -- a-addr2      add cell size
;   2 + ;
defw word_link_2
.word_link_3
defb 5
defm "CELL+"
defb celpln-celplf
.CELLPLUS
.celplf inc bc
        inc bc
.celpln
jp next_code
;C CELLS    n1 -- n2            cells->adrs units
defw word_link_3
.word_link_4
defb 5
defm "CELLS"
defb cellsn-cellsf
.CELLS
.cellsf sla c
	rl b
.cellsn
jp next_code
;C CHAR+    c-addr1 -- c-addr2   add char size
defw word_link_4
.word_link_5
defb 5
defm "CHAR+"
defb chplsn-chplsf
.CHARPLUS
.chplsf inc bc
.chplsn
jp next_code
;C CHARS    n1 -- n2            chars->adrs units
defw word_link_5
.word_link_6
defb 5
defm "CHARS"
defb 128+0
.CHARS
call docolon
	defw EXIT
;C >BODY    xt -- a-addr      adrs of param field
;   3 + @ ;                     Z80 (3 byte CALL)
defw word_link_6
.word_link_7
defb 5
defm ">BODY"
defb tobodn-tobodf
.TOBODY
.tobodf ld hl,3
	add hl,bc
	ld c,(hl)
	inc hl
	ld b,(hl)
.tobodn
jp next_code
; I called this word ,XT before I discovered that
; it is defined in the ANSI standard as COMPILE,.
; On a DTC Forth this simply appends xt (like , )
; but on an STC Forth this must append 'CALL xt'.
; For Z88 CamelForth, in standard compile mode we just compile the xt,
; but in "fast" mode we copy the required code or cause an exception.
;X COMPILE,  xt --         append execution token
;   usr_fastcomp C@
;   IF  DUP CFA>FCA C@ 127 AND
;       ?DUP 0= IF  DUP C@ CD =
;		    OVER @ DUP docon =
;                   SWAP docreate = OR OVER AND
;		    IF  DROP CFA>PFA @ ,LIT
;                   ELSE  OVER @ dovalue = AND
;			  IF  CFA>PFA @
;			      C5 C, 4BED , ,
;			  ELSE  -4095 THROW
;			  THEN
;                   THEN
;               ELSE
;                   HERE OVER ALLOT SWAP CMOVE
;               THEN
;   ELSE  ,
;   THEN ;
defw word_link_7
.word_link_8
defb 8
defm "COMPILE"&$2c
defb 0
.COMMAXT
.COMMABRANCH
	ld a,(usr_fastcomp)
	and a
	jp z,COMMA
	push bc
        dec bc
        ld a,(bc)
        and 127
	jr z,CMXT2
	exx
	ld b,0
	ld c,a				; BC=codesize
	ld hl,(usr_curds)
	ld e,(hl)
	inc hl
	ld d,(hl)			; DE=DP
	ex (sp),hl			; HL=code address, TOS=add of DP+1
	ldir				; do the copy
	pop hl
	ld (hl),d
	dec hl
	ld (hl),e			; set new DP
	exx
	pop bc				; get new TOS
jp next_code
.CMXT2	pop hl
	ld a,(hl)
	cp $cd
	jr nz,CMXT3
	inc hl
	ld c,(hl)
	inc hl
	ld b,(hl)		; BC=code address
	inc hl
	push hl
	ld hl,docon
	and a
	sbc hl,bc
	jr z,CMXT4
	ld hl,docreate
	and a
	sbc hl,bc
	jr z,CMXT4
	ld hl,dovalue
	and a
	sbc hl,bc
	jr nz,CMXT3
	pop hl
	ld c,(hl)
	inc hl
	ld b,(hl)		; BC=value address
	push bc
	ld bc,$4bed		; ld bc,()
	push bc
	ld bc,$c5		; push bc
	call docolon
	defw CCOMMA,COMMA,COMMA,EXIT
.CMXT4	pop hl
	ld c,(hl)
	inc hl
	ld b,(hl)		; BC=constant value/variable address
	jp COMMALIT
.CMXT3	ld bc,-4095
	jp THROW		; error if "unfastable" word
;Z !CF    adrs cfa --   set code action of a word
;   0CD OVER C!         store 'CALL adrs' instr
;   1+ ! ;              Z80 VERSION
; Depending on the implementation this could
; append CALL adrs or JUMP adrs.
defb 0
.STORECF
	ld h,b
	ld l,c
	pop bc
	ld (hl),$0cd
	inc hl
	ld (hl),c
	inc hl
	ld (hl),b
	pop bc
jp next_code
;Z ,CF    adrs --       append a code field
;   HERE !CF 3 ALLOT ;  Z80 VERSION (3 bytes)
defb 0
.COMMACF
call docolon
        defw HERE,STORECF,LIT,3,ALLOT,EXIT
;Z !COLON   --      change code field to docolon
;   docolon-adrs LATEST @ NFA>CFA !CF -1 CELLS ALLOT ;
; This should be used immediately after CREATE.
; Colon definitions don't need a pointer to the body, as
; codespace is always the same as namespace
; This is made a distinct word, because on an STC
; Forth, colon definitions have no code field.
defb 0
.STORCOLON
call docolon
        defw LIT,docolon,LATEST,FETCH,NFATOCFA
	defw STORECF,LIT,-2,ALLOT,EXIT
;C IMMEDIATE	--		make last definition immediate
defw word_link_8
.word_link_9
defb 9
defm "IMMEDIATE"
defb 0
.IMMEDIATE
	ld hl,(usr_latest)
	ld a,(hl)
	inc a
	add a,l
	ld l,a
	ld a,h
	adc a,0
	ld h,a
	set 7,(hl)
jp next_code
; CONTROL STRUCTURES ============================
; These words allow Forth control structure words
; to be defined portably.
;Z ,BRANCH   xt --    append a branch instruction
; xt is the branch operator to use, e.g. qbranch
; or (loop).  It does NOT append the destination
; address.  On the Z80 this is equivalent to ,XT.
;Z ,DEST   dest --        append a branch address
; This appends the given destination address to
; the branch instruction.  On the Z80 this is ','
; ...other CPUs may use relative addressing.
; Not defined for Z88 - just equates to COMMA (in camelhi.s)
;Z !DEST   dest adrs --    change a branch dest'n
; Changes the destination address found at 'adrs'
; to the given 'dest'.  On the Z80 this is '!'
; ...other CPUs may need relative addressing.
; MACHINE CODE TOOLS ============================
;X CODE		"<spaces>name" --	Create code definition
;   NSDS CREATE -5 ALLOT ;
defw word_link_9
.word_link_10
defb 4
defm "CODE"
defb 0
.CODE
call docolon
	defw NSDS,CREATE,LIT,-5,ALLOT,EXIT
;Z NEXT		--		Finish code definition
;   0C3 C, next_code , ;
defw word_link_10
.word_link_11
defb 4
defm "NEXT"
defb 0
.NEXT
call docolon
	defw LIT,$0C3,CCOMMA
	defw LIT,next_code,COMMA,EXIT
;Z FCODE	"<spaces>name" -- cfa		Create "fast" code definition
;   CODE HERE ;
defw word_link_11
.word_link_12
defb 5
defm "FCODE"
defb 0
.FCODE
call docolon
        defw CODE,HERE,EXIT
;Z FNEXT	cfa --				Finish "fast" code definition
;   HERE OVER - SWAP 1 CHARS - C! NEXT ;
defw word_link_12
.word_link_13
defb 5
defm "FNEXT"
defb 0
.FNEXT
call docolon
        defw HERE,OVER,MINUS,SWOP,ONEMINUS,CSTORE,NEXT,EXIT
;Z (ENDFAST)	--				Exit fast inline code and
;						continue with colon definition
; This is a special definition which is executed with a call from inline code
.BRENDFAST
	pop de				; IP=return address
ex de,hl
ld e,(hl)
inc hl
ld d,(hl)
inc hl
ex de,hl
jp (hl)
;Z {		--				Start inlining fast code
;    1 usr_fastcomp C!
;    HERE CELL+ , ; IMMEDIATE
defw word_link_13
.word_link_14
defb 1
defm "{"
defb 128+0
.LCURLY
call docolon
	defw ONE,LIT,usr_fastcomp,CSTORE
	defw HERE,CELLPLUS,COMMA,EXIT
;Z }		--				End inlining fast code
;    0 usr_fastcomp C!
;    CD C, ['] (ENDFAST) , ; IMMEDIATE
defw word_link_14
.word_link_15
defb 1
defm "}"
defb 128+0
.RCURLY
call docolon
	defw ZERO,LIT,usr_fastcomp,CSTORE
	defw LIT,$cd,CCOMMA,LIT,BRENDFAST,COMMA,EXIT
; Z88 CamelForth
; multi.s (Multiprogramming)
; Words that execute PAUSE:
; EKEY (every 10ms)
; MS (every 10 ms)
; GFILL/GSHADE/GPATTERN (every line)
; GELLIPSE/GCIRCLE (every "step")
; REFILL (every block or file read)
;Z #TASKS	( -- addr )		Variable containing # active tasks
defw word_link_15
.word_link_16
defb 6
defm "#TASKS"
defb 0
.NUMTASKS
call docon
    	defw usr_numtasks
;Z LINK		( -- addr )		Variable containing link to next task
defw word_link_16
.word_link_17
defb 4
defm "LINK"
defb linkn-linkf
.LINK
.linkf	push bc
	push iy
	pop hl
	ld bc,usr_link
	add hl,bc
	ld b,h
	ld c,l
.linkn
jp next_code
;Z TERM		( -- addr )		LINK of the terminal task
defw word_link_17
.word_link_18
defb 4
defm "TERM"
defb 0
.TERM
call docon
    	defw pertask_start
; Each task has space reserved for a data stack, return stack and the "per
; task" region of user variables. The terminal task just has swapout space
; for the data stack reserved: this is done the first time that a task is
; created.
; Layout of region is:
;     LINK:					per-task uservariables
;     LINK+pertask_size:			data stack bottom
;     LINK+pertask_size+DATA_STACK_SIZE		return stack bottom
; First byte after region at LINK+pertask_size+DATA_STACK_SIZE+RET_STACK_SIZE
;Z TASK:	( "name" -- )		Create a new task
;   CURDS @ RAM
;   usr_s0 @ 0=				if necessary allocate terminal swap spc
;   IF  DATA_STACK_SPACE ALLOT  HERE usr_s0 ! THEN
;   CREATE  DATA_STACK_SPACE RET_STACK_SPACE pertask_size + + ALLOT
;   CURDS ! ;
defw word_link_18
.word_link_19
defb 5
defm "TASK:"
defb 0
.TASKCOLON
call docolon
	defw CURDS,FETCH,RAM
	defw LIT,pertask_start+usr_s0,FETCH,ZEROEQUAL,QBRANCH,CTASK1
	defw LIT,DATA_STACK_SIZE,ALLOT
	defw HERE,LIT,pertask_start+usr_s0,STORE
.CTASK1	defw CREATE
	defw LIT,DATA_STACK_SIZE+RET_STACK_SIZE+pertask_size,ALLOT
	defw CURDS,STORE,EXIT
;Z PAUSE	( -- )			Switch to next task (DEFERred)
;   DEFER PAUSE
defw word_link_19
.word_link_20
defb 5
defm "PAUSE"
defb 0
.PAUSE
call dodefer
    	defw usr_pause
; Separate versions of EKEY are provided for single and multi-tasked
; environments; the single version uses OS_IN and therefore allows the Z88
; to time out and switch off as normal. The multi version uses OS_TIN and
; therefore never times out.
;Z SINGLE	( -- )			Disable multitasking
;   ['] NOOP IS PAUSE
;   ['] EKEYS IS EKEY ;
defw word_link_20
.word_link_21
defb 6
defm "SINGLE"
defb 0
.SINGLE
    	ld hl,NOOP
	ld (usr_pause),hl
	ld hl,EKEYS
	ld (usr_ekey),hl
jp next_code
;Z MULTI	( -- )			Enable multitasking
;   ['] (PAUSE) IS PAUSE
;   ['] EKEYM IS EKEY ;
defw word_link_21
.word_link_22
defb 5
defm "MULTI"
defb 0
.MULTI
    	ld hl,BRPAUSE
	ld (usr_pause),hl
	ld hl,EKEYM
	ld (usr_ekey),hl
jp next_code
; Unfortunately, OZ requires that the machine stack be located below $2000
; in segment 0 when making OZ or pacakge calls, so we must swap the data
; stack to a reserved space when we switch tasks, swapping the data stack
; of the next task in to segment 0. Generally speaking, the data stack is
; going to be far smaller than the 128 cells allowed, so we take the trouble
; to calculate the actual size we need to transfer.
;Z (PAUSE)				Switch to next task
defb 0
.BRPAUSE
    	push bc				; save TOS
	push ix				; save RP
	push de				; save IP
	ld hl,0
	add hl,sp
	ld (iy+usr_ticksp),l		; store SP into task's 'SP
	ld (iy+usr_ticksp+1),h
	ex de,hl
	ld hl,(initsp)
	and a
	sbc hl,de
	ld b,h
	ld c,l				; BC=size of stack to save
	ld hl,(initsp)
	dec hl				; HL=initsp-1, top address to save
	ld e,(iy+usr_s0)
	ld d,(iy+usr_s0+1)
	dec de
	lddr				; copy stack from seg 0 into task space
	ld l,(iy+usr_link)
	ld h,(iy+usr_link+1)
	push hl
	pop iy				; set IY to UP of next task in chain
	ld l,(iy+usr_ticksp)
	ld h,(iy+usr_ticksp+1)
	ld sp,hl			; get new task's SP from 'SP
	ex de,hl
	ld hl,(initsp)
	and a
	sbc hl,de
	ld b,h
	ld c,l				; BC=size of stack to restore
	ld l,(iy+usr_s0)
	ld h,(iy+usr_s0+1)
	dec hl
	ld de,(initsp)
	dec de
	lddr				; copy stack from task space into seg 0
	pop de				; restore IP
	pop ix				; restore RP
	pop bc				; restore TOS
ex de,hl
ld e,(hl)
inc hl
ld d,(hl)
inc hl
ex de,hl
jp (hl)
;Z AWAKE?	( task -- a|0 )		If active, gives address of LINK in
;   >R #TASKS @ LINK			previous task
;   BEGIN  OVER
;   WHILE  SWAP 1- OVER @ DUP R@ =
;          IF  R> 2DROP DROP EXIT  THEN
;          ROT DROP
;   REPEAT
;   R> 2DROP DROP ZERO ;
defw word_link_22
.word_link_23
defb 6
defm "AWAKE?"
defb 0
.AWAKEQ
call docolon
    	defw TOR,NUMTASKS,FETCH,LINK
.awake1	defw OVER,QBRANCH,awake2
	defw SWOP,ONEMINUS,OVER,FETCH,DUP,RFETCH,EQUAL
	defw QBRANCH,awake3
	defw RFROM,TWODROP,DROP,EXIT
.awake3 defw ROT,DROP
	defw BRANCH,awake1
.awake2	defw RFROM,TWODROP,DROP,ZERO,EXIT
;Z SLEEP	( task -- )		Remove task from chain unless TERM
;   DUP TERM <>
;   IF  DUP AWAKE? ?DUP
;       IF  OVER @		( task prev next )
;           SWAP !  -1 #TASKS +!
;       THEN
;   THEN  DROP ;
defw word_link_23
.word_link_24
defb 5
defm "SLEEP"
defb 0
.SLEEP
call docolon
    	defw DUP,TERM,NOTEQUAL,QBRANCH,sleep1
	defw DUP,AWAKEQ,QDUP,QBRANCH,sleep1
	defw OVER,FETCH
	defw SWOP,STORE,MINUSONE,NUMTASKS,PLUSSTORE
.sleep1	defw DROP,EXIT
;Z STOP		( -- )			Puts current task to sleep
;   LINK SLEEP (PAUSE) ;
defw word_link_24
.word_link_25
defb 4
defm "STOP"
defb 0
.STOP
call docolon
    	defw LINK,SLEEP,BRPAUSE,EXIT
;Z WAKE		( task -- )		Inserts task into chain
;   DUP AWAKE? 0=
;   IF  DUP DUP LINK DUP @ 	( new new new curr next )
;       ROT ! !
;       1 #TASKS +!
;   THEN DROP ;
defw word_link_25
.word_link_26
defb 4
defm "WAKE"
defb 0
.WAKE
call docolon
   	defw DUP,AWAKEQ,ZEROEQUAL,QBRANCH,wake1
	defw DUP,DUP,LINK,DUP,FETCH
	defw ROT,STORE,STORE
	defw ONE,NUMTASKS,PLUSSTORE
.wake1	defw DROP,EXIT
;Z PURGE	( -- )			Kill all processes and ret to TERM
;   LINK				Does NOT disable multitasking
;   BEGIN  @ DUP SLEEP #TASKS 1 =  UNTIL
;   DROP PAUSE ;
defw word_link_26
.word_link_27
defb 5
defm "PURGE"
defb 0
.PURGE
call docolon
    	defw LINK
.purge1	defw FETCH,DUP,SLEEP
	defw NUMTASKS,FETCH,ONE,EQUAL
	defw QBRANCH,purge1
	defw DROP,PAUSE,EXIT
; The top-level word for each non-TERM task is the deferred word
; RUN, which normally just ensures any THROWn exceptions are caught
; and the task gracefully stopped. Users could reimplement this to report
; exceptions, for example.
;Z RUN	( xt -- )			Top-level word in subsidiary tasks
;   DEFER RUN ;				
defw word_link_27
.word_link_28
defb 3
defm "RUN"
defb 0
.RUN
call dodefer
    	defw usr_runtask
;Z (RUN)	( xt -- )		Default action for RUN
;   CATCH DROP STOP ;
defw word_link_28
.word_link_29
defb 5
defm "(RUN)"
defb 0
.BRRUN
call docolon
    	defw CATCH,DROP,STOP,EXIT
;Z TASK!	( xt task -- )		Set up a task ready to WAKE
;   LINK OVER pertask_size CMOVE		( copy current user vars )
;   DUP pertask_size+DATA_STACK_SIZE+RET_STACK_SIZE +
;   DUP >R OVER usr_r0 + !			( set R0 )
;   DUP pertask_size+DATA_STACK_SIZE +
;   DUP >R OVER usr_lp + !			( set LP )
;   R@ OVER usr_s0 + !				( set S0 )
;   R> R> OVER 4 - !				( "push" RP=R0 2nd)
;   usr_runtask OVER 6 - !			( "push" IP=usr_runtask 1st)
;   ROT SWAP 2 - !				( "push" TOS=xt 3rd)
;   initsp @ 6 - SWAP usr_ticksp + ! ;		( store SP in 'SP )
defw word_link_29
.word_link_30
defb 5
defm "TASK!"
defb 0
.TASKSTORE
call docolon
	defw LINK,OVER,LIT,pertask_size,CMOVE
	defw DUP,LIT,pertask_size+DATA_STACK_SIZE+RET_STACK_SIZE,PLUS
	defw DUP,TOR,OVER,LIT,usr_r0,PLUS,STORE
	defw DUP,LIT,pertask_size+DATA_STACK_SIZE,PLUS
	defw DUP,TOR,OVER,LIT,usr_lp,PLUS,STORE
	defw RFETCH,OVER,LIT,usr_s0,PLUS,STORE
	defw RFROM,RFROM,OVER,LIT,4,MINUS,STORE
	defw LIT,usr_runtask,OVER,LIT,6,MINUS,STORE
	defw ROT,SWOP,LIT,2,MINUS,STORE
	defw LIT,initsp,FETCH,LIT,6,MINUS,SWOP,LIT,usr_ticksp,PLUS,STORE
	defw EXIT
; Z88 CamelForth
; camellow.s (Primitives for Z88)
	include "#stdio.def"
	include "#fileio.def"
	include	"#memory.def"
	include "#error.def"
	include	"#saverst.def"
	include "#time.def"
	include "#integer.def"
	include "#director.def"
	include "#syspar.def"
	include	"#dor.def"
	include	"#map.def"
	include	"#screen.def"
; Initial stack pointer
;Z S0       -- a-addr     end of parameter stack
defb 0
.S0
	push bc
	ld bc,(initsp)
jp next_code
; Initial return stack pointer (per task)
;Z R0			-- a-addr	End of return stack
defb 0
.R0
	push bc
	ld c,(iy+usr_r0)
	ld b,(iy+usr_r0+1)
jp next_code
; Bad application memory to give back to system
;Z HOLE			-- a-addr	Hole to give back (2 cells)
defw word_link_30
.word_link_31
defb 4
defm "HOLE"
defb 0
.HOLE
call docon
	defw usr_hole
; Deferred words
;Z (RC_QUIT)	--	RC_QUIT action
;   DEFER (RC_QUIT)
defw word_link_31
.word_link_32
defb 9
defm "(RC_QUIT)"
defb 0
.BRRCQUIT
call dodefer
	defw usr_quit
;Z (RC_DRAW)	--	RC_DRAW action
;   DEFER (RC_DRAW)
defw word_link_32
.word_link_33
defb 9
defm "(RC_DRAW)"
defb 0
.BRRCDRAW
call dodefer
	defw usr_draw
;Z (RC_ESC)	--	RC_ESC action
;   DEFER (RC_ESC)
defw word_link_33
.word_link_34
defb 8
defm "(RC_ESC)"
defb 0
.BRRCESC
call dodefer
	defw usr_esc
;Z (KEY)	--	KEY special keys action
;   DEFER (KEY)
defw word_link_34
.word_link_35
defb 5
defm "(KEY)"
defb 0
.BRKEY
call dodefer
	defw usr_brkey
;Z CAMEL		--		Cold start for CamelForth
;   CINIT ." Z88 CamelForth vX.YZ"
;   QUIT ;
defw word_link_35
.word_link_36
defb 5
defm "CAMEL"
defb 0
.CAMEL
call docolon
	defw CINIT
	defw LIT,versionmsg,LIT,endversionmsg-versionmsg,TYPE
	defw QUIT,EXIT
;Z OS_ESC		reason -- results	ESCape handling
defw word_link_36
.word_link_37
defb 6
defm "OS_ESC"
defb ozescn-ozescf
.OSESC
.ozescf ld a,c          ; A=reason
	call_oz(os_esc)
	push af
	pop bc		; TOS=results
.ozescn
jp next_code
;Z ESCAPE		--		ESCAPE standard RC_ESC vector
;   1 OS_ESC DROP TRUE ABORT" Escape" ;
.escheader
defw word_link_37
.word_link_38
defb 6
defm "ESCAPE"
defb 0
.ESCAPE
call docolon
	defw ONE,OSESC,DROP
	defw TRUE,LIT,escheader+2	; use word's own name as message
	defw COUNT,QABORT
; Subroutine used to test error code in A and execute any appropriate
; vectored word
.vector ret nc          ; exit if no error
	push af		; save error code
	push de		; save IP
	push bc		; save TOS
	push hl		; save W
	ld de,retrn
        ld hl,(usr_quit)
	cp rc_quit
	jr z,dovect
        ld hl,(usr_draw)
	cp rc_draw
	jr nz,norcdr
	xor a
	ld (basegr+2),a	; disable graphics on RC_DRAW
	jr dovect
.norcdr ld hl,(usr_esc)
	cp rc_esc
	jr nz,novect	; if none of these errors, don't execute a vector
.dovect jp (hl)         ; execute vector
.retrn  defw novect       ; re-enter code
.novect pop hl          ; restore W
	pop bc		; restore TOS
	pop de		; restore IP
	pop af		; restore error code
	ret
; GENERAL-PURPOSE PRIMITIVES
;Z 0PAD		-- addr		Null-terminated string scratch area
defw word_link_38
.word_link_39
defb 4
defm "0PAD"
defb 0
.ZEROPAD
call docon
        defw usr_zpad
;Z S>0   c-addr n -- c-addr'   Convert string to null-terminated
defw word_link_39
.word_link_40
defb 3
defm "S>0"
defb strnun-strnuf
.STRTONUL
.strnuf pop hl          ; HL=source address
	ld b,0		; ensure count < 256 to avoid memory corruption
	push de		; save IP
	ld de,usr_zpad
	ld a,c
	and a
	jr z,STRTONUL2	; skip copy if zero length
	ldir		; copy
.STRTONUL2
	ld a,c
	ld (de),a	; add nul
	pop de
	ld bc,usr_zpad	; TOS=address of null-terminated string (0PAD)
.strnun
jp next_code
; MAILBOXING/NULL-TERMINATED STRINGS
;Z (0")		-- c-addr	run-time action of 0"
;   R> COUNT OVER SWAP + ALIGNED >R ;
defb 0
.BRZQUOTE
call docolon
	defw RFROM,COUNT,OVER,SWOP,PLUS,TOR,EXIT
;Z 0"		"ccc<quote>" --	compile null-terminated string
;   POSTPONE (0")  HERE (")
;   DUP C@ 1+ SWAP C!
;   0 C, ; IMMEDIATE
defw word_link_40
.word_link_41
defb 2
defm "0"&$22
defb 128+0
.ZQUOTE
call docolon
	defw LIT,BRZQUOTE,COMMAXT,HERE,BRQUOTE
	defw DUP,CFETCH,ONEPLUS,SWOP,CSTORE
	defw ZERO,CCOMMA,EXIT
;Z 0TYPE        c-addr --       Type null-terminated string
defw word_link_41
.word_link_42
defb 5
defm "0TYPE"
defb ztypn-ztypf
.ZTYPE
.ztypf  ld h,b
        ld l,c
        call_oz(gn_sop)
        pop bc
.ztypn
jp next_code
;Z CHECKMAIL	c-addr -- c-addr n true | false		Check for mail
defw word_link_42
.word_link_43
defb 9
defm "CHECKMAIL"
defb endmail-chkmail
.CHECKMAIL
.chkmail push de                ; save IP
	ld d,b
	ld e,c
	ld hl,usr_zpad
	ld bc,255
	ld a,4		; SR_RPD, read mailbox data
	call_oz(os_sr)
	pop de		; restore IP
	jr c,nomail	; move on if mail not found
	push hl		; 3OS=buffer address
	push bc		; 2OS=data length
	ld bc,-1	; true, got mail
	jr endmail
.nomail ld bc,0         ; false, no mail
.endmail
jp next_code
;Z SENDMAIL	c-addr1|0 c-addr2 n --	Send data to mailbox
defw word_link_43
.word_link_44
defb 8
defm "SENDMAIL"
defb smailn-smailf
.SENDMAIL
.smailf pop hl          ; HL=data address
	ex de,hl
	ex (sp),hl
	ex de,hl	; save IP, DE=mailtype
	ld a,3		; SR_WPD, write mailbox data
	call_oz(os_sr)
	pop de		; restore IP
	pop bc		; get new TOS
.smailn
jp next_code
; CONSOLE I/O =============================================================
;Z CEMIT     c --    output character to standard output
defw word_link_44
.word_link_45
defb 5
defm "CEMIT"
defb cemtn-cemtf
.CEMIT
.cemtf  ld a,c          ; A=TOS
	pop bc		; get new TOS
	call_oz(os_out)
.cemtn
jp next_code
;Z CTYPE     c-addr +n --	type line to console
defw word_link_45
.word_link_46
defb 5
defm "CTYPE"
defb ctypen-ctypef
.CTYPE
.ctypef pop hl          ; HL=address
	jr ctyp2
.ctyp1  ld a,(hl)       ; get next char
	inc hl
	call_oz(os_out)
	dec bc
.ctyp2  ld a,b
	or c
	jr nz,ctyp1
	pop bc		; get new TOS
.ctypen
jp next_code
;X EMIT?   -- f    test if output device ready
defw word_link_46
.word_link_47
defb 5
defm "EMIT?"
defb 0
.EMITQUERY
call docon
	defw -1		; always true
;X PAGE		start new page of output
defw word_link_47
.word_link_48
defb 4
defm "PAGE"
defb 0
.PAGE
call docolon
	defw LIT,12,EMIT,EXIT
;X AT-XY   x y --    move cursor to (x,y)
;   1 EMIT [CHAR] 3 EMIT [CHAR] @ EMIT
;   SWAP 32 + EMIT 32 + EMIT ;
defw word_link_48
.word_link_49
defb 5
defm "AT-XY"
defb 0
.ATXY
call docolon
	defw ONE,EMIT,LIT,51,EMIT,LIT,64,EMIT
	defw SWOP,LIT,32,PLUS,EMIT,LIT,32,PLUS,EMIT,EXIT
;X EKEY     -- u    get event code from standard input (deferred)
;   DEFER EKEY
defw word_link_49
.word_link_50
defb 4
defm "EKEY"
defb 0
.EKEY
call dodefer
	defw usr_ekey
;Z EKEYM	    -- u    get event code from standard input (multi version)
defb 0
.EKEYM
call docolon
	defw mkey2
.mkey2	push bc		; move TOS to 2OS
	call mrkey
	and a
	jr z,mkyevent	; move on if we have a key event code
	ld b,0		; just an ordinary character
	cp $7f
	jr nz,mkeyend
	ld a,$08	; substitute BS for Z88 DEL
	jr mkeyend
.mkyevent call mrkey    ; get another code
	ld b,1		; special events have codes 100h upwards
.mkeyend ld c,a         ; TOS=char/code
	jp EXIT
; Subroutine used to interrogate OZ for a key code
.mrkey  ld de,mrkey2
	jp PAUSE	; allow other tasks to run
.mrkey2	defw mrkey3
.mrkey3	ld bc,1		; only wait 1/100s for a key
	call_oz(os_tin)
	ret nc
	cp rc_time
	jr z,mrkey	; if it was a timeout, loop back
	scf
	call vector	; execute appropriate error vector word
	pop hl		; discard return address
	ld bc,256
	jp EXIT
;Z EKEYS	    -- u    get event code from standard input (single version)
defb 0
.EKEYS
	push bc		; move TOS to 2OS
	call srkey
	and a
	jr z,skyevent	; move on if we have a key event code
	ld b,0		; just an ordinary character
	cp $7f
	jr nz,skeyend
	ld a,$08	; substitute BS for Z88 DEL
	jr skeyend
.skyevent call srkey    ; get another code
	ld b,1		; special events have codes 100h upwards
.skeyend ld c,a         ; TOS=char/code
jp next_code
; Subroutine used to interrogate OZ for a key code
.srkey  call_oz(os_in)
	ret nc
	call vector	; execute appropriate error vector word
	pop hl		; discard return address
	ld bc,256
jp next_code
;X EKEY?     -- f    return true if event waiting
defw word_link_50
.word_link_51
defb 5
defm "EKEY?"
defb ekeyqn-ekeyqf
.EKEYQUERY
.ekeyqf push bc         ; move TOS to 2OS
	call_oz(os_xin)
	ccf
	sbc a,a		; A=0 if input not available, -1 if may be 
	ld c,a
	ld b,a		; TOS=flag
.ekeyqn
jp next_code
;X EKEY>CHAR  u -- u false | c true     convert key event to char
;   DUP 256 < ;
defw word_link_51
.word_link_52
defb 9
defm "EKEY>CHAR"
defb 0
.EKEYTOCHAR
call docolon
	defw DUP,LIT,256,LESS,EXIT
;Z PENDING-CHAR  -- addr    User variable holding a pending key character
defb 0
.PENDINGCHAR
call docon
	defw usr_pending
;X KEY?  -- f	 return true if char waiting
;   PENDING-CHAR @ 0< IF  BEGIN  EKEY?  WHILE  EKEY EKEY>CHAR
;   IF  PENDING-CHAR ! TRUE EXIT  THEN  (KEY)  REPEAT
;   FALSE EXIT  THEN  TRUE ;
defw word_link_52
.word_link_53
defb 4
defm "KEY?"
defb 0
.KEYQUERY
call docolon
	defw PENDINGCHAR,FETCH,ZEROLESS,QBRANCH,KEYQY5
.KEYQY2 defw EKEYQUERY,QBRANCH,KEYQY4,EKEY,EKEYTOCHAR
	defw QBRANCH,KEYQY3,PENDINGCHAR,STORE,TRUE,EXIT
.KEYQY3 defw BRKEY,BRANCH,KEYQY2
.KEYQY4 defw FALSE,EXIT
.KEYQY5 defw TRUE,EXIT
;C CKEY  -- c    get keyboard character
;   PENDING-CHAR @ 0< IF  BEGIN  EKEY EKEY>CHAR 0=  WHILE  (KEY)   REPEAT
;   EXIT  THEN  PENDING-CHAR @  -1 PENDING-CHAR ! ;
defw word_link_53
.word_link_54
defb 4
defm "CKEY"
defb 0
.CKEY
call docolon
	defw PENDINGCHAR,FETCH,ZEROLESS,QBRANCH,KEY4
.KEY2   defw EKEY,EKEYTOCHAR,ZEROEQUAL,QBRANCH,KEY3,BRKEY
	defw BRANCH,KEY2
.KEY3   defw EXIT
.KEY4   defw PENDINGCHAR,FETCH,MINUSONE,PENDINGCHAR,STORE,EXIT
;X MS     u --		wait at least u milliseconds
defw word_link_54
.word_link_55
defb 2
defm "MS"
defb 0
.MS
call docolon
	defw PAUSE	; allow other tasks to run
.stMS	defw stMS+2
	ld l,10		; only run other tasks every 10ms
.reMS   ld a,b
	or c
	jr z,endMS
	push bc
	ld bc,133
.reMS2  dec bc
	ld a,b
	or c
	jr nz,reMS2
	pop bc
	dec bc
	dec l
	jr nz,reMS
	ld de,stMS
	jp PAUSE	; allow other tasks to run
.endMS  pop bc          ; get new TOS
	jp EXIT
;Z INTT&D ( -- addr )		 get machine time & date (internal)
defw word_link_55
.word_link_56
defb 6
defm "INTT&D"
defb inttdn-inttdf
.INTTD
.inttdf push bc         ; save TOS
	push de		; save IP
	ld de,usr_zpad+3
	call_oz(gn_gmd)
	dec de
	ld a,(de)
	ld c,a		; C=low byte of machine date
	ld de,usr_zpad
	call_oz(gn_gmt)
	pop de		; restore IP
	ld bc,usr_zpad	; TOS=address
.inttdn
jp next_code
;Z INT>T&D	addr -- s min h d mth y
defw word_link_56
.word_link_57
defb 7
defm "INT>T&D"
defb 0
.INTTOTD
	ld (ix-1),e
	ld (ix-2),d	; save IP above top of return stack
	ld h,b
	ld l,c		; HL=address of internal time
	ld e,(hl)
	inc hl
	ld d,(hl)
	inc hl
	ld b,(hl)
	inc hl
	ld (ix-3),l
	ld (ix-4),h	; save address of internal date
	ex de,hl	; BHL=internal time
	ld c,0
	ld de,100
	call_oz(gn_d24)
	ld e,60
	call_oz(gn_d24)
	push de		; stack seconds
	ld e,60
	call_oz(gn_d24)
	push de		; stack minutes
	push hl		; stack hours
	ld h,(ix-4)
	ld l,(ix-3)
	ld c,(hl)
	inc hl
	ld b,(hl)
	inc hl
	ld a,(hl)	; ABC=internal date
	call_oz(gn_die)
	ld a,c
	and 31
	ld c,a
	ld a,b
	ld b,0
	push bc		; stack day
	ld c,a
	push bc		; stack month
	ld b,d
	ld c,e		; TOS=year
	ld d,(ix-2)
	ld e,(ix-1)	; restore IP
jp next_code
;X TIME&DATE ( -- s m h d m y )		 get current time & date
;   INTT&D INT>T&D ;
defw word_link_57
.word_link_58
defb 9
defm "TIME&DATE"
defb 0
.TIMEANDDATE
call docolon
	defw INTTD,INTTOTD,EXIT
;X BYE     i*x --    exit application
defw word_link_58
.word_link_59
defb 3
defm "BYE"
defb byen-byef
.BYE
.byef   ld sp,(initsp)  ; restore initial SP
	pop bc		; and get rid of dummy value
	xor a		; no error to display
        ld hl,clients
        dec (hl)        ; remove our instance from #clients
        call_oz(os_bye)
.byen
; Subroutine to get the current cursor position and place it in
; HL. AF will be corrupted.
.getcursor      push bc
	push de
	ld bc,nq_wcur
	xor a
	call_oz(os_nq)			; get current cursor
	ld h,b
	ld l,c				; HL=cursor
	pop de
	pop bc
	ret
;Z AT?		-- x y
defw word_link_59
.word_link_60
defb 3
defm "AT?"
defb atqn-atqf
.ATQ
.atqf   push bc         ; push TOS
	call getcursor
	ld c,h
	ld b,0		; TOS=y
	ld h,b
	push hl		; 2OS=x
.atqn
jp next_code
; OZ FEATURES =============================================================
;Z *CLI  c-addr n --	Invoke the CLI
defw word_link_60
.word_link_61
defb 4
defm "*CLI"
defb 0
.STARCLI
call docolon
	defw SWOP,OVER,STRTONUL,dostarcli
.dostarcli
	ld h,b
	ld l,c		; HL=address
	pop bc
	ld b,0		; C=length of string
	push de		; save IP, just in case
	call_oz(dc_icl)
	pop de		; restore IP
	pop bc		; get new TOS
	jp EXIT
;Z *NAME  c-addr n --	Name the current instantiation of CamelForth
defw word_link_61
.word_link_62
defb 5
defm "*NAME"
defb 0
.STARNAME
call docolon
	defw STRTONUL,dostarname
.dostarname
	ld h,b
	ld l,c
	call_oz(dc_nam)
	pop bc		; get new TOS
	jp EXIT
; LOW-LEVEL FILE WORDS =================================================
;X BIN		fam1 -- fam2
;   ;
defw word_link_62
.word_link_63
defb 3
defm "BIN"
defb 128+0
.BIN
call docolon
	defw EXIT
;X R/O		     -- fam
;   1 CONSTANT R/O
defw word_link_63
.word_link_64
defb 3
defm "R/O"
defb 0
.RSLASHO
call docon
	defw 1
;X W/O		     -- fam
;   2 CONSTANT W/O
defw word_link_64
.word_link_65
defb 3
defm "W/O"
defb 0
.WSLASHO
call docon
	defw 2
;X R/W		     -- fam
;   3 CONSTANT R/W
defw word_link_65
.word_link_66
defb 3
defm "R/W"
defb 0
.RSLASHW
call docon
	defw 3
;X CREATE-FILE	caddr u fam -- fileid ior
;   >R 2DUP W/O (OPEN-FILE) ?DUP
;   IF  2SWAP 2DROP R> DROP
;   ELSE  CLOSE-FILE DROP R> OPEN-FILE  THEN ;
defw word_link_66
.word_link_67
defb 11
defm "CREATE-FILE"
defb 0
.CREATEFILE
call docolon
	defw TOR,TWODUP,WSLASHO,BROPENFILE,QDUP
	defw QBRANCH,cfile2
	defw TWOSWAP,TWODROP,RFROM,DROP,EXIT
.cfile2 defw CLOSEFILE,DROP,RFROM,OPENFILE
.cfile3 defw EXIT
;X OPEN-FILE	caddr u fam -- fileid ior
;   DUP W/O = IF  DROP R/W  THEN
;   (OPEN-FILE) ;
defw word_link_67
.word_link_68
defb 9
defm "OPEN-FILE"
defb 0
.OPENFILE
call docolon
	defw DUP,WSLASHO,EQUAL
	defw QBRANCH,opfil2
	defw DROP,RSLASHW
.opfil2 defw BROPENFILE,EXIT
;X DELETE-FILE	caddr u -- ior
defw word_link_68
.word_link_69
defb 11
defm "DELETE-FILE"
defb 0
.DELETEFILE
call docolon
	defw STRTONUL,dfile2
.dfile2 ld h,b
	ld l,c
	ld b,0
	call_oz(gn_del)
        jp setior       ; go to set result codes
;X FILE-POSITION	fileid -- ud ior
defw word_link_69
.word_link_70
defb 13
defm "FILE-POSITION"
defb 0
.FILEPOSITION
	ld a,1		; reason: FA_PTR
.osfrm  push de         ; save IP
	push bc
	ex (sp),ix	; save RP, IX=fileid
	ld de,0
	call_oz(os_frm)
	ex de,hl	; HLBC=result
	pop ix
	pop de		; restore RP & IP
	push bc
	push hl		; stack result
        jp setior2      ; go to set result codes
;X FILE-SIZE	fileid -- ud ior
defw word_link_70
.word_link_71
defb 9
defm "FILE-SIZE"
defb 0
.FILESIZE
	ld a,2		; reason: FA_EXT
	jr osfrm
;X READ-FILE	caddr u1 fileid -- u2 ior
defw word_link_71
.word_link_72
defb 9
defm "READ-FILE"
defb 0
.READFILE
	ex de,hl
	pop de
	ex (sp),hl	; BC=fileid, DE=u1, HL=caddr, IP saved on stack
	push bc
	ex (sp),ix	; IX=fileid, DE=u1, HL=caddr, IP & RP saved on stack
	ld b,d
	ld c,e		; BC=length
	push bc		; save length for later
	ld de,0
	ex de,hl	; HL=0, DE=caddr - move from file to memory
	call_oz(os_mv)
	pop hl		; HL=original length
	pop ix		; restore RP
	pop de		; and IP
	call vector	; execute any appropriate error vector
	push af		; save error code
	and a
	sbc hl,bc	; HL=length moved
	pop af
	push hl		; 2OS=length moved
	jr nc,setior2	; exit if no error
	cp 9
	jr z,setior2	; or if EOF (carry reset)
	scf
	jr setior2	; else set error
;X WRITE-FILE	caddr u1 fileid -- ior
defw word_link_72
.word_link_73
defb 10
defm "WRITE-FILE"
defb 0
.WRITEFILE
	ex de,hl
	pop de
	ex (sp),hl	; BC=fileid, DE=u1, HL=caddr, IP saved on stack
	push bc
	ex (sp),ix	; IX=fileid, DE=u1, HL=caddr, IP & RP saved on stack
	ld b,d
	ld c,e		; BC=length
	ld de,0		; DE=0, HL=caddr - move from memory to file
	call_oz(os_mv)
	pop ix		; restore RP
	pop de		; and IP
	call vector	; execute any appropriate error vector
	jr setior2	; go to set success/error
;Z (OPEN-FILE)	caddr u fam -- fileid ior
defb 0
.BROPENFILE
call docolon
	defw TOR,STRTONUL,RFROM,openf2
.openf2 ld a,c          ; A=access-mode
	pop hl
	ld bc,255	; explicit name length 255, local filename
	push ix
	push de		; save RP & IP
	ld de,usr_zpad	; (place for expanded filename)
	call_oz(gn_opf)
	pop de
	ex (sp),ix	; restore RP & IP; 2OS=fileid
.setior ld bc,0         ; set ior=0 (success)
	jp nc,EXIT	; exit if no error
	ld b,$fe
	neg
	ld c,a		; set ior=-256-A
	jp EXIT
;X CLOSE-FILE	fileid -- ior
defw word_link_73
.word_link_74
defb 10
defm "CLOSE-FILE"
defb exior-cfilef
.CLOSEFILE
.cfilef push bc
	ex (sp),ix	; save RP, get IX=fileid
	call_oz(gn_cl)
	pop ix		; restore RP
.setior2 ld bc,0        ; set ior=0 (success)
	jr nc,exior	; exit if no error
	ld b,$fe
	neg
	ld c,a		; set ior=-256-A
.exior
jp next_code
;X READ-LINE	caddr u1 fileid -- u2 flag ior
defw word_link_74
.word_link_75
defb 9
defm "READ-LINE"
defb 0
.READLINE
        ex de,hl
        pop de
        ex (sp),hl
        push bc
        ex (sp),ix      ; IX=fileid, DE=u1, HL=caddr, IP & RP saved on stack
        push de         ; save max length for later
.rdllp  ld a,d
        or e
        jr z,endrl      ; move on if no more chars to read
        call_oz(os_gb)
        jr c,rlerr      ; if error, move on
        dec de
        ld (hl),a
        inc hl
        cp 13
        jr z,iseol      ; move on if EOL char (CR)
        cp 10
        jr nz,rdllp     ; loop back if not end-of-line (LF)
.iseol  inc de          ; ignore eol terminator in calculations
        pop hl
        sbc hl,de       ; HL=chars read
.rdlok  pop ix          ; restore RP
        pop de          ; restore IP
        push hl         ; 3OS=u2
        ld hl,-1
        push hl         ; 2OS=true
        ld bc,0
        jr exior        ; exit with no error
.endrl  pop hl          ; HL=chars to read=chars read
        jr rdlok
.rlerr  pop hl
        push af
        and a
        sbc hl,de       ; HL=actual chars read
        pop af
        pop ix          ; restore RP
        pop de          ; restore IP
        call vector     ; execute any appropriate error vector
        push hl         ; 3OS=u2
        cp 9
        jr z,rleof      ; move on if EOF error
.rlfail ld hl,0
        push hl         ; else flag=FALSE
        jr setior2
.rleof  ld a,h
        or l
        ld a,9
        jr nz,rlfail    ; fail if some chars were read
        push hl         ; special case: u2=0, flag=0 and ior=0
        ld b,h
        ld c,l
        jr exior
;X WRITE-LINE	caddr u1 fileid -- ior
defw word_link_75
.word_link_76
defb 10
defm "WRITE-LINE"
defb 0
.WRITELINE
	ex de,hl
	pop de
	ex (sp),hl
	push bc
	ex (sp),ix	; IX=fileid, DE=u1, HL=caddr, IP & RP saved on stack
	ld b,d
	ld c,e
	ld de,0
	call_oz(os_mv)
	jr c,wtlerr	; move on if error
	ld a,13
	call_oz(os_pb)
.wtlerr pop ix          ; restore RP
	pop de		; restore IP
	call vector	; execute any appropriate error vector
        jp setior2      ; go to set success/error
;X REPOSITION-FILE	ud fileid -- ior
defw word_link_76
.word_link_77
defb 15
defm "REPOSITION-FILE"
defb 0
.REPOSITIONFILE
	ld a,1		; reason=FA_PTR
.osfwm  pop hl
	ld (ix-1),h
	ld (ix-2),l
	pop hl
	ld (ix-3),h
	ld (ix-4),l	; place position on return stack
	push bc
	ex (sp),ix	; IX=fileid
	pop hl
	push hl		; save RP
	dec hl
	dec hl
	dec hl
	dec hl		; HL=pointer to 4-byte value
	call_oz(os_fwm)
	pop ix		; restore RP
        jp setior2      ; go to set success/error
;Z EXTEND-FILE		ud fileid -- ior
defw word_link_77
.word_link_78
defb 11
defm "EXTEND-FILE"
defb 0
.EXTENDFILE
	ld a,2		; reason=FA_EXT
	jr osfwm
;X RESIZE-FILE		ud fileid -- ior
;   DUP >R FILE-SIZE ?DUP
;   IF  R> DROP >R 2DROP 2DROP R> EXIT  THEN
;   2OVER 2SWAP DU<
;   IF  2DROP R> DROP -279 EXIT  THEN		; RC_FAIL if want to shorten
;   R> EXTEND-FILE ;
defw word_link_78
.word_link_79
defb 11
defm "RESIZE-FILE"
defb 0
.RESIZEFILE
call docolon
	defw DUP,TOR,FILESIZE,QDUP
	defw QBRANCH,resiz2
	defw RFROM,DROP,TOR,TWODROP,TWODROP,RFROM,EXIT
.resiz2 defw TWOOVER,TWOSWAP,DULESS
	defw QBRANCH,resiz3
	defw TWODROP,RFROM,DROP,LIT,-279,EXIT
.resiz3 defw RFROM,EXTENDFILE,EXIT
;X FILE-STATUS		caddr u -- x ior
;  For this Z88 implementation, x is an address of a data structure
;  holding creation & update time & dates, in internal machine format  
;  This may be overwritten on pre-emption or with use of other words
;  that access OZ, so should be moved elsewhere if required
;  Typically, you would immediately convert it to time & date on
;  the stack with INT>T&D
defw word_link_79
.word_link_80
defb 11
defm "FILE-STATUS"
defb 0
.FILESTATUS
call docolon
	defw LIT,6,BROPENFILE			; open DOR handle
	defw DUP,QBRANCH,fstat1,EXIT
.fstat1 defw fstat2
.fstat2 ex (sp),ix              ; save RP, get IX=DOR handle
	push de			; save IP
	ld de,usr_zpad
	ld bc,$4306		; creation time
	ld a,dr_rd
	call_oz(os_dor)
	ld de,usr_zpad+6
	ld bc,$5506		; update time
	ld a,dr_rd		; DR_RD
	call_oz(os_dor)
	ld a,dr_fre
	call_oz(os_dor)
	pop de			; restore IP
	ld ix,usr_zpad
	ex (sp),ix		; restore RP, put 2OS=x
	ld bc,0			; TOS=0, file exists
	jp EXIT
;X FLUSH-FILE		fileid -- ior
;   FILE-POSITION >R 2DROP R> ;		just checks fileid is valid
defw word_link_80
.word_link_81
defb 10
defm "FLUSH-FILE"
defb 0
.FLUSHFILE
call docolon
	defw FILEPOSITION,TOR,TWODROP,RFROM,EXIT
;X RENAME-FILE		caddr1 u1 caddr2 u2 -- ior
;   127 MIN STR>NUL DUP 128 + 128 CMOVE
;   127 MIN STR>NUL <<code>> ;
defw word_link_81
.word_link_82
defb 11
defm "RENAME-FILE"
defb 0
.RENAMEFILE
call docolon
	defw LIT,127,MIN,STRTONUL
	defw DUP,LIT,128,PLUS,LIT,128,CMOVE
	defw LIT,127,MIN,STRTONUL
	defw renam1
.renam1 push de                 ; save IP
	ld h,b
	ld l,c
	ld b,0			; BHL=address of original name
	ld de,usr_zpad+128	; DE=address of new name
	call_oz(gn_ren)
	pop de			; restore IP
	jp setior		; go to set success/error
; Dataspace words ================================
; In the Z88, we have the following dataspaces available:
;	RAM:	RAM, from 2000h to BFFFh
;	ROM2:	ROM in segment 2, from 8000h to BFFFh
;	ROM1:   ROM in segment 1, from 4000h to 7FFFh
; Note that ROM2 and ROM1 overlap with RAM, and are designed to allow
; applications that need more than a single 16K segment of ROM, not
; requiring a full 40K bad application space.
;Z RAM		--		; use RAM dataspace
;   DPS CURDS ! ;
defw word_link_82
.word_link_83
defb 3
defm "RAM"
defb ramn-ramf
.RAM
.ramf   ld hl,usr_dps
	ld (usr_curds),hl
.ramn
jp next_code
;Z ROM2		--		; use segment 2 ROM dataspace
;   DPS 2 + CURDS ! ;
defw word_link_83
.word_link_84
defb 4
defm "ROM2"
defb rom2n-rom2f
.ROM2
.rom2f  ld hl,usr_dps+2
	ld (usr_curds),hl
.rom2n
jp next_code
;Z ROM1		--		; use segment 1 ROM dataspace
;   DPS 4 + CURDS ! ;
defw word_link_84
.word_link_85
defb 4
defm "ROM1"
defb rom1n-rom1f
.ROM1
.rom1f  ld hl,usr_dps+4
	ld (usr_curds),hl
.rom1n
jp next_code
;X UNUSED	-- u		; unused space in current dataspace
;   CURDS @ DPS 4 + = IF  8000  ELSE  C000  THEN
;   HERE - ;
defw word_link_85
.word_link_86
defb 6
defm "UNUSED"
defb 0
.UNUSED
call docolon
	defw CURDS,FETCH,LIT,usr_dps+4,EQUAL
	defw QBRANCH,unuse1
	defw LIT,$8000,BRANCH,unuse2
.unuse1 defw LIT,$0C000
.unuse2 defw HERE,MINUS,EXIT
; Initial user variables =========================
;Z UINIT    -- addr  initial values for user area
;                    Unspecified values are ERASEd by COLD
defw word_link_86
.word_link_87
defb 5
defm "UINIT"
defb uinitn-uinitf
.UINIT
.uinitf push    bc
        ld      bc,(uinitadd)
.uinitn
jp next_code
; The standard CamelForth initial variables
.stduinit
	defw -1		; PENDING-CHAR
	defw CAMEL	; (COLD) vector
	defw BYE	; (RC_QUIT) vector
	defw CINIT	; (RC_DRAW) vector
	defw ESCAPE	; (RC_ESC) vector
	defw 0,0	; HOLE (no hole)
	defw DROP	; (KEY) vector
	defw DROP	; (ACC_EVT) vector
	defw NOOP	; (ACC_MAIL) vector
	defw lastword	; LATEST
	defw usr_wids	; NEXTLIST
	defw lastword	; FORTH-WORDLIST
	defw PKGMIA	; (RC_PNF) vector
	defw lastenv	; E0
	defw $2500	; DPS 0==RAM
	defw $8000	;     1==ROM2
	defw $4000	;     2==ROM1
	defw PKGERR	; (PKGERR) vector
	defw 0,0,0,0	; 8 new wordlists
	defw 0,0,0,0
	defw CEMIT	; EMIT
	defw CKEY	; KEY
	defw CTYPE	; TYPE
	defw NOOP	; PAUSE
	defw BRRUN	; RUN
	defw EKEYS	; EKEY
	defw BRPW	; PW
	defw 0		; 'BUFFER
	defw usr_forth	; CURRENT
	defw 1		; SORDER (9 cells)
	defw usr_forth
	defw 0,0,0,0,0,0,0
	defw usr_dps+0	; CURNS (RAM)
	defw usr_dps+0	; CURDS (RAM)
	defb 0		; #BUFS
	defw pertask_start	; LINK
	defb 0		; GMODE
	defw 10		; BASE
	defw 0		; S0
	defw usr_rstacktop	; R0
;Z #INIT    -- n    #bytes of user area init data
defw word_link_87
.word_link_88
defb 5
defm "#INIT"
defb 0
.NINIT
call docon
        defw usr_initsize
; MAP GRAPHICS ROUTINES ==========================
;Z EXP?	-- flag				Is this Z88 expanded?
defw word_link_88
.word_link_89
defb 4
defm "EXP?"
defb notexp-expqf
.EXPQ
.expqf  push ix
	push de
	ld ix,-1
	ld de,0
	ld a,3		; FA_EOF
	call_oz(os_frm)
	pop de
	pop ix
	push bc
	ld bc,0
	jr nz,notexp	; move on if not expanded
	dec bc
.notexp
jp next_code
; Subroutine to find pixel address HL=x, BC=y
; Returns TOS=corrupt, HL=address, A=pixel, C=segment 2 binding
; and segment 2 bound to graphics area
; Sets carry if pixel out of range on map
; Enter at pixnob to avoid point being fixed to window bounds when
; GMODE bit 2 set
.pixadd bit 2,(iy+usr_gbounds)
	jr z,pixnob	; move on if not forcing points in bounds
	ld a,h
	and a
	jr z,pixxok	; move on if X ok
	rlca
	ld hl,0		; fix to 0 if negative
	jr c,pixxok
	ld hl,255	; or 255 if >255
.pixxok ld a,b
	and a
	jr nz,pixybd	; move on if Y bad
	ld a,c
	cp 64
	jr c,pixnob	; move on if Y ok
.pixybd rlc b
	ld bc,0		; fix to 0 if negative
	jr c,pixnob
        ld bc,63        ; or 63 if >63
.pixnob ld (iy+usr_coords),c  ; set last point plotted (even if out of range)
	ld (iy+usr_coords+1),b
	ld (iy+usr_coords+2),l
	ld (iy+usr_coords+3),h
	ld a,b
	or h
	scf
	ret nz		; exit with carry set if X or Y >255
	ld b,l          ; B=x, C=y
	ld a,c
        cp 64
        ccf
        ret c           ; exit with carry set if Y out of range
        xor 63          ; convert to hardware arrangement (0 at top)
        ld c,a
        ld h,c
        srl h
        srl h
        srl h           ; linedist=y/8*256
        ld a,b
        and 248         ; rowdist=x/8*8
        ld l,a          ; HL=linedist+rowdist
        push hl
        ld a,c
        and 7           ; coldist=y MOD 8
        ld hl,(basegr)
        ld l,a          ; HL=graphicsarea+coldist
        ld a,b          ; A=x
        pop bc
        add hl,bc       ; HL=graphicsarea+coldist+linedist+rowdist
        and 7
        xor 7           ; A=7-(x MOD 8)
        ld b,a
        ld a,(seg2)     ; get current bank 2 binding to C
        ld c,a
        ld a,(basegr+2)
	and a
	scf
	ret z		; exit with carry set if no graphics bank
        ld (seg2),a     ; bind graphics to segment 2
        out (segp2),a
        ld a,1
	and a
	inc b
	dec b
        ret z
.pixad1 rlca
        djnz pixad1
        ret             ; exit with carry reset
;Z GMODE	-- c-addr	Byte variable holding graphic operation modes:
;				if bit 2 set, force all points within window
;				bits 0-1= 0 set pixels
;				          1 reset pixels
;					  2 invert pixels
defw word_link_89
.word_link_90
defb 5
defm "GMODE"
defb gbndn-gbndf
.GMODE
.gbndf  push bc
	push iy
	pop hl
	ld bc,usr_gbounds
	add hl,bc
	ld b,h
	ld c,l
.gbndn
jp next_code
;Z GBASE	-- addr		Address of pointer to graphics base
defw word_link_90
.word_link_91
defb 5
defm "GBASE"
defb 0
.GBASE
call docon
	defw basegr
; Subroutine to affect current pixel according to GMODE
.dopix	bit 0,(iy+usr_gbounds)
	jr nz,pixrst
	bit 1,(iy+usr_gbounds)
	jr nz,pixinv
	or (hl)
	ld (hl),a	; set point
	ret
.pixrst	cpl
	and (hl)
	ld (hl),a	; clear point
	ret
.pixinv	xor (hl)
	ld (hl),a	; invert point
	ret
;Z GPIXEL	x y --          Change pixel at (x,y) according to GMODE
defw word_link_91
.word_link_92
defb 6
defm "GPIXEL"
defb 0
.GPIXEL
	pop hl          ; HL=x, BC=y
        call pixadd
        jr c,pset1      ; no effect if out of range
	call dopix
        ld a,c
        ld (seg2),a     ; rebind segment 2
        out (segp2),a
.pset1  pop bc          ; get new TOS
jp next_code
;Z GSET?	x y --	flag	Test if pixel at (x,y) set
defw word_link_92
.word_link_93
defb 5
defm "GSET?"
defb 0
.GSETQ
	pop hl          ; HL=x, BC=y
	call pixadd
	ld b,0		; false flag
	jr c,gstq2	; use false if out of range
	and (hl)
	jr z,gstq1
	dec b
.gstq1  ld a,c
	ld (seg2),a	; rebind segment 2
	out (segp2),a
.gstq2  ld c,b          ; make flag
jp next_code
;Z GMOVE	x y --		Move plot position to (x,y)
defw word_link_93
.word_link_94
defb 5
defm "GMOVE"
defb gmoven-gmovef
.GMOVE
.gmovef pop hl
	ld (iy+usr_coords),c
	ld (iy+usr_coords+1),b
	ld (iy+usr_coords+2),l
	ld (iy+usr_coords+3),h
	pop bc		; new TOS
.gmoven
jp next_code
;Z GPOS?	-- x y		Get plot position
defw word_link_94
.word_link_95
defb 5
defm "GPOS?"
defb gposqn-gposqf
.GPOSQ
.gposqf push bc         ; save old TOS
	ld l,(iy+usr_coords+2)
	ld h,(iy+usr_coords+3)
	push hl
	ld c,(iy+usr_coords)
	ld b,(iy+usr_coords+1)
.gposqn
jp next_code
;Z (OPENMAP)      id --       Open window to 256-pixel map
defb 0
.BROPENMAP
	ld hl,255	; width of window to use
        ld a,c
        add a,'0' ; A=window number
        ld bc,3		; MP_GRA
        call_oz(os_map)
	jr c,opmap2	; move on if couldn't
        ld hl,0
        ld b,h
        ld a,sc_hr0
        call_oz(os_sci)
        push bc
        push hl
        call_oz(os_sci)
        pop hl
        pop bc
        set 7,h
        res 6,h         ; force segment 2 address
        ld (basegr),hl  ; save address
        ld a,b
        ld (basegr+2),a ; save bank
.opmap2 pop bc          ; get new TOS
jp next_code
;Z OPENMAP	id --		Open 256-pixel map
;   EXP? IF  (OPENMAP) GPAGE  ELSE  DROP  THEN ;
defw word_link_95
.word_link_96
defb 7
defm "OPENMAP"
defb 0
.OPENMAP
call docolon
	defw EXPQ,QBRANCH,opmp1
	defw BROPENMAP,GPAGE,EXIT
.opmp1  defw DROP
.opmp2  defw EXIT
;Z GPAGE	--		Clear graphics area
defw word_link_96
.word_link_97
defb 5
defm "GPAGE"
defb 0
.GPAGE
	ld a,(seg2)
	push af		; save segment 2 binding
	ld a,(basegr+2)
	and a
	jr z,gpage2	; move on if no graphics area
	ld (seg2),a
	out (segp2),a	; page in graphics area
	push bc
	push de
	ld hl,(basegr)
	ld (hl),0
	ld d,h
	ld e,l
	inc de
	ld bc,256*64/8-1	; size of graphics area in bytes
	ldir		; clear it
	pop de
	pop bc
.gpage2 pop af
	ld (seg2),a	; repage original
	out (segp2),a
	xor a
	ld (iy+usr_coords),a	; reset last plotted coords
	ld (iy+usr_coords+1),a
	ld (iy+usr_coords+2),a
	ld (iy+usr_coords+3),a
jp next_code
; Subroutine to draw a line from last coordinates across HL=X, up BC=Y
.drawline ld a,b
	rlca
	ld a,c
	ld d,1
	jr nc,gline1	; move on if Y positive
	neg
	ld d,-1
.gline1 ld b,a          ; B=ABS Y, D=SGN Y
	ld a,c
	and a
	jr nz,glin1a
	ld d,0		; if ABS Y=0, SGN Y=0
.glin1a ld a,h
	rlca
	ld a,l
	ld e,1
	jr nc,gline2	; move on if X positive
	neg
	ld e,-1
.gline2 ld c,a          ; C=ABS X, E=SGN X
	ld a,l
	and a
	jr nz,glin2a
	ld e,0		; if ABS X=0, SGN X=0
.glin2a ld a,c
	cp b
	jr nc,gline3	; find smaller of ABS X and ABS Y
	ld l,c		; ABS X is smaller
	push de		; save diagonal step
	ld e,0		; use vertical step
	jr gline4
.gline3 or b
	ret z		; exit if nothing to do
	ld l,b		; ABS Y is smaller
	ld b,c		; ABS X is larger 
	push de		; save diagonal step
	ld d,0		; use horizontal step
.gline4 ld h,b          ; largest of ABS X/ABS Y
	ld a,b
	rra
.gline5 add a,l
	jr c,gline6
	cp h
	jr c,gline7
.gline6 sub h
	ld c,a
	exx
	pop bc		; BC'=diagonal step
	push bc
	jr gline8
.gline7 ld c,a
	push de
	exx
	pop bc		; BC'=hor/vert step
.gline8 ld l,(iy+usr_coords)  ; HL=last Y
	ld h,(iy+usr_coords+1)
	ld d,b
	dec d
	jr z,glinec
	inc d
.glinec ld e,b          ; DE=vertical step (0, -1 or 1)
	add hl,de
	ld d,c
	dec d
	jr z,glined
	inc d
.glined ld e,c          ; DE=horizontal step (0, -1 or 1)
	ld b,h
	ld c,l		; BC=new Y
	ld l,(iy+usr_coords+2) ; HL=last X
	ld h,(iy+usr_coords+3)
	add hl,de	; HL=new X
	call pixadd
	jr c,glinea	; don't plot if out of range
	call dopix	; plot point
	ld a,c
	ld (seg2),a     ; rebind segment 2
        out (segp2),a
.glinea	exx
	ld a,c
	djnz gline5
	pop de		; discard diagonal step
	ret
;Z GLINE	x y --		Draw line from last plot across X, up Y
defw word_link_97
.word_link_98
defb 5
defm "GLINE"
defb 0
.GLINE
	pop hl          ; HL=X, BC=Y
	push de		; save IP
	call drawline
	pop de		; restore IP
	pop bc		; new TOS
jp next_code
;Z GLINETO	x y --		Draw line from last pos TO (x,y)
;   GPOS?
;   NEGATE ROT + SWAP
;   NEGATE ROT + SWAP
;   GLINE ;
defw word_link_98
.word_link_99
defb 7
defm "GLINETO"
defb 0
.GLINETO
call docolon
	defw GPOSQ
	defw NEGATE,ROT,PLUS,SWOP
	defw NEGATE,ROT,PLUS,SWOP
	defw GLINE,EXIT
;Z GBOX		w h --		Draw box
;   OVER 0 GLINE  0 OVER GLINE
;   SWAP NEGATE 0 GLINE
;   NEGATE 0 SWAP GLINE ;	
defw word_link_99
.word_link_100
defb 4
defm "GBOX"
defb 0
.GBOX
call docolon
	defw OVER,ZERO,GLINE,ZERO,OVER,GLINE
	defw SWOP,NEGATE,ZERO,GLINE
	defw NEGATE,ZERO,SWOP,GLINE,EXIT
;Z GELLIPSE	x y w h --	Draw ellipse
;   SWAP ABS SWAP ABS 1 MAX
;   DUP 8 * 360 MIN		; number of steps
;   360 SWAP / >R
;   DUP >R 2OVER R> + GPIXEL R>	; set point at top
;   360 0 DO  usr_scratch !
;             2OVER 2OVER 
;	      I COS* ROT + SWAP
;             I SIN* ROT + SWAP
;             GLINETO
;             usr_scratch @ PAUSE
;         DUP +LOOP
;   DROP NIP + GLINETO DROP ;	; finish at top
defw word_link_100
.word_link_101
defb 8
defm "GELLIPSE"
defb 0
.GELLIPSE
call docolon
	defw SWOP,ABS,SWOP,ABS,ONE,MAX
	defw DUP,LIT,8,STAR,LIT,360,MIN
	defw LIT,360,SWOP,SLASH,TOR
	defw DUP,TOR,TWOOVER,RFROM,PLUS,GPIXEL,RFROM
	defw LIT,360,ZERO,XDO
.gellp1 defw LIT,usr_scratch,STORE
	defw TWOOVER,TWOOVER
	defw II,COSSTAR,ROT,PLUS,SWOP
	defw II,SINSTAR,ROT,PLUS,SWOP
	defw GLINETO
	defw LIT,usr_scratch,FETCH,PAUSE
	defw DUP,XPLUSLOOP,gellp1
	defw DROP,NIP,PLUS,GLINETO,EXIT
;Z GCIRCLE	x y r --	Draw circle
;   DUP GELLIPSE ;
defw word_link_101
.word_link_102
defb 7
defm "GCIRCLE"
defb 0
.GCIRCLE
call docolon
	defw DUP,GELLIPSE,EXIT
; Subroutine to test if pixel at HL=x, BC=y is set
; Preserves BC & HL. NZ if pixel set.
.pixtest push bc
	push hl
	call pixnob
	jr c,pixt2
	and (hl)
	ld a,c
	ld (seg2),a
	out (segp2),a
.pixt2  pop hl
	pop bc
	ret
; Subroutine to fill a horizontal line with pixels
; HL=x, BC=y (preserved)
.linefill push ix       ; save shade address
	ld d,0
	ld a,c
	and 7
	ld e,a
	add ix,de	; point to correct shade address
	ld a,(ix+0)
	ex af,af'	; A'=shade (must save as it may be in segment 2)
	push hl	; save initial X
.lfill1 dec hl          ; left
	ld a,h
	and a
	jr nz,lfill2	; move on if out of range
	push hl
	push bc		; save coords
	call pixnob
	jr c,lfill3
	push af
	and (hl)
	jr nz,lfill4	; move on if pixel already set
	ex af,af'
	ld b,a		; B=shade
	ex af,af'
	pop af
	and b		; mask with shade
	or (hl)
	ld (hl),a	; set pixel
	ld a,c
	ld (seg2),a
	out (segp2),a
.lfill3 pop bc
	pop hl
	jr lfill1	; back for more leftward pixels
.lfill4 pop af          ; found bounding pixel, so tidy up
	ld a,c
	ld (seg2),a
	out (segp2),a
	pop bc
	pop hl
.lfill2 pop hl          ; restore original X
	push hl		; and re-save
.lfill5 ld a,h
	and a
	jr nz,lfill6	; move on if out of range
	push hl
	push bc		; save coords
	call pixnob
	jr c,lfill7
	push af
	and (hl)
	jr nz,lfill8	; move on if pixel already set
	ex af,af'
	ld b,a		; B=shade
	ex af,af'
	pop af
	and b		; mask with shade
	or (hl)
	ld (hl),a	; set pixel
	ld a,c
	ld (seg2),a
	out (segp2),a
.lfill7 pop bc
	pop hl
	inc hl		; right
	jr lfill5	; back for more rightward pixels
.lfill8 pop af          ; found bounding pixel, so tidy up
	ld a,c
	ld (seg2),a
	out (segp2),a
	pop bc
	pop hl
.lfill6 ld ix,(usr_scratch)	; get RP
	ld de,lfill9
	jp PAUSE	; allow other tasks to run
.lfill9	defw lfill9+2
	ld (usr_scratch),ix	; save RP again
	pop hl          ; restore original X
	pop ix		; restore shade address
	ret
;Z GPATTERN	x y c-addr --		Fill area with pattern
defw word_link_102
.word_link_103
defb 8
defm "GPATTERN"
defb 0
.GPATTERN
call docolon
	defw gpatst
.gpatst	pop hl
	ex de,hl
	ex (sp),hl	; DE=y, HL=x, IP saved
	ld (usr_scratch),ix	; save RP
	push bc
	pop ix		; IX=shade address
	ld b,d
	ld c,e		; BC=y
	push hl		; save coords
	push bc
.gfill1 inc bc          ; up
	ld a,c
	and 192
	or b
	jr nz,gfill2	; move on if Y out of range
	call pixtest
	jr nz,gfill2	; or if pixel set
	call linefill
	jr gfill1
.gfill2 pop bc
	pop hl		; get original coords
	push hl		; and resave
	push bc
.gfill3 ld a,c
	and 192
	or b
	jr nz,gfill4	; move on if Y out of range
	call pixtest
	jr nz,gfill4	; or if pixel set
	call linefill
	dec bc		; down
	jr gfill3
.gfill4 pop bc
	pop hl		; get original coords
	ld d,0
	ld a,c
	and 7
	ld e,a
	add ix,de	; get correct shade
	call pixnob	; get pixel address (no bounds)
	jr c,gfill5
	and (ix+0)	; mask with shade
	or (hl)
	ld (hl),a	; set it
	ld a,c
	ld (seg2),a
	out (segp2),a
.gfill5 ld ix,(usr_scratch)	; restore RP
	pop de		; restore IP
	pop bc		; new TOS
	jp EXIT
;Z GFILL	x y --		Fill area with solid pixels
;   shdblk GPATTERN ;
defw word_link_103
.word_link_104
defb 5
defm "GFILL"
defb 0
.GFILL
call docolon
	defw LIT,shdblk,GPATTERN,EXIT
.shdblk defb 255,255,255,255,255,255,255,255
;Z GSHADE	x y --		Shade area with alternate pixels
;   shdgrey GPATTERN ;
defw word_link_104
.word_link_105
defb 6
defm "GSHADE"
defb 0
.GSHADE
call docolon
	defw LIT,shdgrey,GPATTERN,EXIT
.shdgrey defb 170,85,170,85,170,85,170,85
; TEXT WINDOW ROUTINES ===========================
; Subroutine to open a text window with: x y w h ID+256*type
; IX=offset into stack for height
.opwin  ld hl,windef
	call_oz(gn_sop)
	ld a,c
     	add a,'0'
	call_oz(os_out)
     	ld a,(ix+6)
	add a,32
	call_oz(os_out)
     	ld a,(ix+4)
	add a,32
	call_oz(os_out)
     	ld a,(ix+2)
	add a,32
	call_oz(os_out)
     	ld a,(ix+0)
	add a,32
	call_oz(os_out)
     	ld a,b
	call_oz(os_out)
	ld hl,winclr
	call_oz(gn_sop)
	ld a,c
	add a,'0'
	call_oz(os_out)
	ld hl,winmod	
	call_oz(gn_sop)
	ret
.windef defm 1&"7#"&0     ; window definer
.winclr defm 1&"2C"&0     ; window clear & reset modes
.winmod defm 1&"3+CS"&0   ; set default modes (cursor & scroll)
;Z OPENWINDOW  x y w h id --        Open normal window
defw word_link_105
.word_link_106
defb 10
defm "OPENWINDOW"
defb 0
.OPENWINDOW
	push ix
	ld ix,2
	add ix,sp
	ld b,129	; left and right bars only
	call opwin	; open the window
	pop ix
.opdisc pop bc          ; discard x,y,w,h
	pop bc
	pop bc
	pop bc	
     	pop bc         ; get new TOS
jp next_code
;Z OPENTITLED	x y w h c-addr id --	Open titled window
defw word_link_106
.word_link_107
defb 10
defm "OPENTITLED"
defb 0
.OPENTITLED
	push ix
	ld ix,4
	add ix,sp
.wintitle ld b,131      ; with shelf brackets
	call opwin	; open the window
	ld hl,winban
	call_oz(gn_sop)
	ld l,(ix-2)
	ld h,(ix-1)	; address of banner
	call_oz(gn_sop)
	ld hl,winapl	; apply effects string
	call_oz(gn_sop)
	ld a,(ix+2)
	add a,'0'
	call_oz(os_out)
	inc (ix+4)	; increment row start
	dec (ix+0)	; decrement window height
	ld b,129
	call opwin	; re-open with left & right bars only
	pop ix
	pop bc		; discard banner address
	jr opdisc	; discard other parameters and exit	
.winbot defm 1&"2-S"&1&"2Y"&0
.winlin defm 1&"2*"&73&1&"3N"&0
.wincrn defm 5&1&"2*"&76&0
.winban defm 1&"4+TUR"&1&"2JC"&0
.winapl defm 1&"3@  "&1&"2A"&0
;Z OPENPOPUP	x y w h c-addr id --	Open popup window
defw word_link_107
.word_link_108
defb 9
defm "OPENPOPUP"
defb 0
.OPENPOPUP
	push ix
	ld ix,4
	add ix,sp
	dec (ix+6)
	inc (ix+2)
	inc (ix+2)
	ld b,128	; with nothing
	call opwin	; open the window
	inc (ix+6)
	dec (ix+2)
	dec (ix+2)
	ld hl,winbot	; get to bottom of window
	call_oz(gn_sop)
	ld a,(ix+0)
	add a,31
	call_oz(os_out)
	ld hl,winlin	; start of bottom line
	call_oz(gn_sop)
	ld a,(ix+2)
	add a,32
	call_oz(os_out)
	ld hl,wincrn	; corner of window
	call_oz(gn_sop)
	dec (ix+0)	; reduce height of window
        jp wintitle     ; carry on with OPENTITLED
;Z WINDOW	id --		Select window for output
defw word_link_108
.word_link_109
defb 6
defm "WINDOW"
defb windwn-windwf
.WINDOW
.windwf ld hl,winsel
	call_oz(gn_sop)
	ld a,c
	add a,'0'
	call_oz(os_out)
	pop bc		; get new TOS
.windwn
jp next_code
.winsel defm 1&"2H"&0
;Z WINDOW?	-- w h id	Enquire current window parameters
defw word_link_109
.word_link_110
defb 7
defm "WINDOW?"
defb windqn-windqf
.WINDOWQ
.windqf push bc         ; stack old TOS
	push de		; save IP
	ld bc,nq_wbox
	xor a
	call_oz(os_nq)
	pop de		; restore IP
	ld l,c
	ld h,0
	push hl		; stack width
	ld l,b
	push hl		; stack height
	ld b,h
	sub '0'
	ld c,a		; TOS=id
.windqn
jp next_code
;Z EFFECT	char1 char2 --		Set text effect
;   1 EMIT [CHAR] 2 EMIT EMIT EMIT ;
defb 0
.EFFECT
call docolon
	defw ONE,EMIT,LIT,50,EMIT,EMIT,EMIT,EXIT
;Z ESET	char --		Set text effect (eg use CHAR U ESET to set underlining)
;   [CHAR] + EFFECT ;
defw word_link_110
.word_link_111
defb 4
defm "ESET"
defb 0
.ESET
call docolon
     defw LIT,43,EFFECT,EXIT
;Z ECLR	char --		Clear text effect
;   [CHAR] - EFFECT ;
defw word_link_111
.word_link_112
defb 4
defm "ECLR"
defb 0
.ECLR
call docolon
     defw LIT,45,EFFECT,EXIT
;Z ETOG	char --		Toggle text effect
;   1 EMIT EMIT ;
defw word_link_112
.word_link_113
defb 4
defm "ETOG"
defb 0
.ETOG
call docolon
	defw ONE,EMIT,EMIT,EXIT
;Z EAPPLY	n --	Apply text effects
;   BL + [CHAR] A EFFECT ;
defw word_link_113
.word_link_114
defb 6
defm "EAPPLY"
defb 0
.EAPPLY
call docolon
	defw BL,PLUS,LIT,65,EFFECT,EXIT
;Z EAPPLYX	n --	Apply text effects with XOR
;   BL + [CHAR] E EFFECT ;
defw word_link_114
.word_link_115
defb 7
defm "EAPPLYX"
defb 0
.EAPPLYX
call docolon
	defw BL,PLUS,LIT,69,EFFECT,EXIT
;Z EALIGN	char --		Set alignment
;   [CHAR] J EFFECT ;
defw word_link_115
.word_link_116
defb 6
defm "EALIGN"
defb 0
.EALIGN
call docolon
	defw LIT,74,EFFECT,EXIT
;Z GREY		--		Grey current window
;   ." ..." ;
defw word_link_116
.word_link_117
defb 4
defm "GREY"
defb 0
.GREY
call docolon
	defw XSQUOTE
	defb 4
	defm 1&"2G+"
	defw TYPE,EXIT
;Z UNGREY	--		Ungrey current window
;   ." ..." ;
defw word_link_117
.word_link_118
defb 6
defm "UNGREY"
defb 0
.UNGREY
call docolon
	defw XSQUOTE
	defb 4
	defm 1&"2G-"
	defw TYPE,EXIT  
;Z SCRUP		--		Scroll window up
;   ." ..." ;
defw word_link_118
.word_link_119
defb 5
defm "SCRUP"
defb 0
.SCRUP
call docolon
	defw XSQUOTE
	defb 2
	defb 1,255
	defw TYPE,EXIT
;Z SCRDOWN	--		Scroll window down
;   ." ..." ;
defw word_link_119
.word_link_120
defb 7
defm "SCRDOWN"
defb 0
.SCRDOWN
call docolon
	defw XSQUOTE
	defb 2
	defb 1,254
	defw TYPE,EXIT
;Z DEFUDG	addr char --		Define a UDG
defw word_link_120
.word_link_121
defb 6
defm "DEFUDG"
defb defudn-defudf
.DEFUDG
.defudf ld hl,defu
	call_oz(gn_sop)
	ld a,c
	call_oz(os_out)
	pop hl
	ld b,8
.defud1 ld a,(hl)
	and 63
	or 128
	inc hl
	call_oz(os_out)
	djnz defud1
	pop bc		; get new TOS
.defudn
jp next_code
.defu   defm 1&138&"="&0
;Z UDG	char --		Output UDG
;   [CHAR] ? EFFECT ;
defw word_link_121
.word_link_122
defb 3
defm "UDG"
defb 0
.UDG
call docolon
	defw LIT,63,EFFECT,EXIT
;Z XCHAR char --	Output special character
;   ETOG ;
defw word_link_122
.word_link_123
defb 5
defm "XCHAR"
defb 0
.XCHAR
call docolon
	defw ETOG,EXIT
;Z XLINE char --	Output line character (A-O)
;   [CHAR] * EFFECT ;
defw word_link_123
.word_link_124
defb 5
defm "XLINE"
defb 0
.XLINE
call docolon
	defw LIT,42,EFFECT,EXIT
;Z CINIT --         initialise the console window
;   1 0 92 8  1 OPENWINDOW ;
defw word_link_124
.word_link_125
defb 5
defm "CINIT"
defb 0
.CINIT
call docolon
	defw ONE,ZERO,LIT,92,LIT,8,ONE,OPENWINDOW,EXIT
;Z PW   --                      perform a page wait (deferred)
;   DEFER PW
defw word_link_125
.word_link_126
defb 2
defm "PW"
defb 0
.PW
call dodefer
	defw usr_pw
;Z (PW)	--			perform a page wait
defw word_link_126
.word_link_127
defb 4
defm "(PW)"
defb 0
.BRPW
	ld a,sr_pwt
	call_oz(os_sr)
	call vector	; error handling
jp next_code
; Random numbers =================================
;Z RAND	u --		set the random number seed
defw word_link_127
.word_link_128
defb 4
defm "RAND"
defb randmn-randmf
.RAND
.randmf ld a,b
        or c
	jr nz,rand1	; use seed if provided
	ld c,$0D0
	in a,(c)
	inc c
	in b,(c)	; else use RTC
.rand1  ld (usr_seed),bc
	pop bc		; new TOS
.randmn
jp next_code
;Z RND	u1 -- u2	get random number between 0 and u1-1
;   1029 4165 usr_seed @ UD*
;   NIP 1+ DUP usr_seed !
;   SWAP UM* NIP ;
defw word_link_128
.word_link_129
defb 3
defm "RND"
defb 0
.RND
call docolon
	defw LIT,1029,LIT,4165
	defw LIT,usr_seed,FETCH,UDSTAR
	defw NIP,ONEPLUS,DUP,LIT,usr_seed,STORE
	defw SWOP,UMSTAR,NIP,EXIT
; New definition of WORDS, using PW ========
; We now define this in terms of FWORDS, which lists words within
; a defined range of "fast" code lengths. All fast words can be listed with
; 128 1 FWORDS, since the largest fast length is 127 bytes, and all words
; can be listed with 128 0 FWORDS, since non-fast words have a length of zero.
; In general, use h l FWORDS, where l is the shortest length and h is the
; largest length+1.
;Z FWORDS  u1 u2  --          list fast words between lengths u1 & u2 in dict.
;   SWAP 2>R 0 SORDER @
;   IF  CR WINDOW? DROP *
;	SORDER CELL+ @
;       BEGIN  @ ?DUP
;       WHILE  DUP COUNT + C@ 127 AND 2R@ WITHIN
;              IF
;                DUP C@ 1+ ROT SWAP -
;	         TUCK 1- 0< IF  NIP WINDOW? DROP * OVER C@ 1+ - SWAP
;                               PW CR  
;                           THEN
;                DUP COUNT TYPE SPACE
;		 ROT 1+ ROT ROT
;              THEN
;              2 -
;       REPEAT
;       WINDOW? 2DROP 2* < IF  PW  THEN
;   THEN  2R> 2DROP
;   CR . ." words" ;
defw word_link_129
.word_link_130
defb 6
defm "FWORDS"
defb 0
.FWORDS
call docolon
	defw SWOP,TWOTOR,ZERO,SORDER,FETCH,QBRANCH,WDS2
	defw CRR,WINDOWQ,DROP,STAR
	defw SORDER,CELLPLUS,FETCH
.WDS1   defw FETCH,QDUP
	defw QBRANCH,WDS4
	defw DUP,COUNT,PLUS,CFETCH,LIT,127,AND,TWORFETCH,WITHIN
	defw QBRANCH,WDS5
	defw DUP,CFETCH,ONEPLUS,ROT,SWOP,MINUS
	defw TUCK,ONEMINUS,ZEROLESS,QBRANCH,WDS3
	defw NIP,WINDOWQ,DROP,STAR,OVER,CFETCH,ONEPLUS,MINUS,SWOP
	defw PW,CRR
.WDS3   defw DUP,COUNT,TYPE,SPACE
	defw ROT,ONEPLUS,ROT,ROT
.WDS5	defw LIT,2,MINUS
	defw BRANCH,WDS1
.WDS4	defw WINDOWQ,TWODROP,TWOSTAR,LESS,QBRANCH,WDS2
	defw PW
.WDS2   defw TWORFROM,TWODROP,CRR,DOT,XSQUOTE
	defm 5&"words"
	defw TYPE,EXIT
;X WORDS	--	      list words
;    128 0 FWORDS ;
defw word_link_130
.word_link_131
defb 5
defm "WORDS"
defb 0
.WORDS
call docolon
         defw LIT,128,ZERO,FWORDS,EXIT
; New far memory words ======================
; Far memory is now accessed via double-cell addresses (high byte
; is ignored, so effectively a 3-byte address) in the same scheme as
; implemented for Small C on the Z88. Local addresses are accessed when
; the high byte is zero.
;
; Before accessing any far memory, a pool must be created using POOL
; and initialised by executing the pool word. ONLY ONE pool is permitted;
; attempting to use more than one will result in resource leakage and
; crashes... 
defc    seg1    =     $4D1
defc    segp1   =     $0D1
; POOL	ud "name" --	        create pool of up to ud bytes
;                                   Executing the word created initialises it
;   NSDS CREATE  255 AND
;	    256 UM/MOD
;	    SWAP IF  1+  THEN
;	    DUP , HERE 0 ,
;           CURDS @ RAM HERE ROT !
;	    SWAP 2* ALLOT
;           CURDS !
;   DOES> ( -- )  DUP @ farpages ! CELL+ @ malloc_table ! 
;		  $40 farmemspec C!
;		  pool_table 224 ERASE
;		  malloc_table @ farpages @ 2* ERASE ;
defw word_link_131
.word_link_132
defb 4
defm "POOL"
defb 0
.POOL
call docolon
	defw NSDS,CREATE,LIT,255,AND
	defw LIT,256,UMSLASHMOD
	defw SWOP,QBRANCH,mempl1,ONEPLUS
.mempl1 defw DUP,COMMA,HERE,ZERO,COMMA
	defw CURDS,FETCH,RAM,HERE,ROT,STORE
	defw SWOP,TWOSTAR,ALLOT
	defw CURDS,STORE,XDOES
.domem  call dodoes
	defw DUP,FETCH,LIT,farpages,STORE
	defw CELLPLUS,FETCH,LIT,malloc_table,STORE
	defw LIT,$40,LIT,farmemspec,CSTORE
	defw LIT,pool_table,LIT,224,ERASE
	defw LIT,malloc_table,FETCH,LIT,farpages,FETCH,TWOSTAR,ERASE
	defw EXIT
; Subroutine to bind far address CDE to segment 1 at address HL.
; On entry, A' contains binding of segment 1 for local memory (preserved).
.faradd ex      af,af'
	ld	(seg1),a
	out	(segp1),a	; ensure local memory bound to segment 1
	ex	af,af'
	ld	a,c
	and	a
	jr	z,locfar	; move on for local pointers
	ld	hl,(malloc_table)
	dec	c
	ld	b,c
	ld	c,d
	add	hl,bc
	add	hl,bc		; HL points to 2-byte entry
	ld	c,b
	inc	c		; restore CDE
	ld	a,(hl)		; A=bank
	inc	hl
	ld	h,(hl)		; H=address high byte (in seg 1)
	ld	l,e		; low byte is the same
	ld	(seg1),a
	out	(segp1),a	; bind to segment 1
	ret
.locfar ld      h,d             ; address is just DE
	ld	l,e
	ret
; Subroutine to increment local address HL with far address CDE
; Corrupts B (via faradd) but preserves A.
.incfar inc     hl
	inc	e
	ret	nz
	inc	d
	jr	nz,skiphi
	inc	c
.skiphi push    af
	call	faradd
	pop	af
	ret
;Z ALLOCATE	ud -- dl-addr ior	Allocate extended memory
;  As the ANSI word ALLOCATE, except size and address are both double-cells
defw word_link_132
.word_link_133
defb 8
defm "ALLOCATE"
defb 0
.ALLOCATE
	ex	de,hl
	ex	(sp),hl		; save IP; BCHL=required size (bytes)
	push	ix		; save RP
	ld	a,c
	and	128
	or	b
	jp	nz,badmalloc	; trying to allocate 8Mb+....
	ld	a,l
	ld	b,c
	ld	c,h		; BC=pages required, ignoring low byte
	inc	bc
	inc	a
	jr	nz,mall2
	inc	bc		; BC=total pages (with 2-byte overhead)
; Stage 1 is to find a free fragment in the malloc table
.mall2  ld      hl,(malloc_table)
	ld	ix,0		; size found
	ld	de,(farpages)
	push	ix		; save best match so far
	push	hl
.malsearch
	ld	a,d
	or	e
	jr	z,endsearch	; end of malloc_table reached
	dec	de
	ld	a,(hl)
	inc	hl
	inc	hl
	and	a
	jr	nz,malsearch	; back until found a free page
	push	hl		; save start of this fragment+2
	ld	ix,0
.malfragment
	inc	ix
	ld	a,d
	or	e
	jr	z,endfragment	; end of malloc_table reached
	dec	de
	ld	a,(hl)
	inc	hl
	inc	hl
	and	a
	jr	z,malfragment	; back until end of fragment
.endfragment
	push	ix
	ex	(sp),hl
	and	a
	sbc	hl,bc		; is fragment big enough?
	jr	nc,goodmatch
	pop	hl
	pop	af		; discard fragment start
	jr	malsearch
.goodmatch
	add	hl,bc
	ex	(sp),hl
	exx
	pop	hl		; HL'=fragment size
	pop	ix		; IX=fragment start+2
	dec	ix
	dec	ix		; IX=real fragment start
	pop	de		; DE'=start of best so far
	pop	bc		; BC'=size of best so far
	ld	a,b
	or	c
	jr	z,usenew	; use new fragment if no previous one
	sbc	hl,bc
	jr	nc,useold	; use old if <=size of new one
	add	hl,bc		; restore HL=fragment size
.usenew push    hl
	push	ix
	exx
	jr	malsearch
.useold push    bc
	push	de
	exx
	jr	malsearch
.endsearch
	pop	hl		; HL=start of best fragment found
	pop	de		; DE=size
	ld	a,d
	or	e
	jr	z,badmalloc	; no suitable fragment found
; Stage 2 is to fill the fragment with memory
; We start with HL=address in malloc_table & BC=pages required
	push	hl		; save parameters
	push	bc
	ld	d,31		; pretend bank 31 is available
.nextpool
	call	findpool	; IX=pool to allocate from, D=bank
	jr	c,partmalloc
.nextpage
	push	bc		; save pages to do
	push	hl		; save malloc_table address
.badpage
	xor	a
	ld	bc,256
	call_oz(os_mal)
	jr	nc,gotpage
	pop	hl
	pop	bc
	jr	nextpool
.gotpage
	ld	a,l
	and	a
	jr	nz,badpage	; EEK! OZ returned non-page-aligned mem...
	ld	a,b
	cp	d
	jr	nz,badpage	; EEK! Not from the expected bank...
	ld	a,h
	pop	hl
	ld	(hl),d		; store bank
	inc	hl
	ld	(hl),a		; and high byte
	inc	hl
	pop	bc
	dec	bc
	ld	a,b
	or	c
	jr	nz,nextpage
	pop	bc		; pages allocated
	pop	hl		; address in malloc_table
	ld	a,(seg1)
	ex	af,af'		; save seg1 binding
	ld	a,(hl)
	inc	hl
	ld	d,(hl)
	dec	hl
	ld	(seg1),a
	out	(segp1),a	; bind in start of allocated memory
	ld	e,0		; DE=address in segment 1
	ld	a,c
	ld	(de),a
	inc	de
	ld	a,b
	ld	(de),a		; store # pages allocated in 1st two bytes
	ex	af,af'
	ld	(seg1),a
	out	(segp1),a	; rebind seg 1
	ld	de,(malloc_table)
	and	a
	sbc	hl,de
	srl	h
	rr	l		; HL=pool page number
	ld	b,0
	ld	c,h
	inc	c		; because C=0 is local memory
	ld	h,l
	ld	l,2		; BCHL=extended memory pointer
	pop	ix		; restore RP
	pop	de		; restore IP
	push	hl
	push	bc		; stack extended memory pointer
	ld	bc,0		; success!
jp next_code
; At this point we have a partial allocation, so need to free up what
; we've allocated so far
.partmalloc
	pop	bc
	pop	hl
	call	free_loop
; Here we return ior=-263 (equivalent to OZ's RC_ROOM) on allocation
; failure
.badmalloc
	pop	ix		; restore RP
	pop	de		; restore IP
	ld	hl,0
	push	hl
	push	hl		; use dl-addr=0
	ld	bc,-263
jp next_code
; Subroutine of ALLOCATE which finds a new pool to allocate from.
; IN:	D=previous bank
; OUT:	D=new bank
;	IX=pool handle
;	Fc=0 if successful, 1 if failed
.findpool
	push	bc
	push	hl
	ld	hl,pool_table-32
	ld	c,d
	ld	b,0
	add	hl,bc
.fpool2 inc     hl
	inc	d
	jr	z,openpool	; open new pool if end of bank list
	ld	a,(hl)
	and	a
	jr	z,fpool2	; back if pool not open yet
	add	a,a
	rl	b		; (B was 0 from code above)
	add	a,a
	rl	b
	add	a,a
	rl	b
	add	a,a
	rl	b
	ld	ixh,b		; ld ixh,b
	ld	ixl,a		; ld ixl,a - IX=pool handle
	and	a		; Fc=0, success!
.nopool pop     hl
	pop	bc
	ret
.openpool
	ld	a,(farmemspec)
	ld	bc,0
	call_oz(os_mop)
	jr	c,nopool
	xor	a
	ld	bc,256
	call_oz(os_mal)
	ld	a,b
	push	af		; save A=bank number
	ld	bc,256
	call_oz(os_mfr)
	ld	hl,pool_table-32
	pop	af
	ld	c,a
	ld	b,0		; BC=bank number
	add	hl,bc
	ld	a,ixl		; ld a,ixl
	ld	b,ixh		; ld b,ixh
	srl	b
	rra
	srl	b
	rra
	srl	b
	rra
	srl	b
	rra
	ld	(hl),a		; save compressed pool handle
	ld	d,c		; D=bank
	pop	hl
	pop	bc
	and	a		; success!
	ret
;Z FREE		dl-addr -- ior		Free extended memory
;  As the ANSI word FREE, except address is a double-cell
defw word_link_133
.word_link_134
defb 4
defm "FREE"
defb 0
.FREE
	ex	de,hl
	ex	(sp),hl		; save IP, BCHL=far pointer
	push	ix		; save RP
	ld	a,l
	cp	2
	jr	nz,badfree	; low byte=2 always
	dec	c		; because 0=local pointer
	ld	b,c
	ld	c,h		; BC=page number
	ld	hl,(malloc_table)
	add	hl,bc
	add	hl,bc		; HL=address in malloc_table
	ld	a,(seg1)
	ex	af,af'		; save seg 1 binding
	ld	a,(hl)
	inc	hl
	ld	d,(hl)
	dec	hl
	ld	(seg1),a
	out	(segp1),a
	ld	e,0
	ld	a,(de)
	ld	c,a
	inc	de
	ld	a,(de)
	ld	b,a		; BC=#pages to deallocate
	ex	af,af'
	ld	(seg1),a
	out	(segp1),a	; rebind seg 1
	call	free_loop	; free the memory
	ld	bc,0		; success!
.endfree
	pop	ix		; restore RP
	pop	de		; restore IP
jp next_code
.badfree
	ld	bc,-9		; invalid memory address
	jr	endfree
; Subroutine used by ALLOCATE and FREE to free BC pages at a malloc_table
; address of HL
.free_loop
	ld	a,(hl)
	and	a
	jr	z,notallocated
	ld	e,a
	ld	d,0		; DE=bank
	ld	(hl),d
	inc	hl
	ld	ix,pool_table-32
	add	ix,de
	ld	a,(ix+0)	; A=compressed pool handle
	add	a,a
	rl	d		; D was 0 previously
	add	a,a
	rl	d
	add	a,a
	rl	d
	add	a,a
	rl	d
	ld	ixh,d		; ld ixh,d
	ld	ixl,a		; ld ixl,a - IX=pool handle
	ld	a,e		; A=bank
	ld	d,(hl)
	ld	e,0		; DE=address
	ld	(hl),e
	inc	hl
	push	bc
	ld	bc,256
	ex	de,hl
	call_oz(os_mfr)
	ex	de,hl
	pop	bc
.freenext
	dec	bc
	ld	a,b
	or	c
	jr	nz,free_loop
	ret
.notallocated
	inc	hl
	inc	hl
	jr	freenext
;Z FREEALL	--		Free all extended memory & handles
;  This word must be called if extended memory is used before exiting CF
defw word_link_134
.word_link_135
defb 7
defm "FREEALL"
defb 0
.FREEALL
	push	bc		; save TOS
	push	ix		; save RP
	ld	hl,pool_table
	ld	b,224
.freeloop
	ld	a,(hl)
	ld	(hl),0
	inc	hl
	and	a
	call	nz,freepool
	djnz	freeloop
	pop	ix		; restore RP
	pop	bc		; restore TOS
jp next_code
.freepool
	ld	c,0
	add	a,a
	rl	c
	add	a,a
	rl	c
	add	a,a
	rl	c
	add	a,a
	rl	c
	ld	ixh,c		; ld ixh,c
	ld	ixl,a		; ld ixl,a
	call_oz(os_mcl)
	ret
;Z >FAR		addr -- dl-addr		Convert local address to far
;    0 ;
defw word_link_135
.word_link_136
defb 4
defm ">FAR"
defb tofarn-tofarf
.TOFAR
.tofarf push bc
	ld bc,0
.tofarn
jp next_code
;Z C@L  	dl-addr -- char		Fetch character
defw word_link_136
.word_link_137
defb 3
defm "C@L"
defb 0
.CFETCHL
	ex      de,hl
	ex	(sp),hl		; save IP
	ex	de,hl		; CDE=far address
	ld	a,(seg1)
	ex	af,af'		; save seg 1 binding
	call	faradd
	ld	c,(hl)
	ld	b,0		; TOS=char
	ex	af,af'
	ld	(seg1),a
	out	(segp1),a	; restore seg 1
	pop	de		; restore IP
jp next_code
;Z C!L		char L-addr --		Store character
defw word_link_137
.word_link_138
defb 3
defm "C!L"
defb 0
.CSTOREL
	ld      a,c
	pop	hl		; AHL=far address
	pop	bc		; C=character
	push	de		; save IP
	push	bc		; save character
	ld	c,a
	ex	de,hl		; CDE=far address
	ld	a,(seg1)
	ex	af,af'		; save seg 1 binding
	call	faradd
	pop	bc
	ld	(hl),c		; store character
	ex	af,af'
	ld	(seg1),a
	out	(segp1),a	; restore seg 1
	pop	de		; restore IP
	pop	bc		; new TOS
jp next_code
;Z @L		L-addr -- x		Fetch cell
defw word_link_138
.word_link_139
defb 2
defm "@L"
defb 0
.FETCHL
	ex      de,hl
	ex	(sp),hl		; save IP
	ex	de,hl		; CDE=far address
	ld	a,(seg1)
	ex	af,af'		; save seg 1 binding
	call	faradd
	ld	a,(hl)
	call	incfar
	ld	b,(hl)
	ld	c,a		; TOS=cell value
	ex	af,af'
	ld	(seg1),a
	out	(segp1),a	; restore seg 1
	pop	de		; restore IP
jp next_code
;Z !L		x L-addr --		store cell
defw word_link_139
.word_link_140
defb 2
defm "!L"
defb 0
.STOREL
	pop     hl              ; CHL=far address
	exx
	pop	bc		; BC'=word
	exx
	push	de		; save IP
	ex	de,hl		; CDE=far address
	ld	a,(seg1)
	ex	af,af'		; save seg 1 binding
	call	faradd
	exx
	ld	a,c
	exx
	ld	(hl),a		; store low byte
	call	incfar
	exx
	ld	a,b
	exx
	ld	(hl),a		; store high byte
	ex	af,af'
	ld	(seg1),a
	out	(segp1),a	; restore seg 1
	pop	de		; restore IP
	pop	bc		; new TOS
jp next_code
;Z CMOVEL	dl-addr1 dl-addr2 u --	move data (far addresses)
defw word_link_140
.word_link_141
defb 6
defm "CMOVEL"
defb 0
.CMOVEL
	push    bc
	pop	hl		; HL=count
	exx
	pop	bc
	pop	de		; C'D'E'=dl-addr2
	exx
	pop	bc
	ex	de,hl
        ex      (sp),hl         ; save IP
	ex	de,hl		; CDE=dl-addr1, HL=count
	push	hl
	ex	(sp),iy		; IY=count, save UP
	ld	a,(seg1)
	ex	af,af'		; save seg 1 binding
.cmovelloop
	ld	a,iyl		; ld a,iyl
	or	iyh		; or iyh
	jr	z,cmovelend	; on if finished
	call	faradd
	ld	a,(hl)		; char from dl-addr1
	push	af
	call	incfar
	exx
	call	faradd
	pop	af
	ld	(hl),a		; store at dl-addr2
	call	incfar
	exx
	dec	iy
	jr	cmovelloop
.cmovelend
	ex	af,af'
	ld	(seg1),a
	out	(segp1),a	; restore seg 1
	pop	iy		; restore UP
	pop	de		; restore IP
	pop	bc		; new TOS
jp next_code
; Package-handling words =================================
; The DEFERred word (RC_PNF) works as:  (RC_PNF) ( callid-- )
; It may display an error message asking access to be restored to the
; package, or THROW an exception (as the default action, PKGMIA does)
;Z PKGS?        -- flag         Check if package-handling is available
defw word_link_141
.word_link_142
defb 5
defm "PKGS?"
defb pkgsqn-pkgsqf
.PKGSQ
.pkgsqf push    bc              ; stack previous TOS
	call_pkg(pkg_ayt)
	ld	a,0
	ccf
	sbc	a,a		; A=-1 if available, 0 if not
	ld	b,a
	ld	c,a		; new TOS=flag
.pkgsqn
jp next_code
;Z AYT?		pkgid -- ver	Check if package is available (ver=0 if not)
defw word_link_142
.word_link_143
defb 4
defm "AYT?"
defb noayt-aytqf
.AYTQ
.aytqf  push    bc
	ex	(sp),iy		; IYl=pkgid
	ld	iyh,$02		; ld iyh,$02 (xx_ayt)
	rst	$10		; make the call
	ld	bc,0		; ver=0 if not found
	call	nc,getpver	; only try to get version if found
	pop	iy
.noayt
jp next_code
;Z PKGINF	pkgid -- 0-addr Dmem hdls res	Get package information
;  NOTE: Results of this call are not valid if package not installed,
;        so check with AYT? immediately before
defw word_link_143
.word_link_144
defb 6
defm "PKGINF"
defb 0
.PKGINF
	push	de		; save IP
	push	bc
	ex	(sp),iy		; IYl=pkgid
	ld	iyh,$00		; ld iyh,$00 (xx_inf)
	rst	$10
	jr	c,nopkginf
	ld	a,(seg1)
	ex	af,af'		; save seg1 binding
	ld	a,b
	ld	(seg1),a
	out	(segp1),a	; bind in bank containing name
	res	7,h
	set	6,h		; HL addressed in seg1
	ld	de,usr_zpad
.cpname
	ld	a,(hl)
	inc	hl
	ld	(de),a
	inc	de
	and	a
	jr	nz,cpname	; until null copied
	ex	af,af'
	ld	(seg1),a
	out	(segp1),a	; rebind seg1
	ld	iyh,$06		; ld iyh,$06 (xx_dat)
	rst	$10
.nopkginf
	pop	iy		; restore UP
	ld	hl,usr_zpad
	ex	(sp),hl		; HL=IP; stacked address of name
	push	de
	ld	e,b
	ld	b,0
	push	bc		; stacked Dmem
	ld	c,e
	push	bc		; stacked hdls
	ld	c,a		; TOS=res
	jp	nexthl_code
; Subroutine to get version number of package
; IN:	IYl=package ID
; OUT:	BC=version number
.getpver
	push	de		; save DE
	ld	iyh,$00		; ld iyh,$00 (xx_inf)
	rst	$10		; make the call
	ld	b,d
	ld	c,e		; BC=version number
	pop	de		; restore DE
	ret
;Z (RC_PNF)	--	RC_PNF action
;   DEFER (RC_PNF)
defw word_link_144
.word_link_145
defb 8
defm "(RC_PNF)"
defb 0
.BRRCPNF
call dodefer
	defw usr_pkgmia
;Z (PKGERR)	--	Package error action
;   DEFER (PKGERR)
defw word_link_145
.word_link_146
defb 8
defm "(PKGERR)"
defb 0
.BRPKGERR
call dodefer
	defw usr_pkgerr
;Z PKGERR	rc --	Default action for (PKGERR)
;    256 + NEGATE THROW ;
defw word_link_146
.word_link_147
defb 6
defm "PKGERR"
defb 0
.PKGERR
call docolon
	defw LIT,256,PLUS,NEGATE,THROW
;Z PKGMIA	callid --	Default action for (RC_PNF)
;    255 AND 512 + NEGATE THROW ;
defw word_link_147
.word_link_148
defb 6
defm "PKGMIA"
defb 0
.PKGMIA
call docolon
	defw LIT,255,AND,LIT,512,PLUS,NEGATE,THROW
;Z PKGCALL     ressize,#params,minver,reason,callid --
;				    define C-style package call
; IMPORTANT NOTE!!
;   This call assumes all input parameters to be single-cell; if any
;   are doubles (equivalent to C pointers or longs) their components
;   *must* be swapped on stack before entry to this routine, since
;   ANSI FORTH requires high cell to be above low cell on the stack;
;   however, Z88DK Small C does the reverse. Double-sized results are
;   automatically placed on the stack in the correct order for FORTH.
;   NSDS CREATE  , C, , 2* , C, DOES> (code fragment)
defw word_link_148
.word_link_149
defb 7
defm "PKGCALL"
defb 0
.PKGCALL
call docolon
        defw NSDS,CREATE,COMMA,CCOMMA,COMMA,TWOSTAR,COMMA,CCOMMA,XDOES
.dopkg	dec     ix
        ld	(ix+0),d	; save IP on return stack
        dec	ix
        ld	(ix+0),e
        pop	hl		; pointer to data field (call, #params*2)
	push	bc		; put TOS on physical stack
	ld	e,(hl)
	inc	hl
	ld	d,(hl)
	ex	de,hl		; HL=address of data
        ld	e,(hl)
        inc	hl
        ld	d,(hl)		; DE=call ID
        inc	hl
        dec	ix
        ld	(ix+0),h	; save datapointer on return stack
        dec	ix
        ld	(ix+0),l
	dec	ix
	ld	a,iyh
	ld	(ix+0),a
	dec	ix
	ld	a,iyl
	ld	(ix+0),a	; save UP on return stack
	push	ix		; save RP (where C's retaddr would be)
.repkg  push    de
        pop	iy		; IY=package call ID
	ld	l,(ix+2)
	ld	h,(ix+3)
	ld	a,(hl)		; A=reason code (mostly for ZSOCK)
	rst	$10		; make the call
	jr	nc,pkgok
	cp	rc_pnf
	jr	nz,pkgbad	; if not rc_pnf, go to report error
	ld	iyh,$02		; ld iyh,$02
	rst	$10		; Are You There?!
	jr	c,badcall	; no, couldn't install
	call	getpver		; BC=package version
	push	bc
	ld	l,(ix+2)
	ld	h,(ix+3)
	inc	hl
	ld	c,(hl)
	inc	hl
	ld	b,(hl)		; BC=required version
	pop	hl
	and	a
	sbc	hl,bc
	jr	nc,repkg	; okay, if reinstalled at least min version
.badcall
	ld	a,(ix+0)
	ld	iyl,a
	ld	a,(ix+1)
	ld	iyh,a		; restore UP for running deferred word
	push	de		; save 2OS=call ID that failed
	ld	b,d
	ld	c,e		; also TOS=call ID
	ld	de,repkg2
	ld	hl,(usr_pkgmia)
	jp	(hl)		; execute DEFERrd word (RC_PNF)
.repkg2 defw      repkg2+2
	push	bc
	pop	de
	jr	repkg
.pkgbad pop     ix              ; restore RP
	push	de
	push	hl		; save results DEHL
	ld	c,a
	ld	b,0		; BC=error code
	ld	a,(ix+0)
	ld	iyl,a
	ld	a,(ix+1)
	ld	iyh,a		; restore UP for running deferred words
	ld	a,c		; get back error code
	scf
	call	vector		; handle RC_QUIT/RC_ESC/RC_DRAW as usual
	ld	de,pkgbd2
	ld	hl,(usr_pkgerr)
	jp	(hl)		; execute DEFERred word (PKGERR)
.pkgbd2 defw      pkgbd2+2
	push	bc		; new TOS to physical stack
	pop	hl
	pop	de		; restore results
	jr	pkgend
.pkgok  pop     ix              ; restore RP
.pkgend exx                     ; save call result in D'E'H'L'
	ld	a,(ix+0)
	ld	iyl,a
	inc	ix
	ld	a,(ix+0)
	ld	iyh,a		; restore UP
	inc	ix
	ld	l,(ix+0)
	inc	ix
	ld	h,(ix+0)
	inc	ix
	inc	hl		; skip reason code
	inc	hl
	inc	hl		; skip required version
	ld	e,(hl)
	inc	hl
	ld	d,(hl)
	inc	hl
	ex	de,hl
	add	hl,sp
	ld	sp,hl		; adjust SP to discard input parameters
	ld	a,(de)		; A=size of expected result (bytes)
	and	a
	jr	nz,getres
	pop	bc		; get new TOS for void functions
	jr	gotres
.getres exx                     ; DEHL=results
	ld	b,0
	ld	c,l
	dec	a
	jr	z,gotres	; 1-byte result in C
	ld	b,h
	dec	a
	jr	z,gotres	; 2-byte result in BC
	push	bc
	ld	b,0
	ld	c,e
	dec	a
	jr	z,gotres	; 3-byte result in C,TOS
	ld	b,d		; 4-byte result in BC,TOS
.gotres ld      e,(ix+0)
	inc	ix
	ld	d,(ix+0)	; restore IP
	inc	ix
jp next_code
;Z PID		-- pid		; get current process ID
defw word_link_149
.word_link_150
defb 3
defm "PID"
defb pidn-pidf
.PID
.pidf   
	call_pkg(pkg_pid)
	push	bc
	ld	c,a
	ld	b,0
.pidn
jp next_code
; Z88 CamelForth
; camelifl.s (Interpreter words with support for files and blocks)
; User variables (initially zero)
defb 0
.INPUTFBUF
call docon
	defw usr_fline
defb 0
.INPUTFLEN
call docon
	defw $80
;X SAVE-INPUT	-- x1...xn n
;   >IN @  SOURCE			; always need >IN and SOURCE
;   BLK @ 0= IF				; ignore SOURCE-ID if BLK<>0
;   SOURCE-ID CASE
;      0 OF  0  ENDOF			; nothing extra for TIB
;     -1 OF  0  ENDOF			; or EVALUATE strings
;     2DUP >R SWAP FILE-POSITION THROW ROT 1+ 0 D- 2 R>	; get linestart
;   ENDCASE
;   ELSE  0  THEN			; nothing extra for block input
;   SOURCE-ID BLK @ 			; always need SOURCE-ID & BLK
;   ROT 5 + ;				; min 5 items
defw word_link_150
.word_link_151
defb 10
defm "SAVE-INPUT"
defb 0
.SAVEINPUT
call docolon
	defw TOIN,FETCH,SOURCE
	defw BLK,FETCH,ZEROEQUAL
	defw QBRANCH,svip6
	defw SOURCEID,TRUE,QBRANCH,svip1
	defw ZERO,OVER,EQUAL,QBRANCH,svip2,DROP
	defw ZERO
.svip1  defw BRANCH,svip7
.svip2  defw MINUSONE,OVER,EQUAL,QBRANCH,svip4,DROP
	defw ZERO
.svip3  defw BRANCH,svip7
.svip4  defw TWODUP,TOR,SWOP,FILEPOSITION,THROW,ROT,ONEPLUS
	defw ZERO,DMINUS,LIT,2,RFROM
	defw DROP
.svip5  defw BRANCH,svip7
.svip6  defw ZERO
.svip7  defw SOURCEID,BLK,FETCH
	defw ROT,LIT,5,PLUS,EXIT
;X RESTORE-INPUT	x1...xn n -- flag
;   ?DUP 0= IF  TRUE EXIT  THEN		; can't restore a null input
;   SWAP >R				; put BLK on return stack
;   R@ IF  DUP 5 =			; for block input, okay with 5 items
;   ELSE
;   OVER CASE
;     0 OF  DUP 5 =  ENDOF		; okay with 5 items for TIB
;    -1 OF  DUP 5 =  ENDOF		; or for EVALUATE string
;    >R DUP 7 =				; otherwise need 7 items
;    IF  DROP REPOSITION-FILE THROW	; reposition to start of line
;        INPUT-FBUF INPUT-FLEN R@ READ-LINE THROW	; re-read it
;	 DROP OVER =			; true if same line length
;	 R@ 5 ROT			; insert fileid & new item count
;    ELSE  FALSE  THEN		    	; not correct items for file
;    R>
;   ENDCASE
;   THEN  R> ROT ROT			; put BLK back
;   IF  DROP SOURCE-ID >R		; drop unneeded count, save old ID
;	BLK !  'SOURCE-ID !		; restore BLK, SOURCE-ID
;       BLK @ ?DUP
;       IF  ROT DROP BLOCK SWAP  THEN   ; for BLK<>0, get valid buffer
;       'SOURCE 2!  >IN !		; restore SOURCE and >IN
;	R@ 0= R@ -1 = OR 0=
;	IF  R@ CLOSE-FILE THROW  THEN	; close any current file
;	R> DROP FALSE
;   ELSE  FOR  DROP  STEP  TRUE	; discard bad parameters
;   THEN ;
defw word_link_151
.word_link_152
defb 13
defm "RESTORE-INPUT"
defb 0
.RESTOREINPUT
call docolon
	defw QDUP,ZEROEQUAL,QBRANCH,rstip1
	defw TRUE,EXIT
.rstip1 defw SWOP,TOR,RFETCH
	defw QBRANCH,rstipD
	defw DUP,LIT,5,EQUAL
	defw BRANCH,rstip8
.rstipD defw OVER,TRUE,QBRANCH,rstip2
	defw ZERO,OVER,EQUAL,QBRANCH,rstip3,DROP
	defw DUP,LIT,5,EQUAL
.rstip2 defw BRANCH,rstip8
.rstip3 defw MINUSONE,OVER,EQUAL,QBRANCH,rstip5,DROP
	defw DUP,LIT,5,EQUAL
.rstip4 defw BRANCH,rstip8
.rstip5 defw TOR,DUP,LIT,7,EQUAL
	defw QBRANCH,rstip6
	defw DROP,REPOSITIONFILE,THROW
	defw INPUTFBUF,INPUTFLEN,RFETCH,READLINE,THROW
	defw DROP,OVER,EQUAL
	defw RFETCH,LIT,5,ROT
	defw BRANCH,rstip7
.rstip6 defw FALSE
.rstip7 defw RFROM,DROP
.rstip8 defw RFROM,ROT,ROT
	defw QBRANCH,rstip9
	defw DROP,SOURCEID,TOR
	defw BLK,STORE,TICKSOURCEID,STORE
	defw BLK,FETCH,QDUP,QBRANCH,rstipE
	defw ROT,DROP,BLOCK,SWOP
.rstipE defw TICKSOURCE,TWOSTORE,TOIN,STORE
	defw RFETCH,ZEROEQUAL,RFETCH,MINUSONE,EQUAL,OR
	defw ZEROEQUAL,QBRANCH,rstipC
	defw RFETCH,CLOSEFILE,THROW
.rstipC defw RFROM,DROP,FALSE
	defw EXIT
.rstip9 defw TOR
.rstipA defw DROP,BRSTEP,rstipA
	defw TRUE
.rstipB defw EXIT
;X REFILL   -- f
;   BLK @ IF  1 BLK +!                          ; for block input, use next
;	      BLK @ BLOCK PAUSE 1024 TRUE
;   ELSE
;   SOURCE-ID CASE
;     0 OF  TIB DUP 80 ACCEPT SPACE TRUE  ENDOF
;    -1 OF  FALSE  ENDOF
;    >R
;    INPUT-FBUF INPUT-FLEN R@ READ-LINE	THROW PAUSE	; read a line
;    IF  INPUT-FBUF SWAP TRUE  THEN		; leave source-spec 
;    R>
;   ENDCASE
;   THEN
;   DUP IF  >R 'SOURCE 2!  0 >IN ! R>  THEN ;
defw word_link_152
.word_link_153
defb 6
defm "REFILL"
defb 0
.REFILL
    	push bc
    	ld bc,(usr_blk)
	ld a,b
	or c
	jr nz,rflBLK
	ld bc,(usr_srcid)
	ld a,b
	or c
	jr z,rflTIB
	ld a,b
	and c
	inc a
	jr z,rflSTR
.rflFIL	ld hl,usr_fline		; stack INPUT-FPOS INPUT-FLEN below FILEID
	push hl
	ld hl,$80
	push hl
	call docolon
	defw READLINE,THROW,PAUSE,refil1 ; leaves: u2 flag
.refil1	ld a,b
	or c
	pop hl			; HL=u2
	jp z,EXIT		; if end of file, just leave FALSE
	ld (usr_source),hl
	ld hl,usr_fline
	ld (usr_source+2),hl	; set source for line of file input
.refil3	ld bc,0
	ld (usr_in),bc		; reset >IN
	dec bc			; and leave TRUE
	jp EXIT
.rflSTR	inc bc			; if source is string, leave FALSE
jp next_code
.rflBLK	inc bc			; go to next block number
	ld (usr_blk),bc
	call docolon
	defw BLOCK,PAUSE,refil2
.refil2	ld hl,1024
	ld (usr_source),hl
	ld (usr_source+2),bc	; set source for block
	jr refil3		; go to reset >IN and leave TRUE
.rflTIB	ld bc,usr_tib
	push bc
	ld bc,80
	call docolon
	defw ACCEPT,SPACE,refil5
.refil5	ld (usr_source),bc
	ld hl,usr_tib
	ld (usr_source+2),hl	; set source for terminal
	jr refil3		; go to reset >IN and leave TRUE
;Z INTERPRETM	i*x -- j*x
;   BEGIN  REFILL  WHILE  INTERPRET  REPEAT ;
defb 0
.INTERPRETM
call docolon
.iprtm1 defw REFILL
	defw QBRANCH,iprtm2
	defw INTERPRET
	defw BRANCH,iprtm1
.iprtm2 defw EXIT
;X INCLUDE-FILE		i*x fileid -- j*x
;   >R ['] INTERPRETM INPUTFBUF INPUTFLEN R>
;   0 NEST-INPUT ;
defw word_link_153
.word_link_154
defb 12
defm "INCLUDE-FILE"
defb 0
.INCLUDEFILE
call docolon
	defw TOR,LIT,INTERPRETM,INPUTFBUF,INPUTFLEN,RFROM
	defw ZERO,NESTINPUT,EXIT
;X INCLUDED		i*x caddr u -- j*x
;   R/O OPEN-FILE THROW
;   INCLUDE-FILE ;
defw word_link_154
.word_link_155
defb 8
defm "INCLUDED"
defb 0
.INCLUDED
call docolon
	defw RSLASHO,OPENFILE,THROW
	defw INCLUDEFILE,EXIT
;C (    --                     skip input until )
;   SOURCE-ID
;   IF  BEGIN  [CHAR] ) PARSE 2DROP
;	       SOURCE NIP >IN @ =
;	       DUP IF  DROP SOURCE + 1- C@ [CHAR] ) <>
;		       DUP IF  DROP REFILL  THEN 
;		   THEN
;       0= UNTIL
;   ELSE  [CHAR] ) PARSE 2DROP
;   THEN ; IMMEDIATE
defw word_link_155
.word_link_156
defb 1
defm "("
defb 128+0
.PAREN
call docolon
        defw SOURCEID,QBRANCH,paren3
.paren1 defw LIT,$29,PARSE,TWODROP
	defw SOURCE,NIP,TOIN,FETCH,EQUAL
	defw DUP
	defw QBRANCH,paren2
	defw DROP,SOURCE,PLUS,ONEMINUS,CFETCH,LIT,$29,NOTEQUAL
	defw DUP
	defw QBRANCH,paren2
	defw DROP,REFILL
.paren2 defw ZEROEQUAL,QBRANCH,paren1
	defw EXIT
.paren3 defw LIT,$29,PARSE,TWODROP
.paren4 defw EXIT
;C S"       --         get in-line string
;   STATE C@
;   IF  POSTPONE (S") (")
;   ELSE  [CHAR] " PARSE
;	  usr_stringscr 2DUP C!
;         CHAR+ SWAP 2DUP 2>R
;         CMOVE 2R>
;   THEN ; IMMEDIATE
defw word_link_156
.word_link_157
defb 2
defm "S"&$22
defb 128+0
.SQUOTE
call docolon
	defw STATE,CFETCH
	defw QBRANCH,squot1
	defw LIT,XSQUOTE,COMMAXT
	defw BRQUOTE
	defw EXIT
.squot1 defw LIT,$22,PARSE
	defw LIT,usr_stringscr,TWODUP,CSTORE
	defw CHARPLUS,SWOP,TWODUP,TWOTOR
	defw CMOVE,TWORFROM
.squot2 defw EXIT
;X \		-- comments to end of line
;   BLK @
;   IF  >IN @ 64 / 1+ 16 MIN 64 *
;   ELSE  SOURCE NIP
;   THEN  >IN ! ; IMMEDIATE
defw word_link_157
.word_link_158
defb 1
defm "\"
defb 128+0
.BACKSLASH
call docolon
	defw BLK,FETCH
	defw QBRANCH,bslsh1
	defw TOIN,FETCH,LIT,64,SLASH,ONEPLUS
	defw LIT,16,MIN,LIT,64,STAR
	defw BRANCH,bslsh2
.bslsh1 defw SOURCE,NIP
.bslsh2 defw TOIN,STORE,EXIT
; BLOCK words =================================
; User variables (initially zero)
;  'BUFFER		; address of block buffer data structure or zero
;  BLOCK-IDS		; IDs of files containing blocks (4 cells or zero)
;  #BUFS		; number of buffers 1..4
; The block buffer data structure is as follows:
;  +0 (4) Buffer MRU list
;  +4 (8) Block number for each buffer (or 0) with bit 15=update flag
; +12 (x) 1024 bytes per block buffer
defb 0
.TICKBUFFER
call docon
	defw usr_tickbuffer
defb 0
.BLOCKID
call docon
	defw usr_blockids
defb 0
.NUMBUFS
call docon
	defw usr_numbufs
; 1-4 block buffers are allocated in RAM with BLKS. EMPTY-BUFFERS is used by
; BLKS and COLD to initialise the structure.
; If any attempt to access blocks is made before this, exception -35
; is THROWn. Interpretation words using blocks may THROW implementation-
; defined file exceptions.
;X EMPTY-BUFFERS
;   'BUFFER @ ?DUP
;   IF  0 SWAP  4 FOR  2DUP C! SWAP 1+ SWAP 1+  STEP  NIP
;       8 ERASE
;   THEN ;
defw word_link_158
.word_link_159
defb 13
defm "EMPTY-BUFFERS"
defb 0
.EMPTYBUFFERS
	ld hl,(usr_tickbuffer)
	ld a,h
	or l
	jp z,next_code			; do nothing if no structure
	push bc
	ld bc,$0400			; B=4, C=0
.blkin1	ld (hl),c			; set MRU list to 0,1,2,3
	inc hl
	inc c
	djnz blkin1
	ld bc,$0800			; B=8, C=0
.blkin2	ld (hl),c			; erase list of block numbers
	inc hl
	djnz blkin2
	pop bc
jp next_code
; BLKS ( n -- )
;   'BUFFER @ OVER 1- 3 U> OR
;   IF  -4092 THROW  THEN	; exception if blocks already allocated
;   DUP #BUFS C!
;   CURDS @ RAM HERE 'BUFFER !		; store address of structure in RAM
;   SWAP 10 LSHIFT 12 + ALLOT		; allocate region
;   CURDS ! EMPTY-BUFFERS ;		; reset dataspace & initialise struct
defw word_link_159
.word_link_160
defb 4
defm "BLKS"
defb 0
.BLKS
call docolon
	defw TICKBUFFER,FETCH,OVER,ONEMINUS,LIT,3,UGREATER,OR
	defw QBRANCH,blks1
	defw LIT,-4092,THROW
.blks1	defw DUP,NUMBUFS,CSTORE
	defw CURDS,FETCH,RAM,HERE,TICKBUFFER,STORE
	defw SWOP,LIT,10,LSHIFT,LIT,12,PLUS,ALLOT
	defw CURDS,STORE,EMPTYBUFFERS,EXIT
; Four block mappings are available, with n as follows:
;  n=0	blocks     1...4096
;  n=1  blocks  4097...8192
;  n=2  blocks  8193..12288
;  n=3  blocks 12289..16384
;Z MAP		caddr u n --		Map range of blocks to a file
;   DUP UNMAP
;   >R  R/W OPEN-FILE THROW  BLOCKID R> 2* + ! ;
defw word_link_160
.word_link_161
defb 3
defm "MAP"
defb 0
.MAP
call docolon
	defw DUP,UNMAP
	defw TOR,RSLASHW,OPENFILE,THROW
	defw BLOCKID,RFROM,TWOSTAR,PLUS,STORE,EXIT
;Z UNMAP	n --			Unmap file from range of blocks
;   DUP 3 U> IF  -35 THROW  THEN	exception -35 if invalid block range
;   FLUSH
;   2* BLOCKID + DUP @
;   ?DUP IF  CLOSE-FILE THROW  THEN
;   0 SWAP ! ;
defw word_link_161
.word_link_162
defb 5
defm "UNMAP"
defb 0
.UNMAP
call docolon
	defw DUP,LIT,3,UGREATER,QBRANCH,unmap2
	defw LIT,-35,THROW
.unmap2 defw FLUSH
	defw TWOSTAR,BLOCKID,PLUS,DUP,FETCH
	defw QDUP,QBRANCH,unmap1
	defw CLOSEFILE,THROW
.unmap1	defw ZERO,SWOP,STORE,EXIT
;Z BLOCK-SEEK	u -- fileid		Seek to a block
;   BLOCKS? 1- 4 NSPLIT
;   2* BLOCKID + @ >R
;   1024 UM* R@ REPOSITION-FILE THROW
;   R> ;
defb 0
.BLOCKSEEK
call docolon
	defw BLOCKSQ
	defw ONEMINUS,LIT,4,NSPLIT
	defw TWOSTAR,BLOCKID,PLUS,FETCH,TOR
	defw LIT,1024,UMSTAR,RFETCH,REPOSITIONFILE,THROW
	defw RFROM
	defw EXIT
;Z SAVEBUF	n --			Save block in buffer n if necessary
defb 0
.SAVEBUF
	ld hl,(usr_tickbuffer)
	ld a,c
	add hl,bc
	add hl,bc
	ld c,5
	add hl,bc			; HL points to high byte of block num
	bit 7,(hl)
	jr z,svbuf2			; do nothing if not updated
	res 7,(hl)
	ld b,(hl)
	dec hl
	ld c,(hl)			; BC=block number
	exx
	ld hl,(usr_tickbuffer)
	ld bc,12
	add hl,bc			; HL points to buffer 0
	ld bc,1024
	and a
	jr z,svbuf1
.svbflp	add hl,bc
	dec a
	jr nz,svbflp
.svbuf1	push hl				; stack address of buffer to save
	push bc				; stack 1024
	exx
	call docolon
	defw BLOCKSEEK,WRITEFILE,THROW,EXIT
.svbuf2	pop bc				; new TOS
jp next_code
;Z BLOCKS?				THROW an exception if no blocks
;   'BUFFER @ 0=
;   IF  -35 THROW  THEN ;
defb 0
.BLOCKSQ
	ld hl,(usr_tickbuffer)
	ld a,h
	or l
	jp nz,next_code			; okay if 'BUFFER<>0
.thro35	ld bc,-35
	jp THROW			; else -35 THROW
;Z FINDBUF	u -- caddr flag		Find buffer for block: TRUE if loaded
;					Updates MRU list. Does BLOCKS? itself
defb 0
.FINDBUF
	push bc
	exx				; use alternate set
	pop bc
	ld hl,(usr_tickbuffer)
	ld a,h
	or l
	jr z,thro35			; error if no blocks
	dec bc
	ld a,b
	inc bc
	and $c0
	jr nz,thro35			; or if block number >16384
	inc hl
	inc hl
	inc hl
	inc hl				; HL=address of block list
	ld a,4				; A=4-current buf#
.fbuf1	ld e,(hl)
	inc hl
	ld d,(hl)
	inc hl
	res 7,d
	ex de,hl
	and a
	sbc hl,bc
	ex de,hl
	jr z,fbuf2			; move on if found block in a buffer
	dec a
	jr nz,fbuf1			; back to search others
	ld a,(usr_numbufs)
	dec a				; A=offset of LRU buffer
	push bc				; save block number
	ld c,a
	ld b,0
	ld hl,(usr_tickbuffer)
	push hl
	add hl,bc
	ld c,(hl)			; BC=LRU buffer number
	pop hl
	inc hl
	inc hl
	inc hl
	inc hl
	add hl,bc
	add hl,bc			; HL=address to store block #
	push hl				; save it
	push bc
	call setmru			; set it as MRU buffer, get addr in HL
	pop bc
	push hl				; stack caddr
	ld hl,0
	push hl				; stack FALSE
	push bc
	exx				; back to normal set
	pop bc				; TOS=LRU buffer number again
	call docolon
	defw SAVEBUF,TWOSWAP,STORE,EXIT	; save buffer, set block #, exit
.fbuf2	ld e,a
	ld a,4
	sub e
	ld c,a				; C=buffer number
	call setmru			; set it as MRU buffer, get addr in HL
	push hl				; stack caddr
	exx				; back to normal set
	ld bc,-1			; TOS=TRUE, found in buffer
jp next_code
; SetMRU subroutine
; On entry, C=buffer number (0..3)
; On exit, HL=address of buffer
.setmru	ld de,(usr_tickbuffer)		; DE=address of MRU list
	ld hl,12-1024
	add hl,de			; HL=address of buffer 0 - 1024
	ex de,hl
	ld b,c
.setmr2	ld a,(hl)
	ld (hl),b			; move entries down list
	inc hl
	ld b,a
	cp c
	jr nz,setmr2			; until position of ours filled
	ex de,hl
	ld de,1024
	inc c
.setmr3	add hl,de
	dec c
	jr nz,setmr3			; generate buffer address
	ret
;X UPDATE
;   BLOCKS?
;   'BUFFER @ DUP C@ 2* + 4 +
;   DUP @ 32768 OR SWAP ! ;  
defw word_link_162
.word_link_163
defb 6
defm "UPDATE"
defb 0
.UPDATE
	ld hl,(usr_tickbuffer)
	ld a,h
	or l
	jp z,thro35			; do the -35 THROW if no 'BUFFER
	push bc
	ld a,(hl)			; A=MRU buffer number
	add a,a
	ld c,a
	ld b,0
	add hl,bc
	ld c,5
	add hl,bc			; HL points to high byte of block number
	pop bc
	set 7,(hl)			; set update flag
jp next_code
;X SAVE-BUFFERS
;   BLOCKS? 
;   #BUFS C@ 0 DO  I SAVEBUF  LOOP ;
defw word_link_163
.word_link_164
defb 12
defm "SAVE-BUFFERS"
defb 0
.SAVEBUFFERS
call docolon
	defw BLOCKSQ
	defw NUMBUFS,CFETCH,ZERO,XDO
.saveb1	defw II,SAVEBUF,XLOOP,saveb1
	defw EXIT
;X FLUSH
;   SAVE-BUFFERS EMPTY-BUFFERS ;
defw word_link_164
.word_link_165
defb 5
defm "FLUSH"
defb 0
.FLUSH
call docolon
	defw SAVEBUFFERS,EMPTYBUFFERS,EXIT
;X BUFFER	u -- addr
;   FINDBUF DROP ;
defw word_link_165
.word_link_166
defb 6
defm "BUFFER"
defb 0
.BUFFER
call docolon
	defw FINDBUF,DROP
	defw EXIT
;X BLOCK	u -- addr
;   DUP FINDBUF
;   IF  NIP
;   ELSE  TUCK 1024 ROT BLOCK-SEEK READ-FILE THROW DROP
;   THEN ;
defw word_link_166
.word_link_167
defb 5
defm "BLOCK"
defb 0
.BLOCK
call docolon
	defw DUP,FINDBUF
	defw QBRANCH,block1
	defw NIP,EXIT
.block1	defw TUCK,LIT,1024,ROT
	defw BLOCKSEEK,READFILE,THROW,DROP
	defw EXIT
;X LOAD		i*x u -- j*x
;   >R
;   ['] INTERPRET R@ BLOCK 1024 0 R>
;   NEST-INPUT ; 
defw word_link_167
.word_link_168
defb 4
defm "LOAD"
defb 0
.LOAD
call docolon
        defw TOR
	defw LIT,INTERPRET,RFETCH
	defw BLOCK,LIT,1024,ZERO,RFROM
	defw NESTINPUT,EXIT
;X THRU		i*x u1 u2 -- j*x
;   1+ SWAP DO  I LOAD  LOOP ;
defw word_link_168
.word_link_169
defb 4
defm "THRU"
defb 0
.THRU
call docolon
	defw ONEPLUS,SWOP,XDO
.thru1  defw II,LOAD,XLOOP,thru1
	defw EXIT
; Z88 CamelForth
; camelhi.s (mostly high-level system-independent words)
; SYSTEM VARIABLES & CONSTANTS ==================
;C BL      -- char            an ASCII space
defw word_link_169
.word_link_170
defb 2
defm "BL"
defb 0
.BL
call docon
        defw $20
;X tib     -- a-addr     Terminal Input Buffer
defw word_link_170
.word_link_171
defb 3
defm "TIB"
defb 0
.TIB
call docon
        defw usr_tib
;X TRUE    -- true	True flag
;  -1 CONSTANT TRUE
defw word_link_171
.word_link_172
defb 4
defm "TRUE"
defb 0
.TRUE
call docon
	defw -1
;X FALSE   -- false	False flag
;   0 CONSTANT FALSE
defw word_link_172
.word_link_173
defb 5
defm "FALSE"
defb 0
.FALSE
call docon
	defw 0
;Z U0      -- a-addr       current user area adrs
;  0 USER U0
defw word_link_173
.word_link_174
defb 2
defm "U0"
defb 0
.U0
call docon
        defw userst
;C >IN     -- a-addr        holds offset into TIB
defw word_link_174
.word_link_175
defb 3
defm ">IN"
defb 0
.TOIN
call docon
        defw usr_in
;C BASE    -- a-addr       holds conversion radix
defw word_link_175
.word_link_176
defb 4
defm "BASE"
defb basen-basef
.BASE
.basef	push bc
	push iy
	pop hl
	ld bc,usr_base
	add hl,bc
	ld b,h
	ld c,l
.basen
jp next_code
;C STATE   -- a-addr       holds compiler state
;  This holds 0 in interpret mode and -1 in compile mode
;  In compile mode, the usr_fastcomp variable determines whether fast compilation
;  is on.
defw word_link_176
.word_link_177
defb 5
defm "STATE"
defb 0
.STATE
call docon
    	defw usr_state
;Z FAST?   -- flag	  return fast code compilation mode (0 or 1)
defw word_link_177
.word_link_178
defb 5
defm "FAST?"
defb 0
.FASTQ
	push bc
	ld a,(usr_fastcomp)
	ld c,a
	ld b,0
jp next_code
;Z INACC?   -- c-addr       byte variable, holds one if ACCEPT executing
defw word_link_178
.word_link_179
defb 6
defm "INACC?"
defb 0
.INACCEPT
call docon
	defw usr_inaccept
;Z CURNS    -- a-addr	    holds current name/codespace pointer
defb 0
.CURNS
call docon
	defw usr_curns
;Z CURDS    -- a-addr	    holds current dataspace pointer
defb 0
.CURDS
call docon
	defw usr_curds
;Z DP	    -- a-addr	    address of current dataspace pointer
;  CURDS @ ;
defw word_link_179
.word_link_180
defb 2
defm "DP"
defb dpn-dpf
.DP
.dpf    push bc
	ld bc,(usr_curds)
.dpn
jp next_code
;Z 'SOURCE  -- a-addr      two cells: len, adrs
defb 0
.TICKSOURCE
call docon
	defw usr_source
;Z LATEST    -- a-addr     last word in dict.
defw word_link_180
.word_link_181
defb 6
defm "LATEST"
defb 0
.LATEST
call docon
        defw usr_latest
;Z LP       -- a-addr     Leave-stack pointer
defb 0
.LP
	push bc
	push iy
	pop hl
	ld bc,usr_lp
	add hl,bc
	ld b,h
	ld c,l
jp next_code
;Z 'SOURCE-ID  -- a-addr
defb 0
.TICKSOURCEID
call docon
    	defw usr_srcid
;X BLK		-- a-addr
defw word_link_181
.word_link_182
defb 3
defm "BLK"
defb 0
.BLK
call docon
	defw usr_blk
;X SOURCE-ID    -- sourceid
;   'SOURCE-ID @ ;
defw word_link_182
.word_link_183
defb 9
defm "SOURCE-ID"
defb srcidn-srcidf
.SOURCEID
.srcidf push bc
	ld bc,(usr_srcid)
.srcidn
jp next_code
;X PAD       -- a-addr    user PAD buffer
;                         = end of hold area!
defw word_link_183
.word_link_184
defb 3
defm "PAD"
defb 0
.PAD
call docon
        defw usr_pad
; ARITHMETIC OPERATORS ==========================
;C S>D    n -- d          single -> double prec.
;   DUP 0< ;
defw word_link_184
.word_link_185
defb 3
defm "S>D"
defb 0
.STOD
call docolon
        defw DUP,ZEROLESS,EXIT
;Z ?NEGATE  n1 n2 -- n3  negate n1 if n2 negative
;   0< IF NEGATE THEN ;        ...a common factor
defb 0
.QNEGATE
	bit 7,b
	pop bc
	jr z,qnegn
	ld a,b
	cpl
	ld b,a
	ld a,c
	cpl
	ld c,a
	inc bc
.qnegn
jp next_code
;C ABS     n1 -- +n2     absolute value
;   DUP ?NEGATE ;
defw word_link_185
.word_link_186
defb 3
defm "ABS"
defb 0
.ABS
call docolon
        defw DUP,QNEGATE,EXIT
;X DNEGATE   d1 -- d2     negate double precision
;   SWAP INVERT SWAP INVERT 1 M+ ;
defw word_link_186
.word_link_187
defb 7
defm "DNEGATE"
defb 0
.DNEGATE
call docolon
        defw SWOP,INVERT,SWOP,INVERT,ONE,MPLUS
        defw EXIT
;Z ?DNEGATE  d1 n -- d2   negate d1 if n negative
;   0< IF DNEGATE THEN ;       ...a common factor
defb 0
.QDNEGATE
call docolon
        defw ZEROLESS,QBRANCH,DNEG1,DNEGATE
.DNEG1  defw EXIT
;X DABS     d1 -- +d2    absolute value dbl.prec.
;   DUP ?DNEGATE ;
defw word_link_187
.word_link_188
defb 4
defm "DABS"
defb 0
.DABS
call docolon
        defw DUP,QDNEGATE,EXIT
;C M*     n1 n2 -- d    signed 16*16->32 multiply
;   2DUP XOR >R        carries sign of the result
;   SWAP ABS SWAP ABS UM*
;   R> ?DNEGATE ;
defw word_link_188
.word_link_189
defb 2
defm "M*"
defb 0
.MSTAR
call docolon
        defw TWODUP,XOR,TOR
        defw SWOP,ABS,SWOP,ABS,UMSTAR
        defw RFROM,QDNEGATE,EXIT
;C SM/REM   d1 n1 -- n2 n3   symmetric signed div
;   2DUP XOR >R              sign of quotient
;   OVER >R                  sign of remainder
;   ABS >R DABS R> UM/MOD
;   SWAP R> ?NEGATE
;   SWAP R> ?NEGATE ;
; Ref. dpANS-6 section 3.2.2.1.
defw word_link_189
.word_link_190
defb 6
defm "SM/REM"
defb 0
.SMSLASHREM
call docolon
        defw TWODUP,XOR,TOR,OVER,TOR
        defw ABS,TOR,DABS,RFROM,UMSLASHMOD
        defw SWOP,RFROM,QNEGATE,SWOP,RFROM,QNEGATE
        defw EXIT
;C FM/MOD   d1 n1 -- n2 n3   floored signed div'n
;   DUP >R              save divisor
;   SM/REM
;   OVER 0<> OVER 0< AND
;   IF           if quotient negative AND remainder not zero
;       SWAP R> +         add divisor to rem'dr
;       SWAP 1-           decrement quotient
;   ELSE R> DROP THEN ;
; Ref. dpANS-6 section 3.2.2.1.
defw word_link_190
.word_link_191
defb 6
defm "FM/MOD"
defb 0
.FMSLASHMOD
call docolon
        defw DUP,TOR,SMSLASHREM
        defw OVER,ZERONOTEQUAL,OVER,ZEROLESS,AND,QBRANCH,FMMOD1
        defw SWOP,RFROM,PLUS,SWOP,ONEMINUS
        defw EXIT
.FMMOD1 defw RFROM,DROP
.FMMOD2 defw EXIT
;C *      n1 n2 -- n3       signed multiply
;   M* DROP ;
defw word_link_191
.word_link_192
defb 1
defm "*"
defb 0
.STAR
call docolon
        defw MSTAR,DROP,EXIT
;C /MOD   n1 n2 -- n3 n4    signed divide/rem'dr
;   >R S>D R> FM/MOD ;
defw word_link_192
.word_link_193
defb 4
defm "/MOD"
defb 0
.SLASHMOD
call docolon
        defw TOR,STOD,RFROM,FMSLASHMOD,EXIT
;C /      n1 n2 -- n3       signed divide
;   /MOD nip ;
defw word_link_193
.word_link_194
defb 1
defm "/"
defb 0
.SLASH
call docolon
        defw SLASHMOD,NIP,EXIT
;C MOD    n1 n2 -- n3       signed remainder
;   /MOD DROP ;
defw word_link_194
.word_link_195
defb 3
defm "MOD"
defb 0
.MOD
call docolon
        defw SLASHMOD,DROP,EXIT
;C */MOD  n1 n2 n3 -- n4 n5    n1*n2/n3, rem&quot
;   >R M* R> FM/MOD ;
defw word_link_195
.word_link_196
defb 5
defm "*/MOD"
defb 0
.SSMOD
call docolon
        defw TOR,MSTAR,RFROM,FMSLASHMOD,EXIT
;C */     n1 n2 n3 -- n4        n1*n2/n3
;   */MOD nip ;
defw word_link_196
.word_link_197
defb 2
defm "*/"
defb 0
.STARSLASH
call docolon
        defw SSMOD,NIP,EXIT
;C MAX    n1 n2 -- n3       signed maximum
;   2DUP < IF SWAP THEN DROP ;
defw word_link_197
.word_link_198
defb 3
defm "MAX"
defb 0
.MAX
call docolon
        defw TWODUP,LESS,QBRANCH,MAX1,SWOP
.MAX1   defw DROP,EXIT
;C MIN    n1 n2 -- n3       signed minimum
;   2DUP > IF SWAP THEN DROP ;
defw word_link_198
.word_link_199
defb 3
defm "MIN"
defb 0
.MIN
call docolon
        defw TWODUP,GREATER,QBRANCH,MIN1,SWOP
.MIN1   defw DROP,EXIT
; TRIGONOMETRIC FUNCTIONS
;Z sines	-- a-addr	table of sines (hidden)
;   CREATE sines .. , .... ;
defb 0
.sines
call docreate
defw $C000 | (ASMPC+2)
	defw 0000,0175,0349,0523,0698,0872,1045
	defw 1219,1392,1564,1736,1908,2079,2250
	defw 2419,2588,2756,2924,3090,3256,3420
	defw 3548,3746,3907,4067,4226,4384,4540
	defw 4695,4848,5000,5150,5229,5446,5592
	defw 5736,5878,6018,6157,6293,6428,6561
	defw 6691,6820,6947,7071,7193,7313,7431
	defw 7547,7660,7771,7880,7986,8090,8191
	defw 8290,8387,8480,8572,8660,8746,8829
	defw 8910,8988,9063,9135,9205,9272,9336
	defw 9397,9455,9511,9563,9613,9659,9703
	defw 9744,9781,9816,9848,9877,9903,9926
	defw 9956,9962,9976,9986,9994,9998,10000
;Z SIN		angle -- sin*10000
;   ABS 90 /MOD
;   TUCK 1 AND IF  90 SWAP -  THEN
;   CELLS sines + @
;   SWAP 2 AND IF  NEGATE  THEN ;
defw word_link_199
.word_link_200
defb 3
defm "SIN"
defb 0
.SIN
call docolon
	defw ABS,LIT,90,SLASHMOD
	defw TUCK,ONE,AND,QBRANCH,sin1
	defw LIT,90,SWOP,MINUS
.sin1   defw CELLS,sines,PLUS,FETCH
	defw SWOP,LIT,2,AND,QBRANCH,sin2
	defw NEGATE
.sin2   defw EXIT
;Z COS		angle -- cos*10000
;   90 + SIN ;
defw word_link_200
.word_link_201
defb 3
defm "COS"
defb 0
.COS
call docolon
	defw LIT,90,PLUS,SIN,EXIT
;Z SIN*		n angle -- n*sin(angle)
;   SIN 10000 */ ;
defw word_link_201
.word_link_202
defb 4
defm "SIN*"
defb 0
.SINSTAR
call docolon
	defw SIN,LIT,10000,STARSLASH,EXIT
;Z COS*		n angle -- n*cos(angle)
;   COS 10000 */ ;
defw word_link_202
.word_link_203
defb 4
defm "COS*"
defb 0
.COSSTAR
call docolon
	defw COS,LIT,10000,STARSLASH,EXIT
; DOUBLE OPERATORS ==============================
;C 2@    a-addr -- x1 x2    fetch 2 cells
;   DUP CELL+ @ SWAP @ ;
;   the lower address will appear on top of stack
defw word_link_203
.word_link_204
defb 2
defm "2@"
defb twoftn-twoftf
.TWOFETCH
.twoftf	ld h,b
	ld l,c
	ld c,(hl)
	inc hl
	ld b,(hl)
	inc hl
	ld a,(hl)
	inc hl
	ld h,(hl)
	ld l,a
	push hl
.twoftn
jp next_code
;C 2!    x1 x2 a-addr --    store 2 cells
;   SWAP OVER ! CELL+ ! ;
;   the top of stack is stored at the lower adrs
defw word_link_204
.word_link_205
defb 2
defm "2!"
defb twostn-twostf
.TWOSTORE
.twostf	ld h,b
	ld l,c
	pop bc
	ld (hl),c
	inc hl
	ld (hl),b
	inc hl
	pop bc
	ld (hl),c
	inc hl
	ld (hl),b
	pop bc
.twostn
jp next_code
;C 2DROP  x1 x2 --          drop 2 cells
;   DROP DROP ;
defw word_link_205
.word_link_206
defb 5
defm "2DROP"
defb tdropn-tdropf
.TWODROP
.tdropf pop bc
	pop bc
.tdropn
jp next_code
;C 2DUP   x1 x2 -- x1 x2 x1 x2   dup top 2 cells
;   OVER OVER ;
defw word_link_206
.word_link_207
defb 4
defm "2DUP"
defb tdupn-tdupf
.TWODUP
.tdupf  pop hl
	push hl
	push bc
	push hl
.tdupn
jp next_code
;C 2SWAP  x1 x2 x3 x4 -- x3 x4 x1 x2  per diagram
;   ROT >R ROT R> ;
defw word_link_207
.word_link_208
defb 5
defm "2SWAP"
defb tswapn-tswapf
.TWOSWAP
.tswapf pop hl  ; bc=x4, hl=x3
	exx
	pop bc
	pop hl	; bc'=x2, hl'=x1
	exx
	push hl
	push bc
	exx
	push hl
	push bc
	exx
	pop bc
.tswapn
jp next_code
;C 2OVER  x1 x2 x3 x4 -- x1 x2 x3 x4 x1 x2
;   >R >R 2DUP R> R> 2SWAP ;
defw word_link_208
.word_link_209
defb 5
defm "2OVER"
defb tovern-toverf
.TWOOVER
.toverf	exx
	pop hl
	pop de
	pop bc
	push bc
	push de
	push hl
	exx
	push bc
	exx
	push bc
	push de
	exx
	pop bc
.tovern
jp next_code
; INPUT/OUTPUT ==================================
;C COUNT   c-addr1 -- c-addr2 u  counted->adr/len
;   DUP CHAR+ SWAP C@ ;
defw word_link_209
.word_link_210
defb 5
defm "COUNT"
defb counn-counf
.COUNT
.counf  ld a,(bc)
	inc bc
	push bc
	ld c,a
	ld b,0
.counn
jp next_code
;C CR      --               output newline
;   0D EMIT 0A EMIT ;
defw word_link_210
.word_link_211
defb 2
defm "CR"
defb 0
.CRR
call docolon
        defw LIT,$0d,EMIT,LIT,$0a,EMIT,EXIT
;C SPACE   --               output a space
;   BL EMIT ;
defw word_link_211
.word_link_212
defb 5
defm "SPACE"
defb 0
.SPACE
call docolon
        defw BL,EMIT,EXIT
;C SPACES   n --            output n spaces
;   BEGIN DUP WHILE SPACE 1- REPEAT DROP ;
defw word_link_212
.word_link_213
defb 6
defm "SPACES"
defb 0
.SPACES
call docolon
.SPCS1  defw DUP,QBRANCH,SPCS2
        defw SPACE,ONEMINUS,BRANCH,SPCS1
.SPCS2  defw DROP,EXIT
;Z UMIN     u1 u2 -- u      unsigned minimum
;   2DUP U> IF SWAP THEN DROP ;
defw word_link_213
.word_link_214
defb 4
defm "UMIN"
defb 0
.UMIN
call docolon
        defw TWODUP,UGREATER,QBRANCH,UMIN1,SWOP
.UMIN1  defw DROP,EXIT
;Z UMAX    u1 u2 -- u       unsigned maximum
;   2DUP U< IF SWAP THEN DROP ;
defw word_link_214
.word_link_215
defb 4
defm "UMAX"
defb 0
.UMAX
call docolon
        defw TWODUP,ULESS,QBRANCH,UMAX1,SWOP
.UMAX1  defw DROP,EXIT
;Z ACCEPT	caddr +n|-n -- +n'	Get line from terminal
;   INACC? C@ ROT ROT 1 INACC? C!	If n<0, uses current contents of buffer
;   DUP 0< IF  NEGATE 2DUP -TRAILING TUCK TYPE
;          ELSE  0  THEN  ROT OVER	(S: maxlen curlen addr pos )
;   (ACC_MAIL)
;   PENDING-CHAR @ DUP 0<  -1 PENDING-CHAR !
; if DROP
;   BEGIN  EKEY
; then
;          DUP 13 <>
;   WHILE  DUP 31 U> OVER 127 U< AND
;          IF  >R 2OVER U>
;              IF  R@ CEMIT
;                  DUP 2OVER ROT TUCK + DUP 1+ 2SWAP - CMOVE>
;                  2DUP + R> SWAP C!
;                  1+ ROT 1+
;                  2DUP SWAP - ?DUP
;                  IF  DUP >R 2OVER + R@ TYPE R> 8 MEMIT  THEN
;                  ROT ROT
;              ELSE  R> DROP  THEN
;          ELSE  2DUP 8 = SWAP 0> AND
;                IF  DROP DUP 2OVER ROT TUCK + DUP 1- 2SWAP - CMOVE
;                    1- ROT 1-
;                    2DUP SWAP - ?DUP
;                    IF  DUP >R 2OVER + R@ TYPE R> 8 MEMIT  THEN
;                    ROT ROT
;                ELSE  DUP 508 =
;                IF  DROP DUP IF  1- 8 CEMIT  THEN  
;                ELSE  DUP 509 =
;		 IF  DROP 2OVER NIP OVER U> IF  1+ 9 CEMIT  THEN
;		 ELSE  DUP 500 =
;		 IF  DROP 8 MEMIT 0
;		 ELSE  DUP 501 =
;		 IF  DROP >R OVER DUP R> - 9 MEMIT
;		 ELSE  DUP 256 =
;                IF  DROP (ACC_MAIL)
;                ELSE  0 INACCEPT C! (ACC_EVT) 1 INACCEPT C!
;                THEN THEN THEN THEN THEN
;          THEN
;   REPEAT  SWAP INACCEPT C!
;   2DROP DROP NIP DUP R> - 9 MEMIT ; 	; move cursor to end of input
defw word_link_215
.word_link_216
defb 6
defm "ACCEPT"
defb 0
.ACCEPT
call docolon
	defw INACCEPT,CFETCH,ROT,ROT
	defw DUP,ZEROLESS,QBRANCH,cacc1
	defw NEGATE,TWODUP,MINUSTRAILING,TUCK,TYPE,BRANCH,cacc2
.cacc1	defw ZERO
.cacc2	defw ROT,OVER,BRACCMAIL
	defw PENDINGCHAR,FETCH,DUP,ZEROLESS,MINUSONE,PENDINGCHAR,STORE
	defw QBRANCH,caccA,DROP
.cacc335 defw ONE,INACCEPT,CSTORE
.cacc34	defw EKEY
.caccA	defw caccA2
.caccA2	ld a,b
	and a
	ld a,c
	jr nz,cacot2
	cp 13
	jp z,cacend		; out of loop if CR
	cp 32
	jr c,cacoth
	cp 128
	jr nc,cacoth		; by this stage, 32<=char=<127
	pop bc
	pop hl
	exx
	pop bc
	pop hl
	push hl
	push bc
	and a
	sbc hl,bc
	exx
	push hl
	jr z,cacclp		; do nothing if maxlen=curlen
	pop hl
	pop de
	inc de
	push de
	push hl
	inc bc
	push bc			; S: maxlen curlen+1 addr pos+1
	add hl,bc
	dec hl			; HL=addr+pos
	ex de,hl
	and a
	sbc hl,bc
	ex de,hl		; DE=curlen-pos
	push de
.inschr	ld c,(hl)		; get next char to move up
	ld (hl),a		; insert a character and emit it
	call_oz(os_out)
	inc hl
	ld a,d
	or e
	jr z,endins
	dec de
	ld a,c
	jr inschr
.endins	pop hl
.enddel	ld c,8
	call memit		; move cursor back to required position
.cacpop	pop bc			; BC=TOS again
.cacclp	ld de,caccA
	jp EKEY			; next key and loop back
.cacoth	cp 8
	jp nz,cacevt		; only 8 dealt with if B=0
	pop bc
	ld a,b
	or c
	jr z,cacclp		; do nothing if pos=0
	pop hl
	pop de
	dec de
	push de
	push hl
	dec bc
	push bc			; S: maxlen curlen-1 addr pos-1
	add hl,bc
	inc hl			; HL=addr+pos
	ex de,hl
	and a
	sbc hl,bc
	ex de,hl		; DE=curlen-pos
	push de
	ld a,8			; go back 1 pos
.dellp	call_oz(os_out)		; emit char
	ld a,d
	or e
	jr z,findel
	dec de
	ld a,(hl)
	dec hl
	ld (hl),a		; move char back
	inc hl
	inc hl
	jr dellp
.findel	ld a,32
	call_oz(os_out)		; emit a space to erase final character
	pop hl
	inc hl
	jr enddel
.cacot2	cp 508-256
	jr z,cac508
	cp 509-256
	jr z,cac509
	cp 500-256
	jr z,cac500
	cp 501-256
	jr z,cac501
	and a
	jr nz,cacevt
.cac256 pop bc
	ld de,cacc34
	jp BRACCMAIL		; DROP (ACC_MAIL)
.cac501	pop bc			; BC=pos
	pop de			; DE=addr
	pop hl			; HL=curlen
	push hl
	push de
	push hl			; S: maxlen curlen addr curlen
	and a
	sbc hl,bc
	ld c,9
	call memit		; move cursor right
	jr cacpop
.cac500	pop hl
	ld c,8
	call memit		; move cursor left
	ld bc,0
	jr cacclp
.cac508 pop bc
	ld a,b
	or c
	jr z,cacclp
	dec bc
	ld a,8
	call_oz(os_out)
	jr cacclp
.cac509	pop bc			; BC=pos
	pop de			; DE=addr
	pop hl			; HL=curlen
	push hl
	push de
	and a
	sbc hl,bc
	jr c,dcaclp
	jr z,dcaclp
	inc bc
	ld a,9
	call_oz(os_out)
.dcaclp	jp cacclp
.cacevt	xor a
	ld (usr_inaccept),a	
	ld de,cacc335
	jp BRACCEVT		; (ACC_EVT) and loop back
.cacend	pop bc			; BC=pos
	pop af
	pop hl			; HL=curlen
	pop af
	push hl
	and a
	sbc hl,bc		; HL=curlen-pos
	ld c,9
	call memit		; get to end of line
	pop bc			; BC=curlen
	pop hl			; L=original INACCEPT
	ld a,l
	ld (usr_inaccept),a	; reset INACCEPT
	jp EXIT
; Subroutine to emit HL repetitions of char in C
.memit	ld a,h
	or l
	ret z
	ld a,c
	call_oz(os_out)
	dec hl
	jr memit
;Z (S")     -- c-addr u   run-time code for S"
;   R> COUNT 2DUP + ALIGNED >R  ;
defb 0
.XSQUOTE
call docolon
        defw RFROM,COUNT,TWODUP,PLUS,TOR
        defw EXIT
;Z (")		"ccc<quote>" --
;   [CHAR] " PARSE
;   DUP C, HERE SWAP DUP ALLOT CMOVE ;
defb 0
.BRQUOTE
call docolon
	defw LIT,$22,PARSE
	defw DUP,CCOMMA,HERE,SWOP,DUP,ALLOT,CMOVE,EXIT
;C ."       --         compile string to print
;   POSTPONE S"  POSTPONE TYPE ; IMMEDIATE
defw word_link_216
.word_link_217
defb 2
defm "."&$22
defb 128+0
.DOTQUOTE
call docolon
        defw SQUOTE
        defw LIT,TYPE,COMMAXT
        defw EXIT
;X .(		--	display comments
;   [CHAR] ) PARSE TYPE ; IMMEDIATE
defw word_link_217
.word_link_218
defb 2
defm ".("
defb 128+0
.DOTPAREN
call docolon
	defw LIT,$29,PARSE,TYPE,EXIT
; NUMERIC OUTPUT ================================
; Numeric conversion is done l.s.digit first, so
; the output buffer is built backwards in memory.
; Some double-precision arithmetic operators are
; needed to implement ANSI numeric conversion.
;Z UD/MOD   ud1 u2 -- u3 ud4   32/16->32 divide
;   >R 0 R@ UM/MOD  ROT ROT R> UM/MOD ROT ;
defw word_link_218
.word_link_219
defb 6
defm "UD/MOD"
defb 0
.UDSLASHMOD
call docolon
        defw TOR,ZERO,RFETCH,UMSLASHMOD,ROT,ROT
        defw RFROM,UMSLASHMOD,ROT,EXIT
;Z UD*      ud1 d2 -- ud3      32*16->32 multiply
;   DUP >R UM* DROP  SWAP R> UM* ROT + ;
defw word_link_219
.word_link_220
defb 3
defm "UD*"
defb 0
.UDSTAR
call docolon
        defw DUP,TOR,UMSTAR,DROP
        defw SWOP,RFROM,UMSTAR,ROT,PLUS,EXIT
;C HOLD  char --        add char to output string
;   -1 HP +!  HP @ C! ;
defw word_link_220
.word_link_221
defb 4
defm "HOLD"
defb holdn-holdf
.HOLD
.holdf  ld hl,(usr_hp)
	dec hl
	ld (hl),c
	ld (usr_hp),hl
	pop bc
.holdn
jp next_code
;C <#    --             begin numeric conversion
;   PAD HP ! ;          (initialize Hold Pointer)
defw word_link_221
.word_link_222
defb 2
defm "<#"
defb lessnn-lessnf
.LESSNUM
.lessnf ld hl,usr_pad
	ld (usr_hp),hl
.lessnn
jp next_code
;Z >DIGIT   n -- c      convert to 0..9A..Z
;   [ HEX ] DUP 9 > 7 AND + 30 + ;
defb 0
.TODIGIT
	ld a,c
	cp 10
	jr c,todig1
	add a,7
.todig1 add a,$30
	ld c,a
jp next_code
;C #     ud1 -- ud2     convert 1 digit of output
;   BASE @ UD/MOD ROT >DIGIT HOLD ;
defw word_link_222
.word_link_223
defb 1
defm "#"
defb 0
.NUM
call docolon
        defw BASE,FETCH,UDSLASHMOD,ROT,TODIGIT
        defw HOLD,EXIT
;C #S    ud1 -- ud2     convert remaining digits
;   BEGIN # 2DUP OR 0= UNTIL ;
defw word_link_223
.word_link_224
defb 2
defm "#S"
defb 0
.NUMS
call docolon
.NUMS1  defw NUM,TWODUP,OR,ZEROEQUAL,QBRANCH,NUMS1
        defw EXIT
;C #>    ud1 -- c-addr u    end conv., get string
;   2DROP HP @ PAD OVER - ;
defw word_link_224
.word_link_225
defb 2
defm "#>"
defb numgrn-numgrf
.NUMGREATER
.numgrf pop bc
	ld bc,(usr_hp)
	push bc
	ld hl,usr_pad
	and a
	sbc hl,bc
	ld b,h
	ld c,l
.numgrn
jp next_code
;C SIGN  n --           add minus sign if n<0
;   0< IF 2D HOLD THEN ;
defw word_link_225
.word_link_226
defb 4
defm "SIGN"
defb 0
.SIGN
call docolon
        defw ZEROLESS,QBRANCH,SIGN1,LIT,$2D,HOLD
.SIGN1  defw EXIT
;Z (U.)	u -- c-addr n
;   <# 0 #S #> ;
defb 0
.BRUDOT
call docolon
        defw LESSNUM,ZERO,NUMS,NUMGREATER,EXIT
;C U.    u --           display u unsigned
;   (U.) TYPE SPACE ;
defw word_link_226
.word_link_227
defb 2
defm "U."
defb 0
.UDOT
call docolon
        defw BRUDOT,TYPE,SPACE,EXIT
;Z (.)	n -- c-addr n
;   <# DUP ABS 0 #S ROT SIGN #> ;
defb 0
.BRDOT
call docolon
        defw LESSNUM,DUP,ABS,ZERO,NUMS
        defw ROT,SIGN,NUMGREATER,EXIT
;C .     n --           display n signed
;   (.) TYPE SPACE ;
defw word_link_227
.word_link_228
defb 1
defm "."
defb 0
.DOT
call docolon
	defw BRDOT,TYPE,SPACE,EXIT
;Z (.R)	n1 c-addr n2 --
;   ROT OVER - 0 MAX SPACES TYPE ;
defb 0
.BRDOTR
call docolon
	defw ROT,OVER,MINUS,ZERO,MAX,SPACES,TYPE,EXIT
;X U.R	u n --
;   SWAP (U.) (.R) ;
defw word_link_228
.word_link_229
defb 3
defm "U.R"
defb 0
.UDOTR
call docolon
	defw SWOP,BRUDOT,BRDOTR,EXIT
;X .R	n1 n2 --
;   SWAP (.) (.R) ;
defw word_link_229
.word_link_230
defb 2
defm ".R"
defb 0
.DOTR
call docolon
	defw SWOP,BRDOT,BRDOTR,EXIT
;C DECIMAL  --      set number base to decimal
;   10 BASE ! ;
defw word_link_230
.word_link_231
defb 7
defm "DECIMAL"
defb decimn-decimf
.DECIMAL
.decimf ld (iy+usr_base),10
	ld (iy+usr_base+1),0
.decimn
jp next_code
;X HEX     --       set number base to hex
;   16 BASE ! ;
defw word_link_231
.word_link_232
defb 3
defm "HEX"
defb hexn-hexf
.HEX
.hexf   ld (iy+usr_base),16
	ld (iy+usr_base+1),0
.hexn
jp next_code
; DICTIONARY MANAGEMENT =========================
;C HERE    -- addr      returns dictionary ptr
;   DP @ ;
defw word_link_232
.word_link_233
defb 4
defm "HERE"
defb heren-heref
.HERE
.heref  push bc
	ld hl,(usr_curds)
	ld c,(hl)
	inc hl
	ld b,(hl)
.heren
jp next_code
;C ALLOT   n --         allocate n bytes in dict
;   DP +! ;
defw word_link_233
.word_link_234
defb 5
defm "ALLOT"
defb allotn-allotf
.ALLOT
.allotf ld hl,(usr_curds)
	push de
	ld e,(hl)
	inc hl
	ld d,(hl)
	ex de,hl
	add hl,bc
	ex de,hl
	ld (hl),d
	dec hl
	ld (hl),e
	pop de
	pop bc
.allotn
jp next_code
; Note: , and C, are only valid for combined
; Code and Data spaces.
;C ,    x --           append cell to dict
;   HERE ! 1 CELLS ALLOT ;
defw word_link_234
.word_link_235
defb 1
defm $2c
defb comman-commaf
.COMMA
.COMMADEST
.commaf ld hl,(usr_curds)
	push de
	ld e,(hl)
	inc hl
	ld d,(hl)
	ex de,hl
	ld (hl),c
	inc hl
	ld (hl),b
	inc hl
	ex de,hl
	ld (hl),d
	dec hl
	ld (hl),e
	pop de
	pop bc
.comman
jp next_code
;C C,   char --        append char to dict
;   HERE C! 1 CHARS ALLOT ;
defw word_link_235
.word_link_236
defb 2
defm "C"&$2c
defb ccommn-ccommf
.CCOMMA
.ccommf ld hl,(usr_curds)
	push de
	ld e,(hl)
	inc hl
	ld d,(hl)
	ex de,hl
	ld (hl),c
	inc hl
	ex de,hl
	ld (hl),d
	dec hl
	ld (hl),e
	pop de
	pop bc
.ccommn
jp next_code
; WORDLISTS =====================================
;Z NEXTLIST	-- a-addr	next available wid
defb 0
.NEXTLIST
call docon
	defw usr_nextlist
;Z SORDER	-- a-addr	search-order specification
defb 0
.SORDER
call docon
	defw usr_sorder
;X FORTH-WORDLIST	-- wid	wordlist ID for all FORTH words
defw word_link_236
.word_link_237
defb 14
defm "FORTH-WORDLIST"
defb 0
.FORTHWORDLIST
call docon
	defw usr_forth
;X GET-CURRENT		-- wid	get compilation wid
;   CURRENT @ ;
defw word_link_237
.word_link_238
defb 11
defm "GET-CURRENT"
defb getcun-getcuf
.GETCURRENT
.getcuf push bc
	ld bc,(usr_current)
.getcun
jp next_code
;X SET-CURRENT		wid --	set compilation wid
;   CURRENT ! ;
defw word_link_238
.word_link_239
defb 11
defm "SET-CURRENT"
defb setcun-setcuf
.SETCURRENT
.setcuf ld (usr_current),bc
	pop bc
.setcun
jp next_code
;X WORDLIST		-- wid	get new wid
;   NEXTLIST @
;   1 CELLS NEXTLIST +!
;   0 OVER ! ;
defw word_link_239
.word_link_240
defb 8
defm "WORDLIST"
defb 0
.WORDLIST
call docolon
	defw NEXTLIST,FETCH
	defw ONE,CELLS,NEXTLIST,PLUSSTORE
	defw ZERO,OVER,STORE,EXIT
;X DEFINITIONS		--	set current to first in search order
;   SORDER @ IF  SORDER CELL+ @ SET-CURRENT  THEN ;
defw word_link_240
.word_link_241
defb 11
defm "DEFINITIONS"
defb 0
.DEFINITIONS
call docolon
	defw SORDER,FETCH,QBRANCH,defs1
	defw SORDER,CELLPLUS,FETCH,SETCURRENT
.defs1  defw EXIT
;X GET-ORDER		-- widn...wid1 n	get search order
;   SORDER @ DUP IF
;     1 SWAP DO  SORDER I CELLS + @  -1 +LOOP
;     SORDER @
;   THEN ;
defw word_link_241
.word_link_242
defb 9
defm "GET-ORDER"
defb 0
.GETORDER
call docolon
	defw SORDER,FETCH,DUP,QBRANCH,getor2
	defw ONE,SWOP,XDO
.getor1 defw SORDER,II,CELLS,PLUS,FETCH
	defw MINUSONE,XPLUSLOOP,getor1
	defw SORDER,FETCH
.getor2 defw EXIT
;X SET-ORDER		widn...wid1 n --	set search order
;   CASE  -1 OF  FORTH-WORDLIST 1 RECURSE  ENDOF
;          0 OF  0 SORDER !  ENDOF
;   DUP >R
;   8 U> IF  -49 THROW  THEN
;   R@ SORDER ! SORDER
;   R@ FOR  CELL+ SWAP OVER !  STEP  DROP
;   R>
;   ENDCASE ;
defw word_link_242
.word_link_243
defb 9
defm "SET-ORDER"
defb 0
.SETORDER
call docolon
	defw TRUE,QBRANCH,setor1
	defw MINUSONE,OVER,EQUAL,QBRANCH,setor2,DROP
	defw FORTHWORDLIST,ONE,SETORDER
.setor1 defw EXIT
.setor2 defw ZERO,OVER,EQUAL,QBRANCH,setor4,DROP
	defw ZERO,SORDER,STORE
.setor3 defw EXIT
.setor4 defw DUP,TOR
	defw LIT,8,UGREATER,QBRANCH,setor5
	defw LIT,-49,THROW
.setor5 defw RFETCH,SORDER,STORE,SORDER
	defw RFETCH,TOR
.setor6 defw CELLPLUS,SWOP,OVER,STORE,BRSTEP,setor6
	defw DROP,RFROM
	defw DROP
.setor7 defw EXIT
;X ONLY		--	set minimum search order
;   -1 SET-ORDER ;
defw word_link_243
.word_link_244
defb 4
defm "ONLY"
defb 0
.ONLY
call docolon
	defw MINUSONE,SETORDER,EXIT
;X ALSO		--	duplicate first list in search order
;   GET-ORDER OVER SWAP 1+ SET-ORDER ;
defw word_link_244
.word_link_245
defb 4
defm "ALSO"
defb 0
.ALSO
call docolon
	defw GETORDER,OVER,SWOP,ONEPLUS,SETORDER,EXIT
;X PREVIOUS	--	remove first list in search order
;   GET-ORDER ?DUP IF  NIP 1- SET-ORDER  THEN ;
defw word_link_245
.word_link_246
defb 8
defm "PREVIOUS"
defb 0
.PREVIOUS
call docolon
	defw GETORDER,QDUP,QBRANCH,prev1
	defw NIP,ONEMINUS,SETORDER
.prev1  defw EXIT
;X ORDER	--	display search order and compilation wid
;   GET-ORDER ?DUP
;   IF  FOR  CR U.  STEP  THEN
;   GET-CURRENT U. ;
defw word_link_246
.word_link_247
defb 5
defm "ORDER"
defb 0
.ORDER
call docolon
	defw GETORDER,QDUP,QBRANCH,order2
	defw TOR
.order1 defw CRR,UDOT,BRSTEP,order1
.order2	defw GETCURRENT,UDOT,EXIT
;X SEARCH-WORDLIST	caddr u wid -- 0 | xt 1 | xt -1
;   BEGIN  @ ?DUP
;   WHILE  2DUP C@ =			\ -- caddr u nfa flag
;          IF  DUP 1+ 2OVER S= 0=	\ -- caddr u nfa flag
;              IF  NIP NIP DUP NFA>CFA	\ -- nfa xt
;                  SWAP IMMED? 0= 1 OR  \ -- xt 1 | xt -1
;                  EXIT
;              THEN
;          THEN
;          NFA>LFA			\ -- caddr u lfa
;   REPEAT  2DROP FALSE ;
defw word_link_247
.word_link_248
defb 15
defm "SEARCH-WORDLIST"
defb 0
.SEARCHWORDLIST
	push bc
	exx
	pop hl				; HL=wid
	pop bc				; C=u
.swidlp	ld e,(hl)
	inc hl
	ld d,(hl)
	ex de,hl			; HL=nfa
	ld a,h
	or l
	jr z,swid1			; exit if null
	ld a,(hl)
	cp c
	jr nz,swid2			; skip if counts not equal
	pop de
	push de				; de=caddr
	push hl				; save nfa
	ld b,c				; b=count
	inc hl
.swideq	ld a,(de)
	cp (hl)				; check for equal strings
	jr nz,swid3
	inc de
	inc hl
	djnz swideq
	pop de				; discard nfa
	pop de				; discard c-addr
	ld a,(hl)			; A=immed/fast byte
	inc hl
	push hl				; stack xt
	exx
	ld bc,-1			; most words are normal
	rla
	jp nc,next_code
	inc bc
	inc bc				; TOS=1 if immediate
	jp next_code
.swid3	pop hl				; restore nfa
.swid2	dec hl				; nfa>lfa
	dec hl
	jp swidlp
.swid1	exx
	pop bc				; discard caddr
	ld bc,0				; false flag
jp next_code
;Z VOCABULARY	"<spaces>name" --	create new vocabulary
;   NSDS WORDLIST CREATE ,
;   DOES> @ >R
;         GET-ORDER NIP R> SWAP SET-ORDER ;
defw word_link_248
.word_link_249
defb 10
defm "VOCABULARY"
defb 0
.VOCABULARY
call docolon
	defw NSDS,WORDLIST,CREATE,COMMA
        defw XDOES
.dovoc  call dodoes
	defw FETCH,TOR
	defw GETORDER,NIP,RFROM,SWOP,SETORDER,EXIT
;Z FORTH	--	set first list in search order to FORTH-WORDLIST
;   VOCABULARY FORTH  FORTH-WORDLIST ' FORTH >BODY !
defw word_link_249
.word_link_250
defb 5
defm "FORTH"
defb 0
.FORTH
call dovoc
defw $C000 | (ASMPC+2)
	defw usr_forth
; INTERPRETER ===================================
; Note that NFA>LFA, NFA>CFA, IMMED?, and FIND
; are dependent on the structure of the Forth
; header.  This may be common across many CPUs,
; or it may be different.
;C SOURCE   -- adr n    current input buffer
;   'SOURCE 2@ ;        length is at lower adrs
defw word_link_250
.word_link_251
defb 6
defm "SOURCE"
defb 0
.SOURCE
call docolon
        defw TICKSOURCE,TWOFETCH,EXIT
;X /STRING  a u n -- a+n u-n   trim string
;   ROT OVER + ROT ROT - ;
defw word_link_251
.word_link_252
defb 7
defm "/STRING"
defb slstrn-slstrf
.SLASHSTRING
.slstrf pop hl
	and a
	sbc hl,bc	; u-n
	ex (sp),hl
	add hl,bc	; a+n
	ex (sp),hl
	ld b,h
	ld c,l
.slstrn
jp next_code
;X PARSE	char -- c-addr n	parse delimited by char
;   SOURCE >IN @ /STRING
;   2DUP 2>R ROT SCAN
;   DUP IF  CHAR-  THEN
;   2R> ROT - >IN +!
;   TUCK - ;
defw word_link_252
.word_link_253
defb 5
defm "PARSE"
defb 0
.PARSE
	ld a,c			; A=char
	exx
	ld de,(usr_in)		; DE=>IN @
	ld hl,(usr_source)
	and a
	sbc hl,de
	ld b,h
	ld c,l			; BC=len (after /STRING)
	ld hl,(usr_source+2)
	add hl,de		; HL=c-addr (after /STRING)
	ld e,a			; E=char
	push hl
	push bc
	cp $20
	jr nz,parse5		; special case for BLs+control chars follows
.parse4	ld a,b
	or c
	jr z,parse7
	ld a,(hl)
	cp $21
	dec bc
	jr c,parse7		; done scan BLs+control chars
	inc hl
	jp parse4
.parse5	ld a,b
	or c
	jr z,parse7
	ld a,(hl)
	cp e
	dec bc
	jr z,parse7		; done scan matching chars
	inc hl
	jp parse5
.parse7	ex (sp),hl		; TOS=c-addr', HL=n, BC=n'
	and a
	sbc hl,bc
	ld bc,(usr_in)
	add hl,bc
	ld (usr_in),hl
	exx
	pop hl
	pop bc
	push bc			; HL=addr', 2OS=BC=addr
	and a
	sbc hl,bc
	ld b,h
	ld c,l			; TOS=N
jp next_code
;C WORD   char -- c-addr   word delim'd by char, skip leading delimiters
;   DUP  SOURCE >IN @ /STRING   -- c c adr n
;   DUP >R   ROT SKIP           -- c adr' n'
;   OVER >R  ROT SCAN           -- adr" n"
;   DUP IF CHAR- THEN        skip trailing delim.
;   R> R> ROT -   >IN +!        update >IN offset
;   TUCK -                      -- adr' N
;   HERE >counted               --
;   HERE                        -- a
;   BL OVER COUNT + C! ;    append trailing blank
defw word_link_253
.word_link_254
defb 4
defm "WORD"
defb 0
.WORD
    	ld a,c			; A=char
	exx
	ld de,(usr_in)		; DE=>IN @
	ld hl,(usr_source)
	and a
	sbc hl,de
	ld b,h
	ld c,l			; BC=len (after /STRING)
	ld hl,(usr_source+2)
	add hl,de		; HL=c-addr (after /STRING)
	ld e,a			' E=char
	push bc			; save initial length
	cp $20
	jr nz,word3		; special case for BLs+control chars follows
.word2	ld a,b
	or c
	jr z,word1
	ld a,(hl)
	cp $21
	jr nc,word1		; done skip BLs+control chars
	inc hl
	dec bc
	jp word2
.word3	ld a,b
	or c
	jr z,word1
	ld a,(hl)
	cp e
	jr nz,word1		; done skip matching chars
	inc hl
	dec bc
	jp word3
.word1	push hl			; save address of word start
	ld a,e
	cp $20
	jr nz,word5		; special case for BLs+control chars follows
.word4	ld a,b
	or c
	jr z,word6
	ld a,(hl)
	cp $21
	dec bc
	jr c,word6		; done scan BLs+control chars
	inc hl
	jp word4
.word5	ld a,b
	or c
	jr z,word6
	ld a,(hl)
	cp e
	dec bc
	jr z,word6		; done scan matching chars
	inc hl
	jp word5
.word6	pop de			; HL=addr", BC=n", DE=addr'
	ex (sp),hl		; HL=n
	and a
	sbc hl,bc		; HL=n-n"
	ld bc,(usr_in)
	add hl,bc
	ld (usr_in),hl		; update >IN
	pop hl
	and a
	sbc hl,de		; HL=addr"-addr'=N; DE=addr'
	ld a,l			; A=N
	ld hl,(usr_curds)
	push de
	ld e,(hl)
	inc hl
	ld d,(hl)		; DE=HERE
	pop hl			; HL=addr'
	ld (de),a		; store count
	push de			; save HERE
	inc de
	and a
	jr z,word7		; skip CMOVE if no count
	ld c,a
	ld b,0
	ldir			; copy string to HERE
.word7	ld a,$20
	ld (de),a		; append a BL
	exx
	pop bc			; TOS=address of string
jp next_code
;Z NFA>CFA   nfa -- cfa    name adr -> code field
;   COUNT 7F AND + 1+ ;       mask off 'smudge' bit
defb 0
.NFATOCFA
	ld a,(bc)
	inc bc
	and $7F
	add a,c
	ld c,a
	jr nc,nfacf1
	inc b
.nfacf1 inc bc
jp next_code
;C FIND   c-addr -- c-addr 0   if not found
;C                  xt  1      if immediate
;C                  xt -1      if "normal"
;   FALSE SORDER @ ?DUP		\ -- caddr 0 flag
;   IF  0 DO  OVER COUNT	\ -- caddr 0 caddr+1 u
;	      SORDER I 1+ CELLS + @	\ -- caddr 0 caddr+1 u wid
;	      SEARCH-WORDLIST	\ -- caddr 0; 0 | xt 1 | xt -1
;	      ?DUP IF  2SWAP 2DROP UNLOOP EXIT  THEN  \ xt 1 | xt -1
;	  LOOP
;   THEN ;			\ -- caddr 0
defw word_link_254
.word_link_255
defb 4
defm "FIND"
defb 0
.FIND
call docolon
	defw FIND1
.find1	ld hl,usr_sorder	; start of ORDER
	ld a,(hl)		; max 8 wordlists in order, so only need 1 byte!
.findlp	and a
	jr z,find2		; end if no more wordlists
	dec a
	push af			; save wordlist details
	inc hl
	inc hl
	push hl
	push bc			; save c-addr
	ld a,(bc)
	inc bc
	push bc			; stack c-addr'
	ld c,a
	ld b,0
	push bc			; stack u
	ld c,(hl)
	inc hl
	ld b,(hl)		; TOS=wid
	ld de,find3
	jp SEARCHWORDLIST
.find3	defw find3+2
	ld a,c
	and a
	jr nz,find4		; move on if found
	pop bc			; restore c-addr & wordlist details
	pop hl
	pop af
	jr findlp
.find2	push bc			; not found, so leave c-addr 0
	ld bc,0
	jp EXIT
.find4	pop hl			; hold xt
	pop af			; discard c-addr & wordlist details
	pop af
	pop af
	push hl			; restack xt
	jp EXIT			; leave xt 1 | xt -1 from SEARCH-WORDLIST
;C LITERAL  x --        append numeric literal
;   STATE C@ IF ,LIT THEN ; IMMEDIATE
; This tests STATE so that it can also be used
; interpretively.  (ANSI doesn't require this.)
defw word_link_255
.word_link_256
defb 7
defm "LITERAL"
defb 128+0
.LITERAL
	ld a,(usr_state)
	and a
	jp z,next_code			; do nothing if interpreting
	; continue straight into ,LIT
; NOTE: ,LIT must be headerless code and follow on directly from LITERAL!!
;Z ,LIT		x --	compile numeric literal into colon definition
;   FAST?
;   IF  $01C5		; push bc / ld bc,
;   ELSE  ['] LIT
;   THEN  , , ;
defb 0
.COMMALIT
	ld a,(usr_fastcomp)
	push bc
	exx
	ld bc,LIT
	and a
	jr z,comlt1
	ld bc,$01c5
.comlt1	ld hl,(usr_curds)		; HL=address of DP
	ld e,(hl)
	inc hl
	ld d,(hl)
	ex de,hl			; DE=address of DP+1, HL=DP
	ld (hl),c
	inc hl
	ld (hl),b			; first comma
	inc hl
	pop bc
	ld (hl),c
	inc hl
	ld (hl),b			; second comma
	inc hl
	ex de,hl
	ld (hl),d			; store the new DP
	dec hl
	ld (hl),e
	exx
	pop bc				; get new TOS
jp next_code
;C >NUMBER  ud adr u -- ud' adr' u'
;C                      convert string to number
;   BEGIN
;   DUP WHILE
;       OVER C@ DIGIT?
;       0= IF EXIT THEN
;       >R 2SWAP BASE @ UD*
;       R> M+ 2SWAP
;       1 /STRING
;   REPEAT ;
defw word_link_256
.word_link_257
defb 7
defm ">NUMBER"
defb 0
.TONUMBER
	ld a,(iy+usr_base)
	and a
	jp z,next_code		; do nothing in base 0
	pop hl			; HL=addr, BC=u
	exx
	pop de
	pop hl			; D'E'H'L'=ud
	exx
.tonum2	ld a,b
	or c
	jr z,tonum1
	ld a,(hl)
	sub '0'
	jr c,tonum1
	cp 10
	jr c,okdig
	sub 7
	cp 10
	jr c,tonum1
.okdig	exx
	ld c,a
	ld a,(iy+usr_base)	; assumes base<256 (acceptable)
	dec a
	cp c
	exx
	jr c,tonum1
	exx
	push bc			; save C=digit to add in
	cp 9
	jr z,decnum		; go to quick decimal *+
	cp 15
	jr z,hexnum		; go to quick hex *+
	ex de,hl
	push de
	ex (sp),iy
	ld b,h
	ld c,l			; HLIY=BCDE=ud, A=base-1
.tonum3	add iy,de
	adc hl,bc
	dec a
	jr nz,tonum3		; HLIY=ud*base
	ex de,hl
	ex (sp),iy
	pop hl			; DEHL=ud*base
	jr addin
.hexnum add hl,hl
	ex de,hl
	adc hl,hl
	ex de,hl		; DEHL=ud*2
	add hl,hl
	ex de,hl
	adc hl,hl
	ex de,hl		; DEHL=ud*4
	add hl,hl
	ex de,hl
	adc hl,hl
	ex de,hl		; DEHL=ud*8
	add hl,hl
	ex de,hl
	adc hl,hl
	ex de,hl		; DEHL=ud*16
	jr addin
.decnum	add hl,hl
	ex de,hl
	adc hl,hl
	ex de,hl		; DEHL=ud*2
	push hl
	ex (sp),iy
	ld b,d
	ld c,e			; BCIY=DEHL=ud*2
	add hl,hl
	ex de,hl
	adc hl,hl
	ex de,hl		; DEHL=ud*4
	add hl,hl
	ex de,hl
	adc hl,hl		; HLDE=ud*8
	add iy,de
	adc hl,bc		; HLIY=ud*10
	ex de,hl
	ex (sp),iy
	pop hl			; DEHL=ud*10
.addin	pop bc
	ld b,0
	add hl,bc
	ex de,hl
	ld c,0
	adc hl,bc
	ex de,hl		; DEHL=ud*BASE+digit
	exx
	inc hl			; 1 /STRING
	dec bc
	jr tonum2
.tonum1	exx
	push hl
	push de			; restack ud
	exx
	push hl			; restack address
jp next_code
;Z INTERPRET    i*x -- j*x
;Z                      interpret given buffer
; This is a common factor of EVALUATE and QUIT.
; ref. dpANS-6, 3.4 The Forth Text Interpreter
;   0 >IN !
;   BEGIN
;   BL WORD DUP C@ WHILE        -- textadr
;       FIND                    -- a 0/1/-1
;       ?DUP IF                 -- xt 1/-1
;           1+ STATE C@ 0= OR    immed or interp?
;           IF EXECUTE ELSE ,XT THEN
;       ELSE                    -- textadr
;           ?NUMBER
;           IF POSTPONE LITERAL     converted ok
;           ELSE -13 THROW	undefined word exception
;           THEN
;       THEN
;   REPEAT DROP ;
defb 0
.INTERPRET
call docolon
        defw INTER1
.INTER1	ld hl,0
	ld (usr_in),hl
.INTLOP	push bc
	ld c,$20
	ld de,INTER2
	jp WORD
.INTER2 defw INTER2+2
	ld a,(bc)
	and a
	jr z,INTER3		; go to exit if null string
	ld de,INTER4
	jp FIND
.INTER4	defw INTER4+2
	ld a,c
	pop bc			; BC=xt or c-addr
	and a
	jr z,INTER5		; not found, so try to find number
	ld de,INTER8		; set IP to loop address
	jp p,EXECUTE		; immediate, so execute and loop back
	ld a,(usr_state)
	and a
	jp nz,COMMAXT		; compile and loop back if compiling
	jp EXECUTE		; execute and loop back if interpreting
; This section used to be a separate word called ?NUMBER
.INTER5
	ld hl,0
	push hl
	push hl			; stack D0
	ld h,b
	ld l,c
	ld c,(hl)
	ld b,0
	inc hl			; HL=c-addr, BC=count
	ld a,c
	and a
	scf
	jr z,qnum2		; skip this bit if no length
	ld a,(hl)
	cp '+'
	scf
	jr z,qnplus
	cp '-'
	scf
	jr nz,qnum2
	and a			; Fc=0 for negative
.qnplus	inc hl			; skip +/- sign
	dec bc
.qnum2	ex af,af'		; Fc'=sign; won't be corrupted by NEXT/>NUMBER
	push hl			; stack c-addr
	ld de,QNUM3
	jp TONUMBER
.qnum3	defw QNUM3+2
	ld a,b
	or c
	pop bc
	pop bc
	pop bc			; TOS=number
	jr nz,INTER7		; error if string not exhausted
	ex af,af'
	jr c,qnum4
	ld a,b
	cpl			; negate
	ld b,a
	ld a,c
	cpl
	ld c,a
	inc bc
.qnum4	ld de,INTER8
	jp LITERAL		; leave on stack/compile and loop back
.INTER7	ld bc,-13
	jp THROW
.INTER3	pop bc
	jp EXIT
.INTER8	defw INTLOP
;Z NEST-INPUT	xt caddr u id blk --
;   SAVE-INPUT DUP
;   BEGIN  ROT >R 1- ?DUP 0= UNTIL >R	; save current input specification
;   BLK !  'SOURCE-ID !  'SOURCE 2!	; set BLK, SOURCE-ID and SOURCE
;   CATCH				; interpret single/multiple
;   R> DUP
;   BEGIN  R> ROT ROT 1- ?DUP 0=  UNTIL
;   RESTORE-INPUT			; restore old input specification
;   IF  -4094 THROW  THEN		; exception -4094 if unable to
;   THROW ;				; reTHROW any interpretation exception
defb 0
.NESTINPUT
call docolon
	defw SAVEINPUT,DUP
.ninpt2	defw ROT,TOR,ONEMINUS,QDUP,ZEROEQUAL,QBRANCH,ninpt2,TOR
	defw BLK,STORE,TICKSOURCEID,STORE,TICKSOURCE,TWOSTORE
	defw CATCH
	defw RFROM,DUP
.ninpt3	defw RFROM,ROT,ROT,ONEMINUS,QDUP,ZEROEQUAL,QBRANCH,ninpt3
	defw RESTOREINPUT
	defw QBRANCH,ninpt1
	defw LIT,-4094,THROW
.ninpt1 defw THROW,EXIT
;C EVALUATE  i*x c-addr u -- j*x  interprt string
;   ['] INTERPRET  ROT ROT -1 0  NEST-INPUT ;
defw word_link_257
.word_link_258
defb 8
defm "EVALUATE"
defb 0
.EVALUATE
call docolon
        defw LIT,INTERPRET,ROT,ROT,MINUSONE,ZERO
	defw NESTINPUT,EXIT
;Z INTERPRETK		--	interpret from keyboard
;   CR 0 BLK !  0 'SOURCE-ID !
;   REFILL DROP			\ always TRUE with keyboard source
;   INTERPRET ;
defb 0
.INTERPRETK
call docolon
	defw CRR,ZERO,BLK,STORE
	defw ZERO,TICKSOURCEID,STORE
	defw REFILL,DROP,INTERPRET,EXIT
;C QUIT     --    R: i*x --    outer interpreter
;   R0 RP!  0 STATE ! 0 usr_fastcomp C!
;   BEGIN  ['] INTERPRETK CATCH ?DUP
;          IF  CASE  -1 OF  ENDOF
;                    -2 OF  ABORT"S 2@ TYPE  ENDOF
;                    DUP ." Exception # " .
;	       ENDCASE
;              REVEAL 0 STATE ! 0 usr_fastcomp C! FORTH
;          ELSE  STATE C@ 0= IF  ."  ok"  THEN
;          THEN
;   AGAIN ;
defw word_link_258
.word_link_259
defb 4
defm "QUIT"
defb 0
.QUIT
call docolon
        defw R0,RPSTORE
.QUIT2	defw ZERO,STATE,STORE
	defw ZERO,LIT,usr_fastcomp,CSTORE
.QUIT1  defw LIT,INTERPRETK,CATCH,QDUP
        defw QBRANCH,QUIT11
	defw TRUE,QBRANCH,QUIT5
	defw MINUSONE,OVER,EQUAL,QBRANCH,QUIT6,DROP
.QUIT5  defw BRANCH,QUIT8
.QUIT6  defw LIT,-2,OVER,EQUAL,QBRANCH,QUIT10,DROP
        defw ABORTQS,TWOFETCH,TYPE
.QUIT9  defw BRANCH,QUIT8
.QUIT10 defw DUP,XSQUOTE
	defm 12&"Exception # "
        defw TYPE,DOT
	defw DROP
.QUIT8  defw REVEAL,FORTH,BRANCH,QUIT2
.QUIT11 defw STATE,CFETCH,ZEROEQUAL,QBRANCH,QUIT1
	defw XSQUOTE
        defm 3&" ok"
        defw TYPE
.QUIT7  defw BRANCH,QUIT1         ; eternal loop
;Z HANDLER    -- addr
defb 0
.HANDLER
    	push bc
	push iy
	pop hl
	ld bc,usr_handler
	add hl,bc
	ld b,h
	ld c,l
jp next_code
;X CATCH     i*x xt -- j*x 0 | i*x n
;   SP@ >R  LP @ >R  HANDLER @ >R
;   RP@ HANDLER !
;   EXECUTE
;   R> HANDLER !  2R> 2DROP
;   0 ;   
defw word_link_259
.word_link_260
defb 5
defm "CATCH"
defb 0
.CATCH
call docolon
	defw SPFETCH,TOR,LP,FETCH,TOR,HANDLER,FETCH,TOR
	defw RPFETCH,HANDLER,STORE
	defw EXECUTE
	defw RFROM,HANDLER,STORE,TWORFROM,TWODROP
	defw ZERO,EXIT
;X THROW     k*x n -- k*x | i*x n
;   ?DUP IF  HANDLER @ RP!  R> HANDLER !
;	     R> LP !
;	     R> SWAP >R
;	     SP! DROP R>
;        THEN ;
defw word_link_260
.word_link_261
defb 5
defm "THROW"
defb 0
.THROW
call docolon
	defw QDUP,QBRANCH,THROW2
	defw HANDLER,FETCH,RPSTORE,RFROM,HANDLER,STORE
	defw RFROM,LP,STORE
	defw RFROM,SWOP,TOR
	defw SPSTORE,DROP,RFROM
.THROW2	defw EXIT
;C ABORT    i*x --   R: j*x --   As per EXCEPTION EXT
;   -1 THROW ;
defw word_link_261
.word_link_262
defb 5
defm "ABORT"
defb 0
.ABORT
call docolon
        defw MINUSONE,THROW	; THROW never returns
;Z ABORT"S    -- addr
defw word_link_262
.word_link_263
defb 7
defm "ABORT"&$22&"S"
defb abrtqn-abrtqf
.ABORTQS
.abrtqf	push bc
	push iy
	pop hl
	ld bc,usr_abortq
	add hl,bc
	ld b,h
	ld c,l
.abrtqn
jp next_code
;Z ?ABORT   f c-addr u --      abort & print msg
;   ABORT"S 2! IF  -2 THROW  THEN ;
defb 0
.QABORT
call docolon
	defw ABORTQS,TWOSTORE
	defw QBRANCH,QABO2
	defw LIT,-2,THROW
.QABO2  defw EXIT
;C ABORT"  i*x 0  -- i*x   R: j*x -- j*x  x1=0
;C         i*x x1 --       R: j*x --      x1<>0
;   POSTPONE S" POSTPONE ?ABORT ; IMMEDIATE
defw word_link_263
.word_link_264
defb 6
defm "ABORT"&$22
defb 128+0
.ABORTQUOTE
call docolon
        defw SQUOTE
        defw LIT,QABORT,COMMAXT
        defw EXIT
;C '    -- xt           find word in dictionary
;   BL WORD FIND
;   0= IF  -13 THROW  THEN ;
defw word_link_264
.word_link_265
defb 1
defm "'"
defb 0
.TICK
call docolon
	defw BL,WORD,FIND,ZEROEQUAL
	defw QBRANCH,tick2,LIT,-13,THROW
.tick2	defw EXIT
;C CHAR   -- char           parse ASCII character
;   BL WORD 1+ C@ ;
defw word_link_265
.word_link_266
defb 4
defm "CHAR"
defb 0
.CHAR
call docolon
        defw BL,WORD,ONEPLUS,CFETCH,EXIT
;C [CHAR]   --          compile character literal
;   CHAR  ,LIT ; IMMEDIATE
defw word_link_266
.word_link_267
defb 6
defm "[CHAR]"
defb 128+0
.BRACCHAR
call docolon
        defw CHAR,COMMALIT,EXIT
; COMPILER ======================================
;Z NS	--		set code/namespace to current dataspace
;   CURDS @ CURNS ! ;	
defw word_link_267
.word_link_268
defb 2
defm "NS"
defb nspacn-nspacf
.NS
.nspacf ld hl,(usr_curds)
	ld (usr_curns),hl
.nspacn
jp next_code
;Z NSDS	--		ensure namespace=dataspace
;			exception -4093 thrown if not
defb 0
.NSDS
	exx
	ld hl,(usr_curds)
	ld de,(usr_curns)
	and a
	sbc hl,de
	exx
	jp z,next_code		; okay if namespace=dataspace
	ld bc,-4093
	jp THROW		; exception -4093 if not the same
;X :NONAME	-- xt		create unnamed colon definition
;   NSDS
;   HERE docolon ,CF		get execution token, setup code field
;   1 STATE ! ;
defw word_link_268
.word_link_269
defb 7
defm ":NONAME"
defb 0
.NONAME
call docolon
	defw NSDS,HERE,LIT,docolon,COMMACF
	defw ONE,STATE,STORE,EXIT	
;C CREATE   --      create an empty definition
;   CURDS @ CURNS @ CURDS !    save dataspace, set to namespace
;   GET-CURRENT @ ,		link field
;   HERE GET-CURRENT !		update compilation wordlist link
;   HERE LATEST !               new "latest" link
;   BL WORD C@ 1+ ALLOT         name field
;   0 C,			immediate/fast field
;   docreate ,CF                code field
;   HERE 1 CELLS ALLOT		reserve space for pointer to data field
;   SWAP CURDS !		restore dataspace
;   HERE SWAP !	;		store data field address
defw word_link_269
.word_link_270
defb 6
defm "CREATE"
defb 0
.CREATE
call docolon
	defw CURDS,FETCH,CURNS,FETCH,CURDS,STORE
        defw GETCURRENT,FETCH,COMMA
	defw HERE,GETCURRENT,STORE
        defw HERE,LATEST,STORE
        defw BL,WORD,CFETCH,ONEPLUS,ALLOT
	defw ZERO,CCOMMA
        defw LIT,docreate,COMMACF
	defw HERE,ONE,CELLS,ALLOT
	defw SWOP,CURDS,STORE
	defw HERE,SWOP,STORE,EXIT
;C VARIABLE	--	create a variable
;   CURDS @ RAM			; save current dataspace, change to RAM
;   CREATE 1 CELLS ALLOT
;   CURDS ! ;			; restore dataspace
defw word_link_270
.word_link_271
defb 8
defm "VARIABLE"
defb 0
.VARIABLE
call docolon
	defw CURDS,FETCH,RAM
	defw CREATE,ONE,CELLS,ALLOT
	defw CURDS,STORE,EXIT
;Z (DOES>)  --      run-time action of DOES>
;   R>              adrs of headless DOES> def'n
;   LATEST @ NFA>CFA    code field to fix up
;   !CF ;
defb 0
.XDOES
call docolon
        defw RFROM,LATEST,FETCH,NFATOCFA,STORECF
        defw EXIT
;C DOES>    --      change action of latest def'n
;   COMPILE (DOES>)
;   dodoes ,CF ; IMMEDIATE
defw word_link_271
.word_link_272
defb 5
defm "DOES>"
defb 128+0
.DOES
call docolon
        defw LIT,XDOES,COMMAXT
        defw LIT,dodoes,COMMACF,EXIT
;C RECURSE  --      recurse current definition
;   LATEST @ NFA>CFA ,XT ; IMMEDIATE
defw word_link_272
.word_link_273
defb 7
defm "RECURSE"
defb 128+0
.RECURSE
call docolon
        defw LATEST,FETCH,NFATOCFA,COMMAXT,EXIT
;C [        --      enter interpretive state
;   0 STATE C! ; IMMEDIATE
defw word_link_273
.word_link_274
defb 1
defm "["
defb 128+leftbn-leftbf
.LEFTBRACKET
.leftbf xor a
	ld (usr_state),a
.leftbn
jp next_code
;C ]        --      enter compiling state
;   1 STATE C! ;
defw word_link_274
.word_link_275
defb 1
defm "]"
defb rigtbn-rigtbf
.RIGHTBRACKET
.rigtbf ld a,1
	ld (usr_state),a
.rigtbn
jp next_code
;Z HIDE     --      "hide" latest definition
;   LATEST @ DUP C@ 80 OR SWAP C! ;
defb 0
.HIDE
      ld hl,(usr_latest)
      set 7,(hl)
jp next_code
;Z REVEAL   --      "reveal" latest definition
;   LATEST @ DUP C@ 7F AND SWAP C! ;
defb 0
.REVEAL
      ld hl,(usr_latest)
      res 7,(hl)
jp next_code
;C :        --      begin a colon definition
;   NSDS CREATE HIDE 1 STATE ! !COLON ;
defw word_link_275
.word_link_276
defb 1
defm ":"
defb 0
.COLON
call docolon
        defw NSDS,CREATE,HIDE,ONE,STATE,STORE,STORCOLON
        defw EXIT
;C ;
;  REVEAL
;  FAST? IF  0C3 C,  THEN
;  ['] EXIT ,  0 STATE ! 0 usr_fastcomp C! ;  IMMEDIATE
defw word_link_276
.word_link_277
defb 1
defm ";"
defb 128+0
.SEMICOLON
call docolon
        defw REVEAL,FASTQ
	defw QBRANCH,SEMI2
	defw LIT,$c3,CCOMMA
.SEMI2	defw LIT,EXIT,COMMA
        defw ZERO,STATE,STORE,ZERO,LIT,usr_fastcomp,CSTORE,EXIT
;C [']  --         find word & compile as literal
;   '  ,LIT ; IMMEDIATE
; When encountered in a colon definition, the
; phrase  ['] xxx  will cause   LIT,xxt  to be
; compiled into the colon definition (where
; (where xxt is the execution token of word xxx).
; When the colon definition executes, xxt will
; be put on the stack.  (All xt's are one cell.)
defw word_link_277
.word_link_278
defb 3
defm "[']"
defb 128+0
.BRACTICK
call docolon
	defw TICK,COMMALIT,EXIT
;C POSTPONE  --   postpone compile action of word
;   BL WORD FIND DUP 0= IF  -13 THROW  THEN
;   0< IF   -- xt  non immed: add code to current
;                  def'n to compile xt later.
;       ['] LIT ,XT  ,      add "LIT,xt,COMMAXT"
;       ['] ,XT ,XT         to current definition
;   ELSE  ,XT      immed: compile into cur. def'n
;   THEN ; IMMEDIATE
defw word_link_278
.word_link_279
defb 8
defm "POSTPONE"
defb 128+0
.POSTPONE
call docolon
	defw BL,WORD,FIND,DUP,ZEROEQUAL,QBRANCH,POST3
	defw LIT,-13,THROW
.POST3  defw ZEROLESS,QBRANCH,POST1
        defw LIT,LIT,COMMAXT,COMMA
        defw LIT,COMMAXT
.POST1  defw COMMAXT
.POST2  defw EXIT
; CONTROL STRUCTURES ============================
;C IF       -- adrs    conditional forward branch
;   FAST?
;   IF  compile code: ld a,b; or c; pop bc; jp z,
;   ELSE  ['] qbranch ,BRANCH
;   THEN
;   HERE DUP ,DEST ;
;   IMMEDIATE
defw word_link_279
.word_link_280
defb 2
defm "IF"
defb 128+0
.IF
call docolon
	defw FASTQ
	defw QBRANCH,IF1
	defw LIT,$b178,COMMA,LIT,$cac1,COMMA
	defw BRANCH,IF2
.IF1	defw LIT,QBRANCH,COMMABRANCH
.IF2	defw HERE,DUP,COMMADEST,EXIT
;Z ?IF      -- adrs   non-destructive conditional forward branch
;   FAST?
;   IF  compile code: ld a,b;or c;jp z,
;   ELSE  ['] DUP ,XT  ['] qbranch ,BRANCH
;   THEN
;   HERE DUP ,DEST ; IMMEDIATE
defw word_link_280
.word_link_281
defb 3
defm "?IF"
defb 128+0
.QUERYIF
call docolon
	defw FASTQ
	defw QBRANCH,QIF1
	defw LIT,$b178,COMMA,LIT,$ca,CCOMMA
	defw BRANCH,QIF2
.QIF1	defw LIT,DUP,COMMAXT,LIT,QBRANCH,COMMABRANCH
.QIF2	defw HERE,DUP,COMMADEST,EXIT
;C THEN     adrs --        resolve forward branch
;   HERE SWAP !DEST ; IMMEDIATE
defw word_link_281
.word_link_282
defb 4
defm "THEN"
defb 128+0
.THEN
call docolon
        defw HERE,SWOP,STOREDEST,EXIT
;C ELSE     adrs1 -- adrs2    branch for IF..ELSE
;   FAST?
;   IF  compile code: jp
;   ELSE  ['] branch ,BRANCH
;   THEN
;   HERE DUP ,DEST
;   SWAP  POSTPONE THEN ; IMMEDIATE
defw word_link_282
.word_link_283
defb 4
defm "ELSE"
defb 128+0
.ELSE
call docolon
	defw FASTQ
	defw QBRANCH,ELSE1
	defw LIT,$c3,CCOMMA
	defw BRANCH,ELSE2
.ELSE1	defw LIT,BRANCH,COMMABRANCH
.ELSE2	defw HERE,DUP,COMMADEST
        defw SWOP,THEN,EXIT
;C BEGIN    -- adrs        target for bwd. branch
;   HERE ; IMMEDIATE
defw word_link_283
.word_link_284
defb 5
defm "BEGIN"
defb 128+0
.BEGIN
        jp HERE
;C UNTIL    adrs --   conditional backward branch
;   FAST?
;   IF  compile code: ld a,b; or c; pop bc; jp z,
;   ELSE  ['] qbranch ,BRANCH
;   THEN  ,DEST ; IMMEDIATE
;   conditional backward branch
defw word_link_284
.word_link_285
defb 5
defm "UNTIL"
defb 128+0
.UNTIL
call docolon
	defw FASTQ
	defw QBRANCH,UNTIL1
	defw LIT,$b178,COMMA,LIT,$cac1,COMMA
	defw BRANCH,UNTIL2
.UNTIL1	defw LIT,QBRANCH,COMMABRANCH
.UNTIL2	defw COMMADEST,EXIT
;X AGAIN    adrs --      uncond'l backward branch
;   FAST?
;   IF  compile code: jp
;   ELSE  ['] branch ,BRANCH
;   THEN  ,DEST ; IMMEDIATE
;   unconditional backward branch
defw word_link_285
.word_link_286
defb 5
defm "AGAIN"
defb 128+0
.AGAIN
call docolon
	defw FASTQ
	defw QBRANCH,AGAIN1
	defw LIT,$c3,CCOMMA
	defw BRANCH,AGAIN2
.AGAIN1	defw LIT,BRANCH,COMMABRANCH
.AGAIN2	defw COMMADEST,EXIT
;C WHILE    -- adrs         branch for WHILE loop
;   POSTPONE IF ; IMMEDIATE
defw word_link_286
.word_link_287
defb 5
defm "WHILE"
defb 128+0
.WHILE
        jp IF
;C REPEAT   adrs1 adrs2 --     resolve WHILE loop
;   SWAP POSTPONE AGAIN POSTPONE THEN ; IMMEDIATE
defw word_link_287
.word_link_288
defb 6
defm "REPEAT"
defb 128+0
.REPEAT
call docolon
        defw SWOP,AGAIN,THEN,EXIT
;Z >L   x --   L: -- x        move to leave stack
;   CELL LP +!  LP @ ! ;      (L stack grows up)
defb 0
.TOL
	ld l,(iy+usr_lp)
	ld h,(iy+usr_lp+1)
	ld (hl),c
	inc hl
	ld (hl),b
	inc hl
	ld (iy+usr_lp),l
	ld (iy+usr_lp+1),h
	pop bc
jp next_code
;Z L>   -- x   L: x --      move from leave stack
;   LP @ @  CELL NEGATE LP +! ;
defb 0
.LFROM
	push bc
	ld l,(iy+usr_lp)
	ld h,(iy+usr_lp+1)
	dec hl
	ld b,(hl)
	dec hl
	ld c,(hl)
	ld (iy+usr_lp),l
	ld (iy+usr_lp+1),h
jp next_code
;C DO       -- adrs   L: -- 0
;   ['] xdo ,XT   HERE     target for bwd branch
;   0 >L ; IMMEDIATE           marker for LEAVEs
defw word_link_288
.word_link_289
defb 2
defm "DO"
defb 128+0
.DO
call docolon
        defw LIT,XDO,COMMAXT,HERE
        defw ZERO,TOL,EXIT
;X ?DO      -- addr1  L: -- 0 addr2
;   0 >L			marker for LEAVEs
;   POSTPONE 2DUP POSTPONE =
;   POSTPONE IF POSTPONE 2DROP
;   POSTPONE ELSE >L		store conditional execution on LEAVE stack
;   ['] (do) COMPILE, HERE ; IMMEDIATE
defw word_link_289
.word_link_290
defb 3
defm "?DO"
defb 128+0
.QUESTIONDO
call docolon
	defw ZERO,TOL
	defw LIT,TWODUP,COMMAXT,LIT,EQUAL,COMMAXT
	defw IF,LIT,TWODROP,COMMAXT
	defw ELSE,TOL
	defw LIT,XDO,COMMAXT,HERE,EXIT
;Z ENDLOOP   adrs xt --   L: 0 a1 a2 .. aN --
;   ,BRANCH  ,DEST                backward loop
;   BEGIN L> ?DUP WHILE POSTPONE THEN REPEAT ;
;                                 resolve LEAVEs
; This is a common factor of LOOP and +LOOP.
defb 0
.ENDLOOP
call docolon
        defw COMMABRANCH,COMMADEST
.LOOP1  defw LFROM,QDUP,QBRANCH,LOOP2
        defw THEN,BRANCH,LOOP1
.LOOP2  defw EXIT
;C LOOP    adrs --   L: 0 a1 a2 .. aN --
;   ['] xloop ENDLOOP ;  IMMEDIATE
defw word_link_290
.word_link_291
defb 4
defm "LOOP"
defb 128+0
.LOOP
call docolon
        defw LIT,XLOOP,ENDLOOP,EXIT
;C +LOOP   adrs --   L: 0 a1 a2 .. aN --
;   ['] xplusloop ENDLOOP ;  IMMEDIATE
defw word_link_291
.word_link_292
defb 5
defm "+LOOP"
defb 128+0
.PLUSLOOP
call docolon
        defw LIT,XPLUSLOOP,ENDLOOP,EXIT
;C LEAVE    --    L: -- adrs
;   ['] UNLOOP ,XT
;   ['] branch ,BRANCH   HERE DUP ,DEST  >L
;   ; IMMEDIATE      unconditional forward branch
defw word_link_292
.word_link_293
defb 5
defm "LEAVE"
defb 128+0
.LEAVE
call docolon
        defw LIT,UNLOOP,COMMAXT
        defw LIT,BRANCH,COMMABRANCH
        defw HERE,DUP,COMMADEST,TOL,EXIT
;X CASE   C: -- csys
;   POSTPONE TRUE POSTPONE IF ; IMMEDIATE
defw word_link_293
.word_link_294
defb 4
defm "CASE"
defb 128+0
.CASE
call docolon
	defw LIT,TRUE,COMMAXT
	defw IF,EXIT
;X OF     C: -- ofsys		Runtime: ( x1 x2 -- | x1 )
;   POSTPONE OVER POSTPONE = POSTPONE IF POSTPONE DROP ; IMMEDIATE
defw word_link_294
.word_link_295
defb 2
defm "OF"
defb 128+0
.OF
call docolon
	defw LIT,OVER,COMMAXT
	defw LIT,EQUAL,COMMAXT
	defw IF
	defw LIT,DROP,COMMAXT
	defw EXIT
;X ENDOF  C: csys1 ofsys -- csys2
;   SWAP POSTPONE THEN POSTPONE ELSE ; IMMEDIATE
defw word_link_295
.word_link_296
defb 5
defm "ENDOF"
defb 128+0
.ENDOF
call docolon
        defw SWOP,THEN,ELSE,EXIT
;X ENDCASE  C: csys --		Runtime: ( x -- )
;   POSTPONE DROP POSTPONE THEN ; IMMEDIATE
defw word_link_296
.word_link_297
defb 7
defm "ENDCASE"
defb 128+0
.ENDCASE
call docolon
	defw LIT,DROP,COMMAXT
	defw THEN,EXIT
;Z FOR		C: -- addr	Runtime: ( u --  R: -- u )
;   POSTPONE >R HERE ; IMMEDIATE
defw word_link_297
.word_link_298
defb 3
defm "FOR"
defb 128+0
.FOR
call docolon
	defw LIT,TOR,COMMAXT
	defw HERE,EXIT
;Z (STEP)	( R: uN uN-1..u1 u0 -- )
; This is the inline code version
.brnexts
	ld l,(ix+0)
	ld h,(ix+1)
	dec hl
	ld (ix+0),l
	ld (ix+1),h
	ld a,h
	or l
.bnxtj1	jp nz,0		; this gets patched to the loop address
	inc ix
	inc ix
.brnextn
;Z (STEP)
; This is the standard colon definition version
defb 0
.BRSTEP
	ld l,(ix+0)
	ld h,(ix+1)
	dec hl
	ld a,h
	or l
	jr z,BRNXT1
	ld (ix+0),l
	ld (ix+1),h
	ex de,hl
	ld e,(hl)
	inc hl
	ld d,(hl)		; DE=inline branch value
jp next_code
.BRNXT1 inc ix			; discard loop value
	inc ix
	inc de			; skip inline branch
	inc de
jp next_code
;Z STEP		C: addr --	Runtime: ( R: uN uN-1..u1 u0 -- )
;   FAST?
;   IF  HERE brnextn-brnexts ALLOT
;       brnexts OVER brnextn-brnexts CMOVE
;       bnxtj1+1-brnexts + !
;   ELSE  ['] brstep ,BRANCH ,DEST
;   THEN ; IMMEDIATE
defw word_link_298
.word_link_299
defb 4
defm "STEP"
defb 128+0
.STEP
call docolon
	defw FASTQ
	defw QBRANCH,STEP1
	defw HERE,LIT,brnextn-brnexts,ALLOT
	defw LIT,brnexts,OVER,LIT,brnextn-brnexts,CMOVE
	defw LIT,bnxtj1+1-brnexts,PLUS,STORE
	defw EXIT
.STEP1	defw LIT,BRSTEP,COMMABRANCH,COMMADEST,EXIT
; OTHER OPERATIONS ==============================
;X WITHIN   n1|u1 n2|u2 n3|u3 -- f   n2<=n1<n3?
;  OVER - >R - R> U< ;          per ANS document
defw word_link_299
.word_link_300
defb 6
defm "WITHIN"
defb 0
.WITHIN
call docolon
        defw OVER,MINUS,TOR,MINUS,RFROM,ULESS,EXIT
;C MOVE    addr1 addr2 u --     smart move
;             VERSION FOR 1 ADDRESS UNIT = 1 CHAR
;  >R 2DUP SWAP DUP R@ +     -- ... dst src src+n
;  WITHIN IF  R> CMOVE>        src <= dst < src+n
;       ELSE  R> CMOVE  THEN ;          otherwise
defw word_link_300
.word_link_301
defb 4
defm "MOVE"
defb 0
.MOVE
call docolon
        defw TOR,TWODUP,SWOP,DUP,RFETCH,PLUS
        defw WITHIN,QBRANCH,MOVE1
        defw RFROM,CMOVEUP,EXIT
.MOVE1  defw RFROM,CMOVE
.MOVE2  defw EXIT
;C DEPTH    -- +n        number of items on stack
;   SP@ S0 SWAP - 2/ ;   16-BIT VERSION!
defw word_link_301
.word_link_302
defb 5
defm "DEPTH"
defb 0
.DEPTH
call docolon
        defw SPFETCH,S0,SWOP,MINUS,TWOSLASH,EXIT
;Z ENVVAR i*x n "name" --  Create new environment variable
;   BL WORD DUP C@ 1+ CHARS ALLOT
;   ALIGN E0 DUP @ , ! DUP ,
;   FOR , STEP ;
defw word_link_302
.word_link_303
defb 6
defm "ENVVAR"
defb 0
.ENVVAR
call docolon
	defw BL,WORD,DUP,CFETCH,ONEPLUS,ALLOT
	defw LIT,usr_e0,DUP,FETCH,COMMA,STORE,DUP,COMMA
	defw TOR
.ENVV2  defw COMMA,BRSTEP,ENVV2,EXIT
;C ENVIRONMENT?  c-addr u -- false   system query
;                         -- i*x true
;   E0
;   BEGIN
;     @ DUP >R
;   WHILE
;     2DUP R@ CHAR+ SWAP S=
;     OVER R@ C@ <> OR
;     R> COUNT CHARS + ALIGNED
;     SWAP 0= IF  NIP NIP
;		  CELL+ DUP @ DUP
;		  >R CELLS + R>
;		  FOR  DUP @ SWAP 1 CELLS -  STEP
;		  DROP TRUE EXIT
;	      THEN
;   REPEAT
;   R> DROP 2DROP FALSE ; 
defw word_link_303
.word_link_304
defb 12
defm "ENVIRONMENT?"
defb 0
.ENVIRONMENTQ
call docolon
        defw LIT,usr_e0
.ENVQ2  defw FETCH,DUP,TOR
	defw QBRANCH,ENVQ5
	defw TWODUP,RFETCH,CHARPLUS,SWOP,SEQUAL
	defw OVER,RFETCH,CFETCH,NOTEQUAL,OR
	defw RFROM,COUNT,PLUS
	defw SWOP,ZEROEQUAL
	defw QBRANCH,ENVQ4
	defw NIP,NIP,CELLPLUS,DUP,FETCH,DUP
	defw TOR,CELLS,PLUS,RFROM
	defw TOR
.ENVQ3  defw DUP,FETCH,SWOP,ONE,CELLS,MINUS,BRSTEP,ENVQ3
	defw DROP,TRUE,EXIT
.ENVQ4  defw BRANCH,ENVQ2
.ENVQ5  defw RFROM,DROP,TWODROP,FALSE,EXIT
; STRING WORDS ==================================
;X COMPARE	caddr1 u1 caddr2 u2 -- n	ANS string compare
;   ROT 2DUP UMIN >R
;   2SWAP R> S=
;   DUP IF  NIP  ELSE  SWAP ROT - POLARITY  THEN
;   NIP ;
defw word_link_304
.word_link_305
defb 7
defm "COMPARE"
defb 0
.COMPARE
call docolon
	defw ROT,TWODUP,UMIN,TOR
	defw TWOSWAP,RFROM,SEQUAL
	defw DUP,QBRANCH,compr1
	defw NIP,BRANCH,compr2
.compr1 defw SWOP,ROT,MINUS,POLARITY
.compr2 defw NIP,EXIT
;X SLITERAL	Compile: caddr u --	Run: -- caddr u
;   POSTPONE (S")
;   DUP C,
;   >R HERE R@ CMOVE R> ALLOT ; IMMEDIATE
defw word_link_305
.word_link_306
defb 8
defm "SLITERAL"
defb 128+0
.SLITERAL
call docolon
	defw LIT,XSQUOTE,COMMAXT
	defw DUP,CCOMMA
	defw TOR,HERE,RFETCH,CMOVE,RFROM,ALLOT,EXIT
;X -TRAILING	caddr u1 -- caddr u2	Remove trailing blanks
;   BEGIN  2DUP 1- CHARS + C@ BL =  OVER 0<> AND
;   WHILE  1-  REPEAT ;
defw word_link_306
.word_link_307
defb 9
defm "-TRAILING"
defb 0
.MINUSTRAILING
call docolon
.trail1 defw TWODUP,ONEMINUS,PLUS,CFETCH,BL,EQUAL
	defw OVER,ZERONOTEQUAL,AND
	defw QBRANCH,trail2
	defw ONEMINUS
	defw BRANCH,trail1
.trail2 defw EXIT
; VALUE WORDS ===================================
;X VALUE	x "<spaces>name" --	create value
;   CREATE , DOES> (codefragment)
defw word_link_307
.word_link_308
defb 5
defm "VALUE"
defb 0
.VALUE
call docolon
	defw CREATE,COMMA,XDOES
.dovalue
	pop hl		; pointer to data field
	push bc		; stack old TOS
	ld c,(hl)
	inc hl
	ld h,(hl)
	ld l,c		; HL=address of data
	ld c,(hl)
	inc hl
	ld b,(hl)	; TOS=value
jp next_code
;X TO		x "<spaces>name" --	set a value
;   ' >BODY STATE C@ IF  ,LIT POSTPONE !
;		    ELSE  !  THEN ; IMMEDIATE
defw word_link_308
.word_link_309
defb 2
defm "TO"
defb 128+0
.TO
call docolon
	defw TICK,TOBODY,STATE,CFETCH
	defw QBRANCH,to2
	defw COMMALIT,LIT,STORE,COMMAXT
	defw EXIT
.to2    defw STORE
.to3    defw EXIT
; DEFERRED WORDS ================================
;Z IS		xt "<spaces>name" --	set a deferred word
;   POSTPONE TO ; IMMEDIATE
defw word_link_309
.word_link_310
defb 2
defm "IS"
defb 128+0
.IS
	jp TO
;C EMIT		c --
;   DEFER EMIT
defw word_link_310
.word_link_311
defb 4
defm "EMIT"
defb 0
.EMIT
call dodefer
	defw usr_emit
;C KEY		-- c
;   DEFER KEY
defw word_link_311
.word_link_312
defb 3
defm "KEY"
defb 0
.KEY
call dodefer
	defw usr_key
;C TYPE		c-addr u --
;   DEFER TYPE
defw word_link_312
.word_link_313
defb 4
defm "TYPE"
defb 0
.TYPE
call dodefer
	defw usr_type
;C (ACC_MAIL)	maxlen curlen caddr pos -- maxlen curlen caddr pos  R: x y ret
;   DEFER (ACC_MAIL)
defw word_link_313
.word_link_314
defb 10
defm "(ACC_MAIL)"
defb 0
.BRACCMAIL
call dodefer
	defw usr_braccmail
;C (ACC_EVT)	maxlen curlen caddr pos evt--maxlen curlen caddr pos  R: x y ret
;   DEFER (ACC_EVT)
defw word_link_314
.word_link_315
defb 9
defm "(ACC_EVT)"
defb 0
.BRACCEVT
call dodefer
	defw usr_braccevt
;Z (COLD)	--	cold start
;   DEFER (COLD)
defw word_link_315
.word_link_316
defb 6
defm "(COLD)"
defb 0
.BRCOLD
call dodefer
	defw usr_cold
; UTILITY WORDS AND STARTUP =====================
;X ERASE	caddr u --
;   0 FILL ;
defw word_link_316
.word_link_317
defb 5
defm "ERASE"
defb 0
.ERASE
call docolon
	defw ZERO,FILL,EXIT
;X BLANK	caddr u --
;   BL FILL ;
defw word_link_317
.word_link_318
defb 5
defm "BLANK"
defb 0
.BLANK
call docolon
	defw BL,FILL,EXIT
; WORDS is in CAMELLOW.S for the Z88 version. This is the standard definition.
;X WORDS    --          list all words in dict.
;   SORDER @
;   IF  SORDER CELL+ @
;       BEGIN  @ ?DUP
;       WHILE  DUP COUNT TYPE SPACE
;              NFA>LFA
;       REPEAT
;   THEN ;
;    head WORDS,5,"WORDS",docolon,0,0
;	defw SORDER,FETCH,QBRANCH,WDS2
;	defw SORDER,CELLPLUS,FETCH
;WDS1:	defw FETCH,QDUP
;	defw QBRANCH,WDS2
;	defw DUP,COUNT,TYPE,SPACE
;	defw NFATOLFA
;	defw BRANCH,WDS1
;WDS2:	defw EXIT
;X .S      --           print stack contents
;   SP@ S0 - IF
;       SP@ S0 2 - DO I @ U. -2 +LOOP
;   THEN ;
defw word_link_318
.word_link_319
defb 2
defm ".S"
defb 0
.DOTS
call docolon
        defw SPFETCH,S0,MINUS,QBRANCH,DOTS2
        defw SPFETCH,S0,LIT,2,MINUS,XDO
.DOTS1  defw II,FETCH,UDOT,LIT,-2,XPLUSLOOP,DOTS1
.DOTS2  defw EXIT
;X ?	a-addr --	print cell contents
;   @ . ;
defw word_link_319
.word_link_320
defb 1
defm "?"
defb 0
.QUESTION
call docolon
	defw FETCH,DOT,EXIT
;Z COLD     --      cold start Forth system
;   R0 RP! TERMINAL UP!
;   U0 128 ERASE BLOCKID 23 ERASE EMPTY-BUFFERS erase all user vars (2 lots)
;   UINIT U0 #INIT CMOVE			init user area
;   S0 SP! L0 LP ! 1 #TASKS !
;   (COLD) BYE ;		cold start, exit to operating system if returns
defw word_link_320
.word_link_321
defb 4
defm "COLD"
defb 0
.COLD
	ld ix,usr_rstacktop	; RP for terminal task - must do before docolon
	ld iy,pertask_start	; UP for terminal task
	call docolon
	defw U0,LIT,128,ERASE,BLOCKID,LIT,23,ERASE,EMPTYBUFFERS
        defw UINIT,U0,NINIT,CMOVE
	defw S0,SPSTORE,LIT,usr_rstackbot,LP,STORE,ONE,NUMTASKS,STORE
	defw BRCOLD,BYE
; Z88 CamelForth
; camel.s (mostly core primitives and inner interpreter)
include "camelusr.def"
; INTERPRETER LOGIC =============================
; See also "defining words" at end of this file
;C EXIT     --      exit a colon definition
defw word_link_321
.word_link_322
defb 4
defm "EXIT"
defb 0
.EXIT
        ld e,(ix+0)    ; pop old IP from ret stk
        inc ix
        ld d,(ix+0)
        inc ix
ex de,hl
ld e,(hl)
inc hl
ld d,(hl)
inc hl
ex de,hl
jp (hl)
;Z NOOP		--	do nothing
defw word_link_322
.word_link_323
defb 4
defm "NOOP"
defb 128+0
.NOOP
jp next_code
;Z LIT      -- x    fetch inline literal to stack
; This is the primtive compiled by LITERAL.
defb 0
.LIT
        push bc        ; push old TOS
        ld a,(de)      ; fetch cell at IP to TOS,
        ld c,a         ;        advancing IP
        inc de
        ld a,(de)
        ld b,a
        inc de
ex de,hl
ld e,(hl)
inc hl
ld d,(hl)
inc hl
ex de,hl
jp (hl)
;C EXECUTE   i*x xt -- j*x   execute Forth word
;C                           at 'xt'
defw word_link_323
.word_link_324
defb 7
defm "EXECUTE"
defb 0
.EXECUTE
        ld h,b          ; address of word -> HL
        ld l,c
        pop bc          ; get new TOS
        jp (hl)         ; go do Forth word
; DEFINING WORDS ================================
; ENTER, a.k.a. DOCOLON, entered by CALL ENTER
; to enter a new high-level thread (colon def'n.)
; (internal code fragment, not a Forth word)
; N.B.: DOCOLON must be defined before any
; appearance of 'docolon' in a 'word' macro!
.docolon               ; (alternate name)
.enter  dec ix         ; push old IP on ret stack
        ld (ix+0),d
        dec ix
        ld (ix+0),e
	pop de		; IP=body of colon definition
			; continue on into NEXT
; The heart of FORTH! The NEXT engine
.next_code
        ex de,hl
.nexthl_code
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ex de,hl
        jp (hl)
; The action of all CREATEd words
.docreate  ; -- x
        pop hl     ; parameter field address
        push bc    ; push old TOS
        ld c,(hl)  ; fetch contents of parameter
        inc hl     ;    field -> TOS
        ld b,(hl)
ex de,hl
ld e,(hl)
inc hl
ld d,(hl)
inc hl
ex de,hl
jp (hl)
;Z DEFER	"name" --	define deferred word
;   CREATE ['] NOOP , DOES> (code fragment)
defw word_link_324
.word_link_325
defb 5
defm "DEFER"
defb 0
.DEFER
call docolon
	defw CREATE,LIT,NOOP,COMMA,XDOES
.dodefer        ; i*x -- j*x
	pop hl		; pointer to data field
	push de		; save IP
	ld e,(hl)
	inc hl
	ld h,(hl)
	ld l,e		; HL=address of xt
	ld e,(hl)
	inc hl
	ld d,(hl)	; DE=xt
	ex de,hl
	pop de		; restore IP
	jp (hl)		; execute word
;C CONSTANT 	x --	define constant
;   NSDS CREATE -1 CELLS ALLOT , DOES> (code fragment)
; Constants don't need a pointer in their parameter field, as
; they should always be compiled with DATASPACE=NAMESPACE
defw word_link_325
.word_link_326
defb 8
defm "CONSTANT"
defb 0
.CONSTANT
call docolon
	defw NSDS,CREATE,LIT,-2,ALLOT,COMMA,XDOES
.docon                  ; -- x
	pop hl		; pointer to data field
	push bc		; push old TOS
	ld c,(hl)
	inc hl
	ld b,(hl)	; TOS=constant
ex de,hl
ld e,(hl)
inc hl
ld d,(hl)
inc hl
ex de,hl
jp (hl)
; DODOES, code action of DOES> clause
; entered by       CALL fragment
;                  defw  parameter field
;                       ...
;        fragment: CALL DODOES
;                  high-level thread
; Enters high-level thread with address of
; address parameter field on top of stack.
; (internal code fragment, not a Forth word)
.dodoes ; -- a-addr
        dec ix         ; push old IP on ret stk
        ld (ix+0),d
        dec ix
        ld (ix+0),e
        pop de         ; adrs of new thread -> IP
        pop hl         ; pointer to parameter field
        push bc        ; push old TOS onto stack
        ld c,(hl)      ; pfa -> new TOS
	inc hl
        ld b,(hl)
ex de,hl
ld e,(hl)
inc hl
ld d,(hl)
inc hl
ex de,hl
jp (hl)
; STACK OPERATIONS ==============================
;C DUP      x -- x x      duplicate top of stack
defw word_link_326
.word_link_327
defb 3
defm "DUP"
defb dupn-dupf
.DUP
.dupf   push bc
.dupn
jp next_code
;C ?DUP     x -- 0 | x x    DUP if nonzero
defw word_link_327
.word_link_328
defb 4
defm "?DUP"
defb qdupn-qdupf
.QDUP
.qdupf  ld a,b
        or c
        jr z,qdupn
	push bc
.qdupn
jp next_code
;C DROP     x --          drop top of stack
defw word_link_328
.word_link_329
defb 4
defm "DROP"
defb dropn-dropf
.DROP
.dropf  pop bc
.dropn
jp next_code
;C SWAP     x1 x2 -- x2 x1    swap top two items
defw word_link_329
.word_link_330
defb 4
defm "SWAP"
defb swopn-swopf
.SWOP
.swopf  pop hl
        push bc
        ld b,h
        ld c,l
.swopn
jp next_code
;C OVER    x1 x2 -- x1 x2 x1   per stack diagram
defw word_link_330
.word_link_331
defb 4
defm "OVER"
defb overn-overf
.OVER
.overf  pop hl
        push hl
        push bc
        ld b,h
        ld c,l
.overn
jp next_code
;C ROT    x1 x2 x3 -- x2 x3 x1  per stack diagram
defw word_link_331
.word_link_332
defb 3
defm "ROT"
defb rotn-rotf
.ROT
        ; x3 is in TOS
.rotf   pop hl          ; x2
        ex (sp),hl      ; x2 on stack, x1 in hl
        push bc
        ld b,h
        ld c,l
.rotn
jp next_code
;X NIP    x1 x2 -- x2           per stack diagram
defw word_link_332
.word_link_333
defb 3
defm "NIP"
defb nipn-nipf
.NIP
.nipf   pop hl          ; discard second item
.nipn
jp next_code
;X TUCK   x1 x2 -- x2 x1 x2     per stack diagram
defw word_link_333
.word_link_334
defb 4
defm "TUCK"
defb tuckn-tuckf
.TUCK
.tuckf  pop hl
	push bc		; insert top item
	push hl
.tuckn
jp next_code
;C >R    x --   R: -- x   push to return stack
defw word_link_334
.word_link_335
defb 2
defm ">R"
defb torn-torf
.TOR
.torf   dec ix          ; push TOS onto rtn stk
        ld (ix+0),b
        dec ix
        ld (ix+0),c
.roll2  pop bc          ; pop new TOS
.torn
jp next_code
;X 2>R   x y --  R: -- x y  double push to return stack
defw word_link_335
.word_link_336
defb 3
defm "2>R"
defb twotrn-twotrf
.TWOTOR
.twotrf pop hl
	dec ix
	ld (ix+0),h
	dec ix
	ld (ix+0),l
	dec ix
	ld (ix+0),b
	dec ix
	ld (ix+0),c
	pop bc		; pop new TOS
.twotrn
jp next_code
;C R>    -- x    R: x --   pop from return stack
defw word_link_336
.word_link_337
defb 2
defm "R>"
defb rfromn-rfromf
.RFROM
.rfromf push bc         ; push old TOS
        ld c,(ix+0)     ; pop top rtn stk item
        inc ix          ;       to TOS
        ld b,(ix+0)
        inc ix
.rfromn
jp next_code
;X 2R>   -- x y  R: x y --   double pop from return stack
defw word_link_337
.word_link_338
defb 3
defm "2R>"
defb tworfn-tworff
.TWORFROM
.tworff push bc         ; push old TOS
	ld c,(ix+0)
	inc ix
	ld b,(ix+0)	; top return item to BC=TOS
	inc ix
	ld l,(ix+0)
	inc ix
	ld h,(ix+0)
	inc ix
	push hl		; 2nd return item to 2OS
.tworfn
jp next_code
;C R@    -- x     R: x -- x   fetch from rtn stk
defw word_link_338
.word_link_339
defb 2
defm "R@"
defb rfetcn-rfetcf
.RFETCH
.rfetcf push bc         ; push old TOS
        ld c,(ix+0)     ; fetch top rtn stk item
        ld b,(ix+1)     ;       to TOS
.rfetcn
jp next_code
;X 2R@   -- x y   R: x y -- x y  double fetch from return stack
defw word_link_339
.word_link_340
defb 3
defm "2R@"
defb twrftn-twrftf
.TWORFETCH
.twrftf push bc         ; push old TOS
	ld c,(ix+2)
	ld b,(ix+3)
	push bc
	ld c,(ix+0)
	ld b,(ix+1)
.twrftn
jp next_code
;Z SP@  -- a-addr       get data stack pointer
defb 0
.SPFETCH
	push bc
        ld hl,0
        add hl,sp
        ld b,h
        ld c,l
jp next_code
;Z SP!  a-addr --       set data stack pointer
defb 0
.SPSTORE
	ld h,b
        ld l,c
        ld sp,hl
        pop bc          ; get new TOS
jp next_code
;Z RP@  -- a-addr       get return stack pointer
defb 0
.RPFETCH
	push bc
        push ix
        pop bc
jp next_code
;Z RP!  a-addr --       set return stack pointer
defb 0
.RPSTORE
	push bc
        pop ix
        pop bc
jp next_code
; MEMORY AND I/O OPERATIONS =====================
;C !        x a-addr --   store cell in memory
defw word_link_340
.word_link_341
defb 1
defm "!"
defb storen-storef
.STORE
.STOREDEST
.storef ld h,b          ; address in hl
        ld l,c
        pop bc          ; data in bc
        ld (hl),c
        inc hl
        ld (hl),b
        pop bc          ; pop new TOS
.storen
jp next_code
;C C!      char c-addr --    store char in memory
defw word_link_341
.word_link_342
defb 2
defm "C!"
defb cstorn-cstorf
.CSTORE
.cstorf ld h,b          ; address in hl
        ld l,c
        pop bc          ; data in bc
        ld (hl),c
        pop bc          ; pop new TOS
.cstorn
jp next_code
;C @       a-addr -- x   fetch cell from memory
defw word_link_342
.word_link_343
defb 1
defm "@"
defb fetchn-fetchf
.FETCH
.fetchf ld h,b          ; address in hl
        ld l,c
        ld c,(hl)
        inc hl
        ld b,(hl)
.fetchn
jp next_code
;C C@     c-addr -- char   fetch char from memory
defw word_link_343
.word_link_344
defb 2
defm "C@"
defb cfetcn-cfetcf
.CFETCH
.cfetcf ld a,(bc)
        ld c,a
        ld b,0
.cfetcn
jp next_code
;Z PC!     char c-addr --    output char to port
defw word_link_344
.word_link_345
defb 3
defm "PC!"
defb pcston-pcstof
.PCSTORE
.pcstof pop hl          ; char in L
        out (c),l       ; to port (BC)
        pop bc          ; pop new TOS
.pcston
jp next_code
;Z PC@     c-addr -- char   input char from port
defw word_link_345
.word_link_346
defb 3
defm "PC@"
defb pcfetn-pcfetf
.PCFETCH
.pcfetf in c,(c)        ; read port (BC) to C
        ld b,0
.pcfetn
jp next_code
; ARITHMETIC AND LOGICAL OPERATIONS =============
;C +       n1/u1 n2/u2 -- n3/u3     add n1+n2
defw word_link_346
.word_link_347
defb 1
defm "+"
defb plusn-plusf
.PLUS
.plusf  pop hl
        add hl,bc
        ld b,h
        ld c,l
.plusn
jp next_code
;X M+       d n -- d         add single to double
defw word_link_347
.word_link_348
defb 2
defm "M+"
defb mplusn-mplusf
.MPLUS
.mplusf ex de,hl
        pop de          ; hi cell
        ex (sp),hl      ; lo cell, save IP
        add hl,bc
        ld b,d          ; hi result in BC (TOS)
        ld c,e
        jr nc,mplus1
        inc bc
.mplus1 pop de          ; restore saved IP
        push hl         ; push lo result
.mplusn
jp next_code
;X D+   d1 d2 -- d1+d2          add double numbers
defw word_link_348
.word_link_349
defb 2
defm "D+"
defb dplusn-dplusf
.DPLUS
.dplusf exx
        pop bc          ; BC'=d2lo
        exx
        pop hl          ; HL=d1hi,BC=d2hi
        exx
        pop hl          ; HL'=d1lo
        add hl,bc
        push hl         ; 2OS=d1lo+d2lo
        exx
        adc hl,bc       ; HL=d1hi+d2hi+cy
        ld b,h
        ld c,l
.dplusn
jp next_code
;X D-   d1 d2 -- d1-d2          subtract double numbers
defw word_link_349
.word_link_350
defb 2
defm "D-"
defb dminun-dminuf
.DMINUS
.dminuf exx
        pop bc          ; BC'=d2lo
        exx
        pop hl          ; HL=d1hi,BC=d2hi
        exx
        pop hl          ; HL'=d1lo
        and a
        sbc hl,bc
        push hl         ; 2OS=d1lo-d2lo
        exx
        sbc hl,bc       ; HL=d1hi-d2hi-cy
        ld b,h
        ld c,l
.dminun
jp next_code
;C -      n1/u1 n2/u2 -- n3/u3    subtract n1-n2
defw word_link_350
.word_link_351
defb 1
defm "-"
defb minusn-minusf
.MINUS
.minusf pop hl
        or a
        sbc hl,bc
        ld b,h
        ld c,l
.minusn
jp next_code
;C AND    x1 x2 -- x3            logical AND
defw word_link_351
.word_link_352
defb 3
defm "AND"
defb andn-andf
.AND
.andf   pop hl
        ld a,b
        and h
        ld b,a
        ld a,c
        and l
        ld c,a
.andn
jp next_code
;C OR     x1 x2 -- x3           logical OR
defw word_link_352
.word_link_353
defb 2
defm "OR"
defb orn-orf
.OR
.orf    pop hl
        ld a,b
        or h
        ld b,a
        ld a,c
        or l
        ld c,a
.orn
jp next_code
;C XOR    x1 x2 -- x3            logical XOR
defw word_link_353
.word_link_354
defb 3
defm "XOR"
defb xorn-xorf
.XOR
.xorf   pop hl
        ld a,b
        xor h
        ld b,a
        ld a,c
        xor l
        ld c,a
.xorn
jp next_code
;C INVERT   x1 -- x2            bitwise inversion
defw word_link_354
.word_link_355
defb 6
defm "INVERT"
defb invn-invf
.INVERT
.invf   ld a,b
        cpl
        ld b,a
        ld a,c
        cpl
        ld c,a
.invn
jp next_code
;C NEGATE   x1 -- x2            two's complement
defw word_link_355
.word_link_356
defb 6
defm "NEGATE"
defb negtn-negtf
.NEGATE
.negtf  ld a,b
        cpl
        ld b,a
        ld a,c
        cpl
        ld c,a
        inc bc
.negtn
jp next_code
;Z POLARITY	n -- 1 | 0 | -1		sign of n (1=+ve,-1=-ve,0=zero)
defw word_link_356
.word_link_357
defb 8
defm "POLARITY"
defb polar1-polarf
.POLARITY
.polarf ld a,b
	or c
	jr z,polar1		; leave BC=0 if it is already
	rl b			; set carry if BC -ve
	sbc hl,hl		; HL=0 if BC +ve, or -1 if BC -ve
	ld b,h
	ld a,l
	or 1
	ld c,a			; TOS=1 or -1
.polar1
jp next_code
;C 1+      n1/u1 -- n2/u2       add 1 to TOS
defw word_link_357
.word_link_358
defb 2
defm "1+"
defb onepln-oneplf
.ONEPLUS
.oneplf inc bc
.onepln
jp next_code
;C 1-      n1/u1 -- n2/u2     subtract 1 from TOS
defw word_link_358
.word_link_359
defb 2
defm "1-"
defb onemin-onemif
.ONEMINUS
.onemif dec bc
.onemin
jp next_code
;Z ><      x1 -- x2         swap bytes (not ANSI)
defw word_link_359
.word_link_360
defb 2
defm "><"
defb swapbn-swapbf
.SWAPBYTES
.swapbf ld a,b
        ld b,c
        ld c,a
.swapbn
jp next_code
;Z SPLIT        x -- n1 n2      split word into bytes (n1=low)
defw word_link_360
.word_link_361
defb 5
defm "SPLIT"
defb splitn-splitf
.SPLIT
.splitf ld l,c
        ld h,0
        push hl         ; 2OS=low byte
        ld c,b
        ld b,h          ; TOS=high byte
.splitn
jp next_code
;Z JOIN         n1 n2 -- x      join bytes to form word (n1=low)
defw word_link_361
.word_link_362
defb 4
defm "JOIN"
defb joinn-joinf
.JOIN
.joinf  pop hl
        ld b,c          ; high byte=TOS
        ld c,l          ; low byte=2OS
.joinn
jp next_code
;Z NSPLIT       x n -- x1 x2    split word to n high bits (x2), rest low (x1)
defw word_link_362
.word_link_363
defb 6
defm "NSPLIT"
defb 0
.NSPLIT
        ld a,c          ; A=#bits to go in high part
        pop hl
        ld b,h
        ld c,l
        push de         ; save IP
        ld de,0         ; mask
        push af
        sub 16
        neg             ; A=#bits to go in low part
        and a
        jr z,nsplit2
.nsplit1 scf
        rl e            ; build mask
        rl d
        dec a
        jr nz,nsplit1
.nsplit2 ld a,h
        and d           ; mask low bits
        ld h,a
        ld a,l
        and e
        ld l,a          ; HL=low part (x1)
        pop af
        and a
        jr z,nsplit4
.nsplit3 push af
        ld a,b
        rlca
        rl c            ; rotate bits
        rl b
        ld a,d
        rlca
        rl e            ; rotate mask
        rl d
        pop af
        dec a
        jr nz,nsplit3
.nsplit4 ld a,d
        cpl
        and b           ; mask high bits
        ld b,a
        ld a,e
        cpl
        and c
        ld c,a
        pop de          ; restore IP
        push hl         ; 2OS=low part
jp next_code
;Z NJOIN        x1 x2 n -- x            Join n high bits (x1) with low bits
defw word_link_363
.word_link_364
defb 5
defm "NJOIN"
defb 0
.NJOIN
        ld a,c          ; A=#bits contained in x2
        pop hl          ; HL=x2
        pop bc          ; BC=x1
        push de         ; save IP
        ld de,0         ; mask
        and a
        jr z,njoin2
.njoin1 push af
        ld a,l
        rrca
        rr h
        rr l            ; shift n bits to high part of HL
        scf
        rr d            ; build mask
        rr e
        pop af
        dec a
        jr nz,njoin1
.njoin2 ld a,h
        and d           ; mask high bits
        ld h,a
        ld a,l
        and e
        ld l,a
        ld a,d
        cpl
        and b
        or h            ; combine low bits
        ld b,a
        ld a,e
        cpl
        and c
        or l
        ld c,a
        pop de          ; restore IP
jp next_code
;C 2*      x1 -- x2         arithmetic left shift
defw word_link_364
.word_link_365
defb 2
defm "2*"
defb tstarn-tstarf
.TWOSTAR
.tstarf sla c
        rl b
.tstarn
jp next_code
;C 2/      x1 -- x2        arithmetic right shift
defw word_link_365
.word_link_366
defb 2
defm "2/"
defb tslasn-tslasf
.TWOSLASH
.tslasf sra b
        rr c
.tslasn
jp next_code
;C LSHIFT  x1 u -- x2    logical L shift u places
defw word_link_366
.word_link_367
defb 6
defm "LSHIFT"
defb lshifn-lshiff
.LSHIFT
.lshiff ld b,c        ; b = loop counter
        pop hl        ;   NB: hi 8 bits ignored!
        inc b         ; test for counter=0 case
        jr lsh2
.lsh1   add hl,hl     ; left shift HL, n times
.lsh2   djnz lsh1
        ld b,h        ; result is new TOS
        ld c,l
.lshifn
jp next_code
;C RSHIFT  x1 u -- x2    logical R shift u places
defw word_link_367
.word_link_368
defb 6
defm "RSHIFT"
defb rshifn-rshiff
.RSHIFT
.rshiff ld b,c        ; b = loop counter
        pop hl        ;   NB: hi 8 bits ignored!
        inc b         ; test for counter=0 case
        jr rsh2
.rsh1   srl h         ; right shift HL, n times
        rr l
.rsh2   djnz rsh1
        ld b,h        ; result is new TOS
        ld c,l
.rshifn
jp next_code
;C +!     n/u a-addr --       add cell to memory
defw word_link_368
.word_link_369
defb 2
defm "+!"
defb plstn-plstf
.PLUSSTORE
.plstf  pop hl
        ld a,(bc)       ; low byte
        add a,l
        ld (bc),a
        inc bc
        ld a,(bc)       ; high byte
        adc a,h
        ld (bc),a
        pop bc          ; pop new TOS
.plstn
jp next_code
; COMMON CONSTANT VALUES ========================
;Z 0	-- 0		push 0 onto the stack
defw word_link_369
.word_link_370
defb 1
defm "0"
defb zeron-zerof
.ZERO
.zerof  push bc
.tosfalse
	ld bc,0
.zeron
jp next_code
;Z 1    -- 1		push 1 onto the stack
defw word_link_370
.word_link_371
defb 1
defm "1"
defb onen-onef
.ONE
.onef   push bc
	ld bc,1
.onen
jp next_code
;Z -1	-- -1		push -1 onto the stack
defw word_link_371
.word_link_372
defb 2
defm "-1"
defb monen-monef
.MINUSONE
.monef  push bc
	ld bc,-1
.monen
jp next_code
; COMPARISON OPERATIONS =========================
;C 0=     n/u -- flag    return true if TOS=0
defw word_link_372
.word_link_373
defb 2
defm "0="
defb zeqln-zeqlf
.ZEROEQUAL
.zeqlf  ld a,b
        or c            ; result=0 if bc was 0
        sub 1           ; cy set   if bc was 0
        sbc a,a         ; propagate cy through A
        ld b,a          ; put 0000 or FFFF in TOS
        ld c,a
.zeqln
jp next_code
;C 0<     n -- flag      true if TOS negative
defw word_link_373
.word_link_374
defb 2
defm "0<"
defb zlessn-zlessf
.ZEROLESS
.zlessf sla b           ; sign bit -> cy flag
        sbc a,a         ; propagate cy through A
        ld b,a          ; put 0000 or FFFF in TOS
        ld c,a
.zlessn
jp next_code
;X 0<>	n/u -- flag	return true if TOS<>0
defw word_link_374
.word_link_375
defb 3
defm "0<>"
defb zneqln-zneqlf
.ZERONOTEQUAL
.zneqlf ld a,b
	or c		; A=0 if BC=0
	sub 1		; set carry if BC=0
	sbc a,a		; A=-1 if BC=0, 0 otherwise
	cpl		; A=0 if BC=0, -1 otherwise
	ld b,a		; move to TOS
	ld c,a
.zneqln
jp next_code
;X 0>	n -- flag	true if TOS positive
defw word_link_375
.word_link_376
defb 2
defm "0>"
defb zeroln-zerolf
.ZEROGREATER
.zerolf	bit 7,b		; test sign bit
	jr z,zerol2	; if positive, go to test <>0
	ld bc,0		; if negative, make=0 so next test is false
.zerol2	ld a,b
	or c
	sub 1
	sbc a,a
	cpl
	ld b,a
	ld c,a
.zeroln
jp next_code
;C =      x1 x2 -- flag         test x1=x2
defw word_link_376
.word_link_377
defb 1
defm "="
defb equaln-equalf
.EQUAL
.equalf pop hl
        or a
        sbc hl,bc       ; x1-x2 in HL, SZVC valid
	ld bc,0
        jr nz,equaln	; false if different
        dec bc          ; true if equal
.equaln
jp next_code
;X <>     x1 x2 -- flag    test not eq (not ANSI)
defw word_link_377
.word_link_378
defb 2
defm "<>"
defb nequln-nequlf
.NOTEQUAL
.nequlf pop hl
	or a
	sbc hl,bc
	ld bc,0
	jr z,nequln	; false if equal
	dec bc		; true if not equal
.nequln
jp next_code
;C <      n1 n2 -- flag        test n1<n2, signed
defw word_link_378
.word_link_379
defb 1
defm "<"
defb 0
.LESS
        pop hl
        or a
        sbc hl,bc       ; n1-n2 in HL, SZVC valid
; if result negative & not OV, n1<n2
; neg. & OV => n1 +ve, n2 -ve, rslt -ve, so n1>n2
; if result positive & not OV, n1>=n2
; pos. & OV => n1 -ve, n2 +ve, rslt +ve, so n1<n2
; thus OV reverses the sense of the sign bit
        jp pe,revsense  ; if OV, use rev. sense
        jp p,tosfalse   ;   if +ve, result false
.tostrue ld bc,$ffff   ;   if -ve, result true
jp next_code
.revsense jp m,tosfalse ; OV: if -ve, reslt false
        jr tostrue      ;     if +ve, result true
;C >     n1 n2 -- flag         test n1>n2, signed
defw word_link_379
.word_link_380
defb 1
defm ">"
defb 0
.GREATER
call docolon
        defw SWOP,LESS,EXIT
;C U<    u1 u2 -- flag       test u1<n2, unsigned
defw word_link_380
.word_link_381
defb 2
defm "U<"
defb ulessn-ulessf
.ULESS
.ulessf pop hl
        or a
        sbc hl,bc       ; u1-u2 in HL, SZVC valid
        sbc a,a         ; propagate cy through A
        ld b,a          ; put 0000 or FFFF in TOS
        ld c,a
.ulessn
jp next_code
;X DU<	ud1 ud2 -- flag		test ud1<ud2, unsigned
defw word_link_381
.word_link_382
defb 3
defm "DU<"
defb dulesn-dulesf
.DULESS
.dulesf pop hl
	ex (sp),hl	; HL=low word of ud1, BC=low word of ud2
	and a
	sbc hl,bc	; subtract low word
	pop bc
	pop hl
	sbc hl,bc	; subtract high word with carry
	sbc a,a		; propogate carry through A
	ld b,a		; put 0000 or FFFF in TOS
	ld c,a
.dulesn
jp next_code
;X U>    u1 u2 -- flag     u1>u2 unsgd (not ANSI)
defw word_link_382
.word_link_383
defb 2
defm "U>"
defb ugrtn-ugrtf
.UGREATER
.ugrtf	ld h,b
	ld l,c
	pop bc
	or a
	sbc hl,bc	; u2-u1 in HL, SZVC valid
	sbc a,a		; propagate carry through A
	ld b,a
	ld c,a
.ugrtn
jp next_code
; LOOP AND BRANCH OPERATIONS ====================
;Z branch   --                  branch always
defb 0
.BRANCH
.dobranch ld a,(de)     ; get inline value => IP
        ld l,a
        inc de
        ld a,(de)
        ld h,a
jp nexthl_code
;Z ?branch   x --              branch if TOS zero
defb 0
.QBRANCH
        ld a,b
        or c            ; test old TOS
        pop bc          ; pop new TOS
        jr z,dobranch   ; if old TOS=0, branch
        inc de          ; else skip inline value
        inc de
jp next_code
;Z (do)    n1|u1 n2|u2 --  R: -- sys1 sys2
;Z                          run-time code for DO
; '83 and ANSI standard loops terminate when the
; boundary of limit-1 and limit is crossed, in
; either direction.  This can be conveniently
; implemented by making the limit 8000h, so that
; arithmetic overflow logic can detect crossing.
; I learned this trick from Laxen & Perry F83.
; fudge factor = 8000h-limit, to be added to
; the start value.
defb 0
.XDO
        ex de,hl
        ex (sp),hl   ; IP on stack, limit in HL
        ex de,hl
        ld hl,$8000
        or a
        sbc hl,de    ; 8000-limit in HL
        dec ix       ; push this fudge factor
        ld (ix+0),h  ;    onto return stack
        dec ix       ;    for later use by 'I'
        ld (ix+0),l
        add hl,bc    ; add fudge to start value
        dec ix       ; push adjusted start value
        ld (ix+0),h  ;    onto return stack
        dec ix       ;    as the loop index.
        ld (ix+0),l
        pop de       ; restore the saved IP
        pop bc       ; pop new TOS
jp next_code
;Z (loop)   R: sys1 sys2 --  | sys1 sys2
;Z                        run-time code for LOOP
; Add 1 to the loop index.  If loop terminates,
; clean up the return stack and skip the branch.
; Else take the inline branch.  Note that LOOP
; terminates when index=8000h.
defb 0
.XLOOP
        exx
        ld bc,1
.looptst ld l,(ix+0)  ; get the loop index
        ld h,(ix+1)
        or a
        adc hl,bc    ; increment w/overflow test
        jp pe,loopterm  ; overflow=loop done
        ; continue the loop
        ld (ix+0),l  ; save the updated index
        ld (ix+1),h
        exx
        jr dobranch  ; take the inline branch
.loopterm ; terminate the loop
        ld bc,4      ; discard the loop info
        add ix,bc
        exx
        inc de       ; skip the inline branch
        inc de
jp next_code
;Z (+loop)   n --   R: sys1 sys2 --  | sys1 sys2
;Z                        run-time code for +LOOP
; Add n to the loop index.  If loop terminates,
; clean up the return stack and skip the branch.
; Else take the inline branch.
defb 0
.XPLUSLOOP
        pop hl      ; this will be the new TOS
        push bc
        ld b,h
        ld c,l
        exx
        pop bc      ; old TOS = loop increment
        jr looptst
;C I        -- n   R: sys1 sys2 -- sys1 sys2
;C                  get the innermost loop index
defw word_link_383
.word_link_384
defb 1
defm "I"
defb 0
.II
        push bc     ; push old TOS
        ld l,(ix+0) ; get current loop index
        ld h,(ix+1)
        ld c,(ix+2) ; get fudge factor
        ld b,(ix+3)
        or a
        sbc hl,bc   ; subtract fudge factor,
        ld b,h      ;   returning true index
        ld c,l
jp next_code
;C J        -- n   R: 4*sys -- 4*sys
;C                  get the second loop index
defw word_link_384
.word_link_385
defb 1
defm "J"
defb 0
.JJ
        push bc     ; push old TOS
        ld l,(ix+4) ; get current loop index
        ld h,(ix+5)
        ld c,(ix+6) ; get fudge factor
        ld b,(ix+7)
        or a
        sbc hl,bc   ; subtract fudge factor,
        ld b,h      ;   returning true index
        ld c,l
jp next_code
;C UNLOOP   --   R: sys1 sys2 --  drop loop parms
defw word_link_385
.word_link_386
defb 6
defm "UNLOOP"
defb 0
.UNLOOP
        inc ix
        inc ix
        inc ix
        inc ix
jp next_code
; MULTIPLY AND DIVIDE ===========================
;C UM*     u1 u2 -- ud   unsigned 16x16->32 mult.
defw word_link_386
.word_link_387
defb 3
defm "UM*"
defb 0
.UMSTAR
        push bc
        exx
        pop bc      ; u2 in BC
        pop de      ; u1 in DE
        ld hl,0     ; result will be in HLDE
        ld a,17     ; loop counter
        or a        ; clear cy
.umloop rr h
        rr l
        rr d
        rr e
        jr nc,noadd
        add hl,bc
.noadd  dec a
        jr nz,umloop
        push de     ; lo result
        push hl     ; hi result
        exx
        pop bc      ; put TOS back in BC
jp next_code
;C UM/MOD   ud u1 -- u2 u3   unsigned 32/16->16
defw word_link_387
.word_link_388
defb 6
defm "UM/MOD"
defb 0
.UMSLASHMOD
        push bc
        exx
        pop bc      ; BC = divisor
        pop hl      ; HLDE = dividend
        pop de
        ld a,16     ; loop counter
        sla e
        rl d        ; hi bit DE -> carry
.udloop adc hl,hl   ; rot left w/ carry
        jr nc,udiv3
        ; case 1: 17 bit, cy:HL = 1xxxx
        or a        ; we know we can subtract
        sbc hl,bc
        or a        ; clear cy to indicate sub ok
        jr udiv4
        ; case 2: 16 bit, cy:HL = 0xxxx
.udiv3  sbc hl,bc   ; try the subtract
        jr nc,udiv4 ; if no cy, subtract ok
        add hl,bc   ; else cancel the subtract
        scf         ;   and set cy to indicate
.udiv4  rl e        ; rotate result bit into DE,
        rl d        ; and next bit of DE into cy
        dec a
        jr nz,udloop
        ; now have complemented quotient in DE,
        ; and remainder in HL
        ld a,d
        cpl
        ld b,a
        ld a,e
        cpl
        ld c,a
        push hl     ; push remainder
        push bc
        exx
        pop bc      ; quotient remains in TOS
jp next_code
; BLOCK AND STRING OPERATIONS ===================
;C FILL   c-addr u char --  fill memory with char
defw word_link_388
.word_link_389
defb 4
defm "FILL"
defb filln-fillf
.FILL
.fillf  ld a,c          ; character in a
        exx             ; use alt. register set
        pop bc          ; count in bc
        pop de          ; address in de
        or a            ; clear carry flag
        ld hl,$ffff
        adc hl,bc       ; test for count=0 or 1
        jr nc,filldone  ;   no cy: count=0, skip
        ld (de),a       ; fill first byte
        jr z,filldone   ;   zero, count=1, done
        dec bc          ; else adjust count,
        ld h,d          ;   let hl = start adrs,
        ld l,e
        inc de          ;   let de = start adrs+1
        ldir            ;   copy (hl)->(de)
.filldone exx           ; back to main reg set
        pop bc          ; pop new TOS
.filln
jp next_code
;X CMOVE   c-addr1 c-addr2 u --  move from bottom
; as defined in the ANSI optional String word set
; On byte machines, CMOVE and CMOVE> are logical
; factors of MOVE.  They are easy to implement on
; CPUs which have a block-move instruction.
defw word_link_389
.word_link_390
defb 5
defm "CMOVE"
defb cmoven-cmovef
.CMOVE
.cmovef push bc
        exx
        pop bc      ; count
        pop de      ; destination adrs
        pop hl      ; source adrs
        ld a,b      ; test for count=0
        or c
        jr z,cmovedone
        ldir        ; move from bottom to top
.cmovedone exx
        pop bc      ; pop new TOS
.cmoven
jp next_code
;X CMOVE>  c-addr1 c-addr2 u --  move from top
; as defined in the ANSI optional String word set
defw word_link_390
.word_link_391
defb 6
defm "CMOVE>"
defb cmovun-cmovuf
.CMOVEUP
.cmovuf push bc
        exx
        pop bc      ; count
        pop hl      ; destination adrs
        pop de      ; source adrs
        ld a,b      ; test for count=0
        or c
        jr z,umovedone
        add hl,bc   ; last byte in destination
        dec hl
        ex de,hl
        add hl,bc   ; last byte in source
        dec hl
        lddr        ; move from top to bottom
.umovedone exx
        pop bc      ; pop new TOS
.cmovun
jp next_code
;Z SCAN    c-addr u c -- c-addr' u'
;Z                      find matching char
;  If scanning for BLs, all control characters match too
defw word_link_391
.word_link_392
defb 4
defm "SCAN"
defb 0
.SCAN
        ld a,c      ; scan character
        exx
        pop bc      ; count
        pop hl      ; address
        ld e,a      ; test for count=0
        ld a,b
        or c
        jr z,scandone
        ld a,e
	cp $20		; are we scanning for blanks+control chars?
	jr z,scanbllp
        cpir        ; scan 'til match or count=0
        jr nz,scandone  ; no match, BC & HL ok
        inc bc          ; match!  undo last to
        dec hl          ;   point at match char
.scandone push hl   ; updated address
        push bc     ; updated count
        exx
        pop bc      ; TOS in bc
jp next_code
.scanbllp ld a,$20
	cp (hl)
	jr nc,scandone	; done if character<=20h found
	inc hl
	dec bc
	ld a,b
	or c
	jr nz,scanbllp	; loop back for more chars
	jr scandone
;Z S=    c-addr1 c-addr2 u -- n   string compare
;Z             n<0: s1<s2, n=0: s1=s2, n>0: s1>s2
defw word_link_392
.word_link_393
defb 2
defm "S="
defb 0
.SEQUAL
        push bc
        exx
        pop bc      ; count
        pop hl      ; addr2
        pop de      ; addr1
        ld a,b      ; test for count=0
        or c
        jr z,smatch     ; by definition, match!
.sloop  ld a,(de)
        inc de
        cpi
        jr nz,sdiff     ; char mismatch: exit
        jp pe,sloop     ; count not exhausted
.smatch ; count exhausted & no mismatch found
        exx
        ld bc,0         ; bc=0000  (s1=s2)
        jr snext
.sdiff  ; mismatch!  undo last 'cpi' increment
        dec hl          ; point at mismatch char
        cp (hl)         ; set cy if char1 < char2
        sbc a,a         ; propagate cy thru A
        exx
        ld b,a          ; bc=FFFF if cy (s1<s2)
        or 1            ; bc=0001 if ncy (s1>s2)
        ld c,a
.snext
jp next_code
;X SEARCH	caddr1 u1 caddr2 u2 -- caddr3 u3 flag	substring search
defw word_link_393
.word_link_394
defb 6
defm "SEARCH"
defb 0
.SEARCH
	pop hl		; HL/BC=substring
	ld a,b
	or c
	jr z,search3	; if zero length substring, immediate match
	exx
	pop bc
	pop hl
	push hl
	push bc		; HL'/BC'=main string
.search1 ld a,b
	or c
	jr z,search5	; no match if end of main string
	exx
	ld a,(hl)
	exx
	cpir		; search for first substring char
	jr nz,search5	; no match if not found
	dec hl		; backup to matching char
	inc bc
	push bc
	exx
	ex (sp),hl
	and a
	sbc hl,bc	; test length left against substring length
	pop hl
	exx
	jr c,search5	; no match if not long enough
	push hl
	exx
	ex de,hl
	ex (sp),hl	; save IP, get HL=main string, DE=substring
	push de		; save substring
	push bc
.search2 ld a,(de)
	cp (hl)
	jr nz,search4	; stop trying if char mismatch
	inc de
	inc hl
	dec bc
	ld a,b
	or c
	jr nz,search2	; for rest of substring
	pop de
	pop de
	pop de		; discard substring, restore IP
	pop bc
	pop bc		; discard caddr1/u1
	exx
	push hl		; stack caddr3/u3
	push bc
	exx
.search3 ld bc,-1       ; true flag
	jr search6
.search4 pop bc         ; restore substring
	pop hl
	pop de		; restore IP
	exx
	inc hl		; move past first matching char
	dec bc
	jr search1	; back for another try
.search5 exx
	ld bc,0		; false flag
.search6
jp next_code
;Z >UPPER       c-addr u --     Convert string to uppercase
defw word_link_394
.word_link_395
defb 6
defm ">UPPER"
defb tupprn-tupprf
.TOUPPER
.tupprf pop hl          ; HL=address, BC=count
.tupp0  ld a,b
        or c
        jr z,tupp2      ; end of string reached
        ld a,(hl)
        cp 'a'
        jr c,tupp1
        cp '{'
        jr nc,tupp1
        and 223         ; convert lowercase letters only
        ld (hl),a
.tupp1  inc hl
        dec bc
        jr tupp0
.tupp2  pop bc          ; get new TOS
.tupprn
jp next_code
;Z >LOWER       c-addr u --     Convert string to lowercase
defw word_link_395
.word_link_396
defb 6
defm ">LOWER"
defb tlowrn-tlowrf
.TOLOWER
.tlowrf pop hl          ; HL=address, BC=count
.tlow0  ld a,b
        or c
        jr z,tlow2      ; end of string reached
        ld a,(hl)
        cp 'A'
        jr c,tlow1
        cp '['
        jr nc,tlow1
        or 32           ; convert uppercase letters only
        ld (hl),a
.tlow1  inc hl
        dec bc
        jr tlow0
.tlow2  pop bc
.tlowrn
jp next_code
; Z88 CamelForth
; camelenv.s (environment variables for Z88)
; These are now provided as loadable source, since there is not enough
; space to have them compiled into the 16K ROM.
defc lastword = $C000 | word_link_396
defc lastenv = 0
defc enddict = $C000 | ASMPC
; Z88 CamelForth
; romheader.asm (Application card header)
	defs	$3fc0-ASMPC
.front_dor	defb	0,0,0	; link to parent
	defb	0,0,0	; no help DOR
	defw	cam_dor	; first application DOR
	defb	in_bank
	defb	$13	; ROM front DOR
	defb	8	; length
	defb	'N'
	defb	5
	defm	"APPL"&0
	defb	$ff
; Package call fth_in, for registration of client applications
; (BYE deals with deregistration)
.call_in
	ld	hl,clients
	inc	(hl)		; increment # clients
	ld	a,(seg3)
	pop	hl
	pop	de
	ld	d,a		; change saved seg3 to our bank
	push	de
	and	a
	jp	(hl)
; This is the "entry point" pointed to from the CamelForth DOR ($ffe0)
	defs	$3fe0-ASMPC
.fake_entry
	jp	mainentry	; CamelForth entry point
.appenquiry
	ld	bc,(usr_hole+2)	; BC=HOLE start
	ld	de,(usr_hole)	; DE=HOLE end
	push	hl
	ld	h,d
	ld	l,e
	and	a
	sbc	hl,bc		; Test END=START
	pop	hl
	scf
	ret	z		; exit with Fc=1 if so (don't give any back)
	ccf
	ret			; else, exit with Fc=0
	defs	$3ff8-ASMPC
.eprom_header	defw	$4553	; card ID
	defb	@00000011	; UK country code
	defb	$80	; external application
IF CF_DEBUG
	defb	$02	; size of EPROM (32K)
ELSE
	defb	$01	; size of EPROM (16K)
ENDIF
	defb	0
	defm	"OZ"
