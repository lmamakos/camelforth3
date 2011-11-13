@echo off
set Z80_OZFILES=d:\s\ozdefs\
call cfpreprocess
z80asm -DCF_DEBUG -b -l -ns -nm -ocameldbg.ap0 z88camel
