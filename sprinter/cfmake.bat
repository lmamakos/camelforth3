@echo off
z80asm -b -nl -ns -nm graphics
z80asm -b -nl -ns -nm -DBUILD_PRJFILE -ocamel.prj options
call cfpreprocess
z80asm -b -l -ns -nm camel
