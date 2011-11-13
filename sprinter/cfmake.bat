z80asm -b -nl -ns -nm graphics.asm
z80asm -b -nl -ns -nm -DBUILD_PRJFILE -ocamel.prj options.asm
gforth expmacros.fth -e 's" camel.asm" expmacros camel.prj bye'
z80asm -b -l -ns -nm camel.asm
