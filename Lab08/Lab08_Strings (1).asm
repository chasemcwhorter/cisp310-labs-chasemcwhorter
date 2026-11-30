; =============================================================================
;  CISP 310 - Lab 8: The Byte Stream (String Instructions)     (STUDENT STARTER)
;  File: Lab08_Strings.asm            Rover Telemetry Project, Part 8 of 10
;
;  THE STORY SO FAR: The radio does not deliver neat packets. It delivers a
;  raw BYTE STREAM with static in front, and mission control wants reports
;  built letter by letter. Tonight: the x86 string instructions.
;
;  Author:            Chase McWhorter
;  Date:              November 29, 2026
;
;  ---------------------------------------------------------------------------
;  NOTES 1 - A STRING INSTRUCTION IS ONE TRIP THROUGH A LOOP
;  ---------------------------------------------------------------------------
;  Each one does a tiny job on ONE byte, then moves its pointer(s) by one:
;
;      SCASB   compare AL with the byte at [EDI]        then EDI moves
;      STOSB   store   AL into the byte at [EDI]        then EDI moves ("the pen")
;      MOVSB   copy the byte at [ESI] to [EDI]          then ESI and EDI move
;      CMPSB   compare the byte at [ESI] with [EDI]     then ESI and EDI move
;
;  A REP prefix turns that one trip into a whole loop, counted down in ECX:
;
;      REP      repeat ECX times                            REP MOVSB   = copy
;      REPNE    repeat while NOT equal (ECX times at most)  REPNE SCASB = search
;      REPE     repeat while equal     (ECX times at most)  REPE CMPSB  = compare
;
;  Every trip costs one ECX - including the trip that finds the match.
;
;  ---------------------------------------------------------------------------
;  NOTES 2 - THE SETUP RITUAL (the same four lines before every search)
;  ---------------------------------------------------------------------------
;      mov  edi, <where to look>      ; EDI = the haystack
;      mov  ecx, <how many bytes>     ; ECX = the patience
;      mov  al,  <byte to find>       ; AL  = the needle
;      cld                            ; forward. ALWAYS CLD first.
;
;  WHY CLD: the direction flag is left over from whoever ran last. CLD makes
;  EDI/ESI count UP; STD makes them count DOWN. One byte of code, and you
;  never depend on what somebody else left behind.
;
;  ---------------------------------------------------------------------------
;  NOTES 3 - THE ONE FACT BEHIND TONIGHT'S OFF-BY-ONE
;  ---------------------------------------------------------------------------
;  REPNE SCASB stops one PAST the match: the trip that found the match still
;  moved EDI and still cost one ECX. So:
;
;      bytes examined  = starting ECX - ECX now
;      offset of match = bytes examined - 1      (the match was the LAST one)
;
;  ---------------------------------------------------------------------------
;  HOW THIS LAB USES THE EARLIER ONES (and feeds the last one)
;  ---------------------------------------------------------------------------
;      Labs 2-3  decoded packet 0: id 1, temperature -1.4 C, battery 3934 mV.
;                Tonight those numbers become the text of a report.
;      Lab 3     DIV by 10: the remainder is the last decimal digit -> TODO 3a
;      Lab 5     the stack reverses whatever you push              -> TODO 3a/3b
;      Lab 10    your finished IntToDec is pasted in unchanged. Make it good.
;
;  WORK IN THIS ORDER, and build + run after each step:
;      TODO 1 -> TODO 2 -> TODO 3a and 3b together -> TODO 4a, 4b, 4c, 4d, 4e
;  Each step turns one more FAIL into a PASS or grows the report by one piece.
;  The handout shows exactly what the screen should say after every step.
; =============================================================================

; ---- Assembler setup (given - same in every lab) ---------------------------
;  This is 32-bit code. In Visual Studio the platform box must say x86, not
;  x64. If the first errors you see point at the lines below, that is why.
.686                              ; allow Pentium Pro (32-bit) instructions
.model flat, stdcall              ; one 4 GB address space; procedures clean
                                  ;   up their own arguments (stdcall)
option casemap:none               ; names are case-sensitive, like C
.stack 4096                       ; 4 KB of stack - plenty for IntToDec

includelib kernel32.lib           ; Windows
includelib msvcrt.lib             ; the C runtime: it starts first, calls main
includelib legacy_stdio_definitions.lib   ; where printf lives

