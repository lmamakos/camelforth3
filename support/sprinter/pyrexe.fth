\ Example application for Sprinter CamelForth

\ First load the ANS Forth standard program
S" pyramid.fth" INCLUDED

\ Add a top-level definition
: PYRAMID
    CINIT                            \ Initialise the console window
    ['] GAME CATCH                   \ Execute the program, catching errors
    ?DUP
    IF  CR ." Exception " . ." has occurred." \ Display unexpected errors
        CR ." Please report to programmer. Press a key to exit."
        KEY DROP
    THEN
    BYE ;                            \ Close down the application

\ Set the application entry from COLD
' PYRAMID IS (COLD)

\ Save the EXE file
S" pyramid.exe" SAVE-EXE

CR .( PYRAMID.EXE created)
