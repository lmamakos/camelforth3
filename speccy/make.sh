#
# Build ZX Spectrum +3/+3e CamelForth
#

# This script generates a binary file (camel.bin) which can be loaded to
# memory at 25280, after performing a CLEAR 23999. Run CamelForth by
# entering RANDOMIZE USR 25280.

cp ../generic/* .
z80asm -b -nl -ns -nm -DBUILD_PRJFILE -ocamel.prj options.asm
gforth preprocess.fth
z80asm -b -l -ns -nm -ocamel.bin camel.asm

# If you have installed John Elliott's Taptools utilities (see
# http://www.seasip.demon.co.uk/ZX/unix.html) then the following lines
# will automatically generate a camel.zxb file and a camel.tap file.
cp camel.bin camel.zxb
specform -a 25280 camel.zxb
mv camel.zxb.zxb camel.zxb
tapcat -N camel.tap camel.bas camel.zxb

# You can then either:
# 1. Copy camel.bas and camel.zxb to a +3/+3e disk, and load with:
#    LOAD "camel.bas"
# or
# 2. Use the camel.tap file with an emulator (or use it to generate a
#    real cassette tape to load into a Spectrum).