printf PROTO C :PTR SBYTE, :VARARG    ; C function: format string, then values

; =====================================================================
;  SELF-CHECK HARNESS  (instructor-provided -- DO NOT EDIT)
;  You will learn how MACROs work in Chapter 6. Until then all you
;  need to know: mCHECK compares one of your results with the expected
;  value and prints PASS or FAIL.  It destroys EAX, ECX, EDX.
; =====================================================================
CheckEq  PROTO C :PTR BYTE, :DWORD, :DWORD
Summary  PROTO C

mCHECK MACRO nameText:REQ, actualMem:REQ, expectedVal:REQ
    LOCAL nm
    .data
nm  BYTE nameText, 0
    .code
    INVOKE CheckEq, ADDR nm, actualMem, expectedVal
ENDM

; =============================================================================
.data
; ---- Radio silence before the transmission (72 zero bytes, given) ----------
;  Only matters for the README experiment: a search that walks BACKWARD off
;  the front of the stream lands here instead of in somebody else's data.
deadAir     BYTE 72 DUP(0)

; ---- The raw downlink: 5 bytes of static, then the 8 packets --------------
;  offset:    0    1    2    3    4
stream      BYTE 7Eh, 00h, 33h, 90h, 41h                      ; static
            BYTE 0A5h, 01h, 13h, 0F2h, 0FFh, 5Eh, 0Fh, 0E9h   ; packet 0 (offset 5)
            BYTE 0A5h, 02h, 21h, 0D7h, 00h,  04h, 10h, 4Dh    ; packet 1
            BYTE 0A5h, 03h, 01h, 7Eh,  01h,  88h, 0Eh, 42h    ; packet 2
            BYTE 0A5h, 04h, 15h, 0B7h, 0FFh, 0EAh, 0Bh, 97h   ; packet 3
            BYTE 0A5h, 05h, 35h, 78h,  00h,  0AEh, 0Bh, 0F0h  ; packet 4
            BYTE 5Ah,  06h, 01h, 00h,  00h,  68h,  10h, 0DCh  ; packet 5
            BYTE 0A5h, 07h, 09h, 0FFh, 00h,  28h,  0Fh, 16h   ; packet 6
            BYTE 0A5h, 08h, 03h, 0C7h, 00h,  10h,  0Eh, 6Bh   ; packet 7
STREAM_LEN  EQU ($ - stream)     ; 5 static + 8 packets x 8 bytes = 69
SYNC_BYTE   EQU 0A5h             ; every good packet starts with this byte

banner      BYTE "GROUND STATION ONLINE", 0      ; 21 characters + the 0

; ---- Report pieces (no terminators - we copy them by COUNT) ----------------
sPKT        BYTE "PKT "          ; 4 bytes
sTEQ        BYTE " T="           ; 3 bytes
sBEQ        BYTE " B="           ; 3 bytes
reportBuf   BYTE 64 DUP(0)
expected    BYTE "PKT 01 T=-1.4C B=3934mV", 0    ; what you should produce

; ---- Packet-0 values (from Labs 2-3, given) --------------------------------
;  Packet 0 carries temperature bytes F2 FF. Lowest address holds the lowest
;  byte, so the word is FFF2h = -14 tenths of a degree = -1.4 C. Battery
;  bytes 5E 0F are 0F5Eh = 3934 mV. Labs 2-3 split them up like this:
pktId       DWORD 1
tempWhole   SDWORD -1            ; the "-1" of -1.4
tempFrac    DWORD 4              ; the  "4" of -1.4
batt0       DWORD 3934

; ---- Your results (0CCCCCCCCh means "not written yet") ---------------------
streamOff   DWORD 0CCCCCCCCh     ; TODO 1: offset of first sync byte  -> 5
bannerLen   DWORD 0CCCCCCCCh     ; TODO 2: StrLen(banner)             -> 21
itoaLen     DWORD 0CCCCCCCCh     ; TODO 3: IntToDec(-14) length       -> 3
itoaOK      DWORD 0CCCCCCCCh     ; TODO 3: buffer says "-14"?         -> 1
reportOK    DWORD 0CCCCCCCCh     ; TODO 4: report matches expected?   -> 1

