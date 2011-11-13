@echo off
call cfpreprocess
z80asm -b -l -ns -nm -ocamel.ap0 z88camel
