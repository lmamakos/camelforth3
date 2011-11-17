#
# Build Sprinter CamelForth
#

# This script generates an EXE file which can be run directly.

cp ../generic/* .
z80asm -b -nl -ns -nm graphics.asm
z80asm -b -nl -ns -nm -DBUILD_PRJFILE -ocamel.prj options.asm
gforth preprocess.fth
z80asm -b -l -ns -nm -ocamel.exe camel.asm