itoaBuf     BYTE 16 DUP(0)
itoaExp     BYTE "-14"
fmtTitle    BYTE "=== Lab 8: The Byte Stream ===",10,10,0
fmtSync     BYTE "first sync byte at stream offset %u",10,0
fmtBanner   BYTE 'banner: "%s"  (length %u)',10,0
fmtItoa     BYTE 'IntToDec(-14) wrote "%s"  (%u chars)',10,0
fmtReport   BYTE 'report: "%s"',10,10,0

; =============================================================================
.code

; ---------------------------------------------------------------------------
;  StrLen(pStr) -> EAX = length (terminator not counted)
;
;  TODO 2 (4 lines).  THE IDEA: a string's length is "how far away is the 0".
;  That is a search, so it is TODO 1 again with two changes: the needle is 0,
;  and we do not know the buffer size, so ECX starts at the biggest number
;  there is (FFFFFFFFh) and we read the answer out of how far it fell.
;
;  WORKED EXAMPLE - "GROUND STATION ONLINE" is 21 characters plus the 0:
;      the scan examines 22 bytes (21 characters + the terminator it found)
;      ECX = FFFFFFFFh - 22 = FFFFFFE9h
;      NOT ECX = 00000016h = 22      <- NOT turns "FFFFFFFFh minus n" into n
;      DEC ECX = 21                  <- un-count the terminator
;
;  RECIPE:
;      repne scasb              ; scan until AL (0) is found; ECX counts down
;      not  ecx                 ; bytes examined
;      dec  ecx                 ; minus the terminator
;      mov  eax, ecx            ; functions return their answer in EAX
;
;  WHY "USES ecx edi": the scan changes both, and a caller should get its
;  registers back the way it left them. Remember this for TODO 4.
;
;  This is the classic strlen: compilers and C libraries emitted exactly
;  these instructions for years. Today's libraries use faster versions of
;  the same search.
; ---------------------------------------------------------------------------
StrLen PROC USES ecx edi, pStr:PTR BYTE
    mov  edi, pStr                ; EDI = the haystack
    mov  ecx, 0FFFFFFFFh          ; ECX = "search as long as it takes"
    xor  al, al                   ; AL  = the needle: the 0 terminator
    cld                           ; forward
    ; >>> TODO 2 (4 lines): write them between these two markers >>>
    repne scasb
    not ecx ; recover number examined
    dec ecx ; exclude null terminator
    mov eax, ecx
    ; <<< end TODO 2 <<<
    ret
StrLen ENDP

