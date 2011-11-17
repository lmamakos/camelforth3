#
# Build Z88 CamelForth
#

# This script generates an application bank (camel.63) which can be written
# to an EPROM card using ROMCombiner, or a similar utility.

cp ../generic/* .
z80asm -b -nl -ns -nm -DBUILD_PRJFILE -ocamel.prj options.asm
gforth preprocess.fth
z80asm -b -l -ns -nm -ocamel.63 camel.asm
