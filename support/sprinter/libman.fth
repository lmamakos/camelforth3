\ LIBMAN for CamelForth
CR .( Loading LIBMAN...)

\ Ensure HERE=$4000, as that's what the binary was assembled to
S" LIBMAN must be loaded first!" ABORT"S 2!
HERE 16384 <> -2 AND THROW
HERE

\ Load the binary
CR .( Loading LIBMAN.BIN...)
S" libman.bin" R/O OPEN-FILE THROW TUCK
DUP FILE-SIZE THROW DROP DUP ALLOT
SWAP READ-FILE THROW DROP
CLOSE-FILE THROW