; ---------------------------------------------------------------------------
;  IntToDec(val, pBuf) -> writes val in decimal at pBuf, EAX = chars written
;
;  THE PROBLEM: the number 3934 is one binary value; the screen needs four
;  characters '3' '9' '3' '4'.
;  Lab 3 gave us half the answer: divide by 10 and the REMAINDER is the last
;  digit. But the digits arrive backwards: 4, then 3, then 9, then 3.
;  Lab 5 gave us the other half: the stack hands things back in reverse.
;  So: PUSH every digit as it is born, then POP them into the buffer.
;
;  TRACE for val = -14 (packet 0's raw temperature, in tenths of a degree):
;      given:  write '-', make EAX = 14
;      3a:     14 / 10 -> EAX = 1, EDX = 4 -> push '4'    ECX = 1
;      3a:      1 / 10 -> EAX = 0, EDX = 1 -> push '1'    ECX = 2, EAX = 0: stop
;      3b:     pop '1' -> buffer "-1"
;      3b:     pop '4' -> buffer "-14"
;      given:  EAX = 3 characters written
;
;  The sign handling and both loop frames are given. You write the two loop
;  bodies. WRITE 3a AND 3b BEFORE YOU RUN: 3a pushes, 3b pops, and a procedure
;  that returns with digits still on the stack hands its caller garbage.
; ---------------------------------------------------------------------------
IntToDec PROC USES ebx ecx edx edi esi, val:SDWORD, pBuf:PTR BYTE
    ; ---- given: set up the pen and deal with the sign ---------------------
    mov  edi, pBuf                ; EDI = the pen (where the next char goes)
    mov  esi, edi                 ; ESI = where the pen started (for the count)
    mov  eax, val                 ; EAX = the number we are converting
    test eax, eax                 ; set the sign flag from EAX (changes nothing)
    jns  id_pos                   ; not negative? skip the sign code
    mov  BYTE PTR [edi], '-'      ; negative: write the sign ...
    inc  edi                      ;   ... move the pen past it ...
    neg  eax                      ;   ... and work with the positive value
id_pos:
    xor  ecx, ecx                 ; ECX = number of digits pushed so far (0)
    mov  ebx, 10                  ; EBX = the divisor (DIV cannot take a constant)

    ; ---- loop 1: peel digits off the right-hand end, push each one ---------
id_push:
    ; -------------------------------------------------------------------
    ;  TODO 3a (5 lines): peel one digit and push it.
    ;      xor  edx, edx            ; DIV divides EDX:EAX, so EDX must be 0.
    ;                               ;   (it still holds the LAST digit!)
    ;      div  ebx                 ; EAX = what is left, EDX = last digit
    ;      add  edx, '0'            ; digit 4 -> character '4' (34h)
    ;      push edx                 ; park it (PUSH always moves 4 bytes)
    ;      inc  ecx                 ; one more digit waiting on the stack
    ; -------------------------------------------------------------------
    ; >>> TODO 3a (5 lines): write them between these two markers >>>
    xor edx, edx ; clear high half before division
    div ebx
    add edx, '0' ; convert digit to ASCII
    push edx
    inc ecx
    ; <<< end TODO 3a <<<
    test eax, eax                 ; anything left to divide? (given)
    jnz  id_push                  ; yes: go peel the next digit

    ; ---- loop 2: pop the digits back, writing each one with the pen --------
id_pop:
    test ecx, ecx                 ; any digits still on the stack? (given)
    jz   id_done                  ; no: finished
    ; -------------------------------------------------------------------
    ;  TODO 3b (3 lines): pop the digits back out, most significant first.
    ;      pop  edx                 ; last one pushed = first digit of the number
    ;      mov  BYTE PTR [edi], dl  ; DL, not EDX: a character is ONE byte
    ;      inc  edi                 ; move the pen
    ; -------------------------------------------------------------------
    ; >>> TODO 3b (3 lines): write them between these two markers >>>
    pop edx
    mov BYTE PTR [edi], dl ; store one character
    inc edi
    ; <<< end TODO 3b <<<
    dec  ecx                      ; one fewer digit waiting (given)
    jmp  id_pop

    ; ---- given: return how many characters were written ------------------
id_done:
    mov  eax, edi                 ; where the pen ended ...
    sub  eax, esi                 ;   ... minus where it started = chars written
                                  ;   (the '-' counts too)
    ret                           ; USES restores EDI here, so the CALLER's pen
                                  ;   has not moved. EAX tells the caller how
IntToDec ENDP                     ;   far to move it: add edi, eax  (TODO 4)

; =============================================================================
;  main - the C runtime calls this. "PROC C" = C calling convention.
;  USES ebx esi edi: main changes ESI and EDI (string instructions), and the
;  runtime expects them back unchanged, so they are saved and restored for us.
; =============================================================================
main PROC C USES ebx esi edi
    INVOKE printf, ADDR fmtTitle

    ; -------------------------------------------------------------------
    ;  TODO 1 (5 lines): find the first SYNC_BYTE in the raw stream.
    ;  The four setup lines are given (NOTES 2). You write the search and
    ;  turn what ECX has left into an offset (NOTES 3).
    ;
    ;      offset:   0   1   2   3   4   5   6
    ;      byte:    7E  00  33  90  41  A5  01 ...
    ;                                   ^   ^
    ;                               match   EDI stops here: one PAST
    ;
    ;      ECX went 69 -> 63, so 69 - 63 = 6 bytes were examined (offsets 0-5)
    ;      and the match is the last of them: 6 - 1 = offset 5.
    ;
    ;  RECIPE:
    ;      repne scasb              ; search
    ;      mov  eax, STREAM_LEN     ; where ECX started
    ;      sub  eax, ecx            ; bytes examined
    ;      dec  eax                 ; the match was the LAST one examined
    ;      mov  streamOff, eax      ; -> 5
    ; -------------------------------------------------------------------
    mov  edi, OFFSET stream       ; EDI = the haystack
    mov  ecx, STREAM_LEN          ; ECX = the patience (69 bytes)
    mov  al, SYNC_BYTE            ; AL  = the needle (A5h)
    cld                           ; forward
    ; >>> TODO 1 (5 lines): write them between these two markers >>>
    repne scasb ; search forward for sync
    mov eax, STREAM_LEN
    sub eax, ecx ; count examined bytes
    dec eax ; convert count to zero-based offset
    mov streamOff, eax
    ; <<< end TODO 1 <<<
    INVOKE printf, ADDR fmtSync, streamOff        ; show what you found (given)

    ; ---- TODO 2 is StrLen above. This call is given. --------------------
    INVOKE StrLen, ADDR banner    ; pass the ADDRESS of the string
    mov  bannerLen, eax           ; the answer comes back in EAX
    INVOKE printf, ADDR fmtBanner, ADDR banner, bannerLen

    ; ---- TODO 3 is IntToDec above. This probe is given. ------------------
    ;  READ THIS, you do not write it: REPE CMPSB is the mirror of REPNE
    ;  SCASB. It walks two strings side by side WHILE they are equal. If it
    ;  gets through all ECX bytes still equal, ZF = 1 and SETE turns that
    ;  into a 1.
    INVOKE IntToDec, -14, ADDR itoaBuf    ; convert -14 into itoaBuf
    mov  itoaLen, eax             ; EAX = characters written (should be 3)
    INVOKE printf, ADDR fmtItoa, ADDR itoaBuf, itoaLen
    mov  esi, OFFSET itoaBuf      ; ESI = what you wrote
    mov  edi, OFFSET itoaExp      ; EDI = what it should say: "-14"
    mov  ecx, 3                   ; compare 3 bytes
    cld                           ; forward
    repe cmpsb                    ; walk both while equal; ZF = 1 if all matched
    mov  eax, 0                   ; MOV, not XOR: XOR would wipe out ZF
    sete al                       ; AL = 1 if ZF = 1 (equal), else 0
    mov  itoaOK, eax              ; 1 = the buffer really says "-14"

    ; -------------------------------------------------------------------
    ;  TODO 4 (21 lines, in five small pieces): build
    ;
    ;          PKT 01 T=-1.4C B=3934mV
    ;
    ;  with EDI as the pen. Three ways to write, one rule.
    ;      a fixed piece of text  ->  ESI = its address, ECX = its length,
    ;                                 REP MOVSB           (pen moves itself)
    ;      one character          ->  put it in AL, STOSB (pen moves itself)
    ;      a number               ->  INVOKE IntToDec, <number>, edi
    ;                                 add edi, eax        (YOU move the pen)
    ;  THE RULE: never reload EDI. The pen only ever moves forward.
    ;
    ;  WHY the ADD: IntToDec says USES edi, so it hands EDI back unchanged.
    ;  It wrote the digits, but your pen is still sitting on the first one.
    ;  EAX = how many characters it wrote = how far to move.
    ;
    ;  "PKT 01" and the terminator are given. Run after every piece: the
    ;  report line on screen grows by exactly that piece.
    ; -------------------------------------------------------------------
    ; ---- given: "PKT 01" - one example of each way to write ---------------
    lea  edi, reportBuf           ; the pen starts at the top of the page
    mov  esi, OFFSET sPKT         ; text: ESI = address of "PKT " ...
    mov  ecx, 4                   ;   ... ECX = its length ...
    cld                           ;   ... forward ...
    rep  movsb                    ;   ... copy. EDI is now 4 bytes further on.
    mov  al, '0'                  ; one character: put it in AL ...
    stosb                         ;   ... and STOSB writes it and moves the pen
    mov  al, BYTE PTR pktId       ; low byte of the DWORD is the id (1)
    or   al, 30h                  ; 1 -> '1'  (digits 0-9 only: '0' is 30h)
    stosb

    ; ---- TODO 4a (3 lines): copy " T="          report so far: PKT 01 T=
    ;      mov  esi, OFFSET sTEQ
    ;      mov  ecx, 3
    ;      rep  movsb
    ; >>> TODO 4a: write it between these two markers >>>
    mov esi, OFFSET sTEQ
    mov ecx, 3
    rep movsb
    ; <<< end TODO 4a <<<

    ; ---- TODO 4b (2 lines): the whole degrees   report so far: PKT 01 T=-1
    ;      INVOKE IntToDec, tempWhole, edi
    ;      add  edi, eax            ; move the pen past what IntToDec wrote
    ; >>> TODO 4b: write it between these two markers >>>
    INVOKE IntToDec, tempWhole, edi
    add edi, eax ; advance past written characters
    ; <<< end TODO 4b <<<

    ; ---- TODO 4c (7 lines): ".", the tenths digit, "C"
    ;                                             report so far: PKT 01 T=-1.4C
    ;      mov  al, '.'
    ;      stosb
    ;      mov  al, BYTE PTR tempFrac   ; one digit, 0-9 ...
    ;      or   al, 30h                 ; ... so OR 30h makes it a character
    ;      stosb
    ;      mov  al, 'C'
    ;      stosb
    ; >>> TODO 4c: write it between these two markers >>>
    mov al, '.'
    stosb
    mov al, BYTE PTR tempFrac
    or al, 30h
    stosb
    mov al, 'C'
    stosb
    ; <<< end TODO 4c <<<

    ; ---- TODO 4d (5 lines): " B=" and the battery
    ;                                       report so far: PKT 01 T=-1.4C B=3934
    ;      mov  esi, OFFSET sBEQ
    ;      mov  ecx, 3
    ;      rep  movsb
    ;      INVOKE IntToDec, batt0, edi
    ;      add  edi, eax
    ; >>> TODO 4d: write it between these two markers >>>
    mov esi, OFFSET sBEQ
    mov ecx, 3
    rep movsb
    INVOKE IntToDec, batt0, edi
    add edi, eax ; advance past battery digits
    ; <<< end TODO 4d <<<

    ; ---- TODO 4e (4 lines): "mV"        finished: PKT 01 T=-1.4C B=3934mV
    ;      mov  al, 'm'
    ;      stosb
    ;      mov  al, 'V'
    ;      stosb
    ; >>> TODO 4e: write it between these two markers >>>
    mov al, 'm'
    stosb
    mov al, 'V'
    stosb
    ; <<< end TODO 4e <<<

    ; ---- given: finish the string, print it, compare it with `expected` ---
    xor  al, al                   ; AL = 0 ...
    stosb                         ;   ... the terminator, so printf knows where
                                  ;   the report ends
    INVOKE printf, ADDR fmtReport, ADDR reportBuf
    mov  esi, OFFSET reportBuf    ; ESI = what you built
    mov  edi, OFFSET expected     ; EDI = what it should say
    mov  ecx, 24                  ; 23 chars + terminator
    cld                           ; forward
    repe cmpsb                    ; same compare as the IntToDec probe above
    mov  eax, 0                   ; MOV keeps ZF intact
    sete al                       ; 1 if every byte matched
    mov  reportOK, eax

    ; =====================================================================
    ;  SELF-CHECK (do not edit)
    ; =====================================================================
    mCHECK <"streamOff">, streamOff, 5
    mCHECK <"bannerLen">, bannerLen, 21
    mCHECK <"itoaLen">,   itoaLen,   3
    mCHECK <"itoaOK">,    itoaOK,    1
    mCHECK <"reportOK">,  reportOK,  1
    INVOKE Summary

    xor  eax, eax                 ; return 0 to the C runtime: "no error"
    ret
main ENDP

; =====================================================================
;  Self-check implementation (DO NOT EDIT below this line)
; =====================================================================
.data
chkTotal  DWORD 0
chkFail   DWORD 0
fmtPass   BYTE "  PASS   %-22s  got %d (0x%08X)", 10, 0
fmtFail   BYTE "* FAIL   %-22s  got %d (0x%08X), expected %d (0x%08X)", 10, 0
fmtAllOk  BYTE 10, ">>> ALL %d CHECKS PASSED -- lab complete!", 10, 0
fmtBad    BYTE 10, ">>> %d of %d checks failing -- keep going.", 10, 0

.code
CheckEq PROC C pName:PTR BYTE, actualVal:DWORD, expectVal:DWORD
    inc  chkTotal
    mov  eax, actualVal
    cmp  eax, expectVal
    jne  ce_fail
    INVOKE printf, ADDR fmtPass, pName, eax, eax
    ret
ce_fail:
    inc  chkFail
    INVOKE printf, ADDR fmtFail, pName, eax, eax, expectVal, expectVal
    ret
CheckEq ENDP

Summary PROC C
    mov  eax, chkFail
    test eax, eax
    jnz  sm_bad
    INVOKE printf, ADDR fmtAllOk, chkTotal
    ret
sm_bad:
    INVOKE printf, ADDR fmtBad, chkFail, chkTotal
    ret
Summary ENDP

END
