; HOME.COM 0.6 - Zapple-II / CP/M 2.2, Soroc/VT100/ANSI 80x24
; MQTT 3.1.1, QoS 0, clean session, plain TCP, keepalive disabled.
; Build by concatenating this file and dnslib.asm (no END directive).
; HOME.CFG: four ASCII lines: hostname, port, username, password.
; Optional following lines: terminal soroc|vt100|ansi (default soroc).
; Also: include substring / exclude substring.
; ANSI adds colour; VT100 is monochrome. NETCCP needs no special transport.
; Include rules OR-match domain/entity keys; exclusions override includes.
; Case-insensitive; excludes also test the incoming friendly_name.
; With no include rules all keys qualify. Rules do not grant control rights.
; HOME.HID: persistent hidden entity keys (one 128-byte record per key).
; Statestream base_topic=house; attributes enabled. No image subscription.
BDOS    EQU 0005H
MAXENT  EQU 154
MAXMON  EQU 106       ; reserve 48 records for light/switch/Nest/lock
MAXREAD EQU 82        ; reserve another 24 for select/number
RECSIZE EQU 192
KEYSIZE EQU 95        ; 94 characters plus NUL
NAMEOFF EQU 96
STATEOF EQU 160
CUROFF  EQU 176
TARGOFF EQU 184
TABSIZ  EQU 29568     ; 154 * 192
NROWS   EQU 18
MAXRULE EQU 24        ; combined include/exclude rules, 64 bytes each
DENMAX  EQU 2048      ; packed keys rejected by friendly name only
ESCWAIT EQU 128       ; empty console polls, not wall-clock milliseconds
        ORG 0100H
START   LD SP,STKTOP
        XOR A
        LD (HELD),A
        LD (RXLEFT),A
        LD (RXPOS),A
        LD (NENT),A
        LD (NMON),A
        LD (NREAD),A
        LD (NVIEW),A
        LD (SEL),A
        LD (TOPROW),A
        LD (SHOWHID),A
        LD (ONLYCTL),A
        LD (HIDMOD),A
        LD (FULLFLG),A
        LD (PENDKEY),A
        LD (TERMTYP),A
        LD (ESSTATE),A
        LD (ESTIME),A
        LD (BURST),A
        LD (NRULE),A
        LD (NINC),A
        LD HL,DENBUF
        LD (DENEND),HL
        LD HL,TABLE
        LD DE,TABLE+1
        LD BC,TABSIZ-1
        LD (HL),0
        LDIR
        LD HL,SCRCACHE
        LD DE,SCRCACHE+1
        LD BC,1919
        LD (HL),0
        LDIR
        LD A,1
        LD (HDRDIRT),A
        LD DE,BANNER
        CALL PRINT
        CALL LOADCFG
        CALL LOADHID
        LD HL,HOST
        LD (HOSTPTR),HL
        LD IX,IPADDR
        LD B,4
IPLOOP  PUSH BC
        CALL OCTET
        POP BC
        JP C,HOSTDNS
        LD (IX+0),A
        INC IX
        DEC B
        JP Z,IPEND
        LD A,(HL)
        CP '.'
        JP NZ,HOSTDNS
        INC HL
        JP IPLOOP
IPEND   LD A,(HL)
        OR A
        JP Z,HOSTEND
HOSTDNS LD DE,RESMSG
        CALL PRINT
        CALL DNSINIT
        LD HL,(HOSTPTR)
        CALL DNRSLV
        JP C,DNSERR
        EX DE,HL
        LD DE,IPADDR
        LD BC,4
        LDIR
HOSTEND LD HL,CONBODY
        LD DE,TXBODY
        LD BC,12
        LDIR
        LD (TAIL),DE
        LD A,(USER)
        OR A
        JP Z,ANON
        LD A,0C2H
        LD (TXBODY+7),A
        LD HL,USER
        CALL APPZSTR
        LD HL,PASSWD
        CALL APPZSTR
ANON    CALL NETOPEN
        LD A,10H
        CALL SENDPK
        CALL WIPETX
        CALL GETHEAD
        CP 20H
        JP NZ,BADPKT
        LD HL,(REMHI)
        LD A,H
        OR L
        JP NZ,BADPKT
        LD HL,(REMAIN)
        LD DE,2
        OR A
        SBC HL,DE
        JP NZ,BADPKT
        CALL BODYGET
        OR A
        JP NZ,BADPKT
        CALL BODYGET
        OR A
        JP NZ,REFUSED
        LD HL,SUBBODY
        LD DE,TXBODY
        LD BC,SUBEND-SUBBODY
        LDIR
        LD (TAIL),DE
        LD A,82H
        CALL SENDPK
        LD A,1
        LD (DIRTY),A
        LD HL,WAITMSG
        LD (STATUS),HL
        CALL CLS
        CALL REDRAW
; Poll TCP at packet boundaries so keyboard remains responsive when idle.
MAIN    LD A,(BURST)
        CP 32
        JP C,MAINKEY
        XOR A
        LD (BURST),A
        LD A,(DIRTY)
        OR A
        CALL NZ,REDRAW
MAINKEY CALL GETKEY
        OR A
        JP Z,NETPOLL
        CALL KEYACT
        LD A,(DIRTY)
        OR A
        CALL NZ,REDRAW
NETPOLL CALL POLLRX
        JP Z,IDLE
        LD HL,BURST
        INC (HL)
        CALL GETHEAD
        CP 90H
        JP Z,SUBACK
        CP 30H
        JP Z,INPUB
        CP 31H
        JP Z,INPUB
        JP BADPKT
IDLE    XOR A
        LD (BURST),A
        LD A,(DIRTY)
        OR A
        CALL NZ,REDRAW
        JP MAIN
SUBACK  LD HL,(REMHI)
        LD A,H
        OR L
        JP NZ,BADPKT
        LD HL,(REMAIN)
        LD DE,9
        OR A
        SBC HL,DE
        JP NZ,BADPKT
        CALL BODYGET
        OR A
        JP NZ,BADPKT
        CALL BODYGET
        CP 1
        JP NZ,BADPKT
ACKLP   CALL BODYLEN
        JP Z,ACKDONE
        CALL BODYGET
        OR A
        JP NZ,SUBFAIL
        JP ACKLP
ACKDONE LD HL,READYMSG
        CALL SETMSG
        JP MAIN
; Read bounded topic and payload, consuming every byte of oversized packets.
INPUB   CALL BODYGET
        OR A
        JP NZ,DRAIN
        CALL BODYGET
        OR A
        JP Z,DRAIN
        CP 160
        JP NC,DRAIN
        LD (LEFT),A
        LD HL,TOPBUF
        LD (PTR),HL
TOPLP   CALL BODYGET
        LD HL,(PTR)
        LD (HL),A
        INC HL
        LD (PTR),HL
        LD A,(LEFT)
        DEC A
        LD (LEFT),A
        JP NZ,TOPLP
        LD (HL),0
        LD HL,VALBUF
        LD (PTR),HL
        LD A,63
        LD (LEFT),A
VALLP   CALL BODYLEN
        JP Z,VALEND
        CALL BODYGET
        LD HL,(PTR)
        LD (HL),A
        INC HL
        LD (PTR),HL
        LD A,(LEFT)
        DEC A
        LD (LEFT),A
        JP NZ,VALLP
VALEND  LD HL,(PTR)
        LD (HL),0
DRAINV  CALL BODYLEN
        JP Z,PARSETOP
        CALL BODYGET
        JP DRAINV
DRAIN   CALL BODYLEN
        JP Z,MAIN
        CALL BODYGET
        JP DRAIN
; Topic = house/domain/entity/attribute. Identity = domain/entity.
PARSETOP LD HL,TOPBUF
        LD DE,HPREFIX
        CALL PREFIX
        JP NZ,MAIN
        LD (KEYPTR),HL
        CALL SLASH
        JP C,MAIN
        INC HL
        CALL SLASH
        JP C,MAIN
        LD (HL),0
        PUSH HL
        LD DE,(KEYPTR)
        OR A
        SBC HL,DE
        LD A,H
        OR A
        JP NZ,KEYLONG
        LD A,L
        CP KEYSIZE
        JP NC,KEYLONG
        POP HL
        INC HL
        LD (ATTR),HL
        LD DE,ASTATE
        CALL STREQ
        LD A,STATEOF
        LD B,16
        JP Z,FIELDOK
        LD HL,(ATTR)
        LD DE,ANAME
        CALL STREQ
        LD A,NAMEOFF
        LD B,64
        JP Z,FIELDOK
        LD HL,(ATTR)
        LD DE,ACURR
        CALL STREQ
        LD A,CUROFF
        LD B,8
        JP Z,FIELDOK
        LD HL,(ATTR)
        LD DE,ABRIGHT
        CALL STREQ
        LD A,CUROFF
        LD B,8
        JP Z,FIELDOK
        LD HL,(ATTR)
        LD DE,AMODES
        CALL STREQ
        LD A,1
        LD B,0
        JP Z,FIELDOK
        LD HL,(ATTR)
        LD DE,ATARG
        CALL STREQ
        JP NZ,MAIN
        LD HL,(KEYPTR)
        LD DE,WEPREF
        CALL PREFIX
        LD A,CUROFF
        LD B,8
        JP Z,FIELDOK
        LD A,TARGOFF
FIELDOK LD (FIELD),A
        LD A,B
        LD (FLEN),A
        CALL RULEKEY
        JP C,MAIN
        CALL DENYLOOK
        JP Z,MAIN
        LD A,(FIELD)
        CP NAMEOFF
        JP NZ,ADMIT
        CALL RULENAME
        JP NC,ADMIT
        ; A state may have arrived before this friendly name. Remove
        ; its record, and remember the rejected key for later packets.
        CALL DENYADD
        CALL DROPKEY
        JP MAIN
ADMIT   CALL FINDREC
        JP C,MAIN
        LD (REC),HL
        BIT 0,(HL)
        JP NZ,SEEN
        SET 0,(HL)
        LD A,1
        LD (DIRTY),A
SEEN    LD A,(FIELD)
        CP 1
        JP Z,MODES
        LD HL,(ATTR)
        LD DE,ABRIGHT
        CALL STREQ
        JP NZ,FIELDST
        LD HL,VALBUF
        CALL BYTEVAL
        JP C,FIELDST
        CALL DIMFLAG
FIELDST LD HL,(REC)
        LD A,(FIELD)
        LD E,A
        LD D,0
        ADD HL,DE
        EX DE,HL
        LD HL,VALBUF
        LD A,(FIELD)
        CP NAMEOFF
        JP NZ,FILLC
        LD A,(HL)
        CP 34
        JP NZ,FILLC
        INC HL
FILLC   LD A,(FLEN)
        LD B,A
        DEC B
        XOR A
        LD (CHANGED),A
FILLP   LD A,(HL)
        OR A
        JP Z,FILLZ
        LD C,A
        LD A,(FIELD)
        CP NAMEOFF
        LD A,C
        JP NZ,FILLCH
        CP 34
        JP Z,FILLZ
FILLCH  INC HL
        CP 32
        JP C,FILLDOT
        CP 127
        JP NC,FILLDOT
        CP '$'
        JP NZ,FILLWR
FILLDOT LD A,'.'
FILLWR  CALL STORECH
        DJNZ FILLP
        JP FILLEND
FILLZ   XOR A
FILLZLP CALL STORECH
        XOR A
        DJNZ FILLZLP
FILLEND XOR A
        CALL STORECH
        LD A,(CHANGED)
        OR A
        JP Z,MAIN
        LD A,1
        LD (DIRTY),A
        JP MAIN
; Brightness capability persists even when a light is off and reports null.
MODES   LD HL,VALBUF
        LD DE,MBRIGHT
        CALL MATCHSTR
        JP Z,MODEYES
        LD DE,MCOLT
        CALL MATCHSTR
        JP Z,MODEYES
        LD DE,MRGB
        CALL MATCHSTR
        JP Z,MODEYES
        LD DE,MHS
        CALL MATCHSTR
        JP Z,MODEYES
        LD DE,MXY
        CALL MATCHSTR
        JP Z,MODEYES
        LD DE,MWHITE
        CALL MATCHSTR
        JP NZ,MAIN
MODEYES CALL DIMFLAG
        JP MAIN
DIMFLAG LD HL,(REC)
        BIT 2,(HL)
        RET NZ
        SET 2,(HL)
        LD A,1
        LD (DIRTY),A
        RET
KEYLONG POP HL
        JP MAIN
STORECH LD C,A
        LD A,(DE)
        CP C
        JP Z,STCHOK
        LD A,1
        LD (CHANGED),A
        LD A,C
        LD (DE),A
STCHOK  INC DE
        RET
; String helpers. PREFIX returns Z on prefix match, HL advanced.
PREFIX  LD A,(DE)
        OR A
        RET Z
        CP (HL)
        RET NZ
        INC DE
        INC HL
        JP PREFIX
STREQ   LD A,(DE)
        CP (HL)
        RET NZ
        OR A
        RET Z
        INC DE
        INC HL
        JP STREQ
SLASH   LD A,(HL)
        OR A
        JP Z,NOSLASH
        CP '/'
        RET Z
        INC HL
        JP SLASH
NOSLASH SCF
        RET
; Record layout (192 bytes): flags, key[95], name[64], state[16],
; current temp/brightness[8], target temp[8]. Flags: 0 seen, 1 hidden, 2 dimmable.
; FINDREC uses KEYPTR, returns HL record, carry if table full.
FINDREC CALL LOOKREC
        RET NC
        LD HL,NENT
        LD A,(HL)
        JP NEWREC
; Find without allocating. Carry set if absent, clear if present.
LOOKREC XOR A
        LD (SCAN),A
FINDLP  LD A,(SCAN)
        LD HL,NENT
        CP (HL)
        JP Z,NOTREC
        CALL RECBASE
        PUSH HL
        INC HL
        LD DE,(KEYPTR)
        CALL STREQ
        POP HL
        RET Z
        LD A,(SCAN)
        INC A
        LD (SCAN),A
        JP FINDLP
NOTREC  SCF
        RET
NEWREC  CP MAXENT
        JP NC,TABFULL
        PUSH HL             ; NENT pointer
        LD HL,(KEYPTR)
        CALL KINDKEY        ; priority for original controls
        POP HL
        OR A
        JP Z,READALOC
        CP 4               ; select/number share secondary quota
        JP C,ALLOC
        JP MONALLOC
READALOC LD A,(NREAD)
        CP MAXREAD
        JP NC,MONFULL
        LD A,(NMON)
        CP MAXMON
        JP NC,MONFULL
        LD A,(NREAD)
        INC A
        LD (NREAD),A
MONALLOC LD A,(NMON)
        CP MAXMON
        JP NC,MONFULL
        INC A
        LD (NMON),A
ALLOC   LD A,(HL)           ; index of the new record
        INC (HL)
        CALL RECBASE
        PUSH HL
        INC HL
        EX DE,HL
        LD HL,(KEYPTR)
        CALL COPYZ
        POP HL
        OR A
        RET
; Delete an excluded entity, compacting with the last record. Reclaim
; its monitor quota as well as its slot. Existing view is rebuilt on redraw.
DROPKEY CALL LOOKREC
        RET C
        PUSH HL
        CALL KIND
        OR A
        JP Z,DROPREAD
        CP 4
        JP C,DROPC
        JP DROPMON
DROPREAD LD HL,NREAD
        DEC (HL)
DROPMON LD HL,NMON
        DEC (HL)
DROPC   LD HL,NENT
        DEC (HL)
        LD A,(HL)
        CALL RECBASE
        LD (DROPEND),HL
        POP DE
        PUSH HL
        OR A
        SBC HL,DE
        POP HL
        JP Z,DROPCLR
        LD BC,RECSIZE
        LDIR
DROPCLR LD HL,(DROPEND)
        LD D,H
        LD E,L
        INC DE
        LD BC,RECSIZE-1
        LD (HL),0
        LDIR
        LD A,1
        LD (DIRTY),A
        ; Keys can arrive while the screen's cached view is still in use.
        ; Rebuild immediately so keyboard selection never sees a stale index.
        CALL BUILDV
        RET
; FULLFLG: 0 = no omissions, 1 = monitor quota, 2 = total limit.
MONFULL LD A,(FULLFLG)
        OR A
        JP NZ,TABEND
        LD A,1
        JP SETFULL
TABFULL LD A,(FULLFLG)
        CP 2
        JP Z,TABEND
        LD A,2
SETFULL LD (FULLFLG),A
        LD A,1
        LD (DIRTY),A
TABEND  SCF
        RET
RECBASE LD L,A
        LD H,0
        LD D,H
        LD E,L
        ADD HL,HL
        ADD HL,DE          ; index * 3
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL          ; index * 192
        LD DE,TABLE
        ADD HL,DE
        RET
COPYZ   LD A,(HL)
        LD (DE),A
        OR A
        RET Z
        INC HL
        INC DE
        JP COPYZ
; A=1 light/switch, 2 Nest, 3 lock, 4 select, 5 number, 0 read-only.
KIND    PUSH HL
        INC HL
        CALL KINDKEY
        POP HL
        RET
; Same classification for a bare entity key, preserving HL.
KINDKEY PUSH HL
        LD DE,LPREF
        CALL PREFIX
        POP HL
        JP Z,KLIGHT
        PUSH HL
        LD DE,SPREF
        CALL PREFIX
        POP HL
        JP Z,KLIGHT
        PUSH HL
        LD DE,LKPREF
        CALL PREFIX
        POP HL
        JP Z,KLOCK
        PUSH HL
        LD DE,SELPREF
        CALL PREFIX
        POP HL
        JP Z,KSELECT
        PUSH HL
        LD DE,NUMPREF
        CALL PREFIX
        POP HL
        JP Z,KNUMBER
        PUSH HL
        LD DE,NESTKEY
        CALL STREQ
        POP HL
        LD A,2
        RET Z
        XOR A
        RET
KLIGHT  LD A,1
        RET
KLOCK   LD A,3
        RET
KSELECT LD A,4
        RET
KNUMBER LD A,5
        RET
; Build visible-index list; hidden entries loaded before discovery are
; not displayed until seen. Ordering is first seen / stored order.
BUILDV  XOR A
        LD (NVIEW),A
        LD (SCAN),A
BVLP    LD A,(SCAN)
        LD HL,NENT
        CP (HL)
        JP Z,BVDONE
        CALL RECBASE
        BIT 0,(HL)
        JP Z,BVNEXT
        BIT 1,(HL)
        JP Z,BVSHOW
        LD A,(SHOWHID)
        OR A
        JP Z,BVNEXT
BVSHOW  LD A,(ONLYCTL)
        OR A
        JP Z,BVADD
        CALL KIND
        OR A
        JP Z,BVNEXT
BVADD   LD A,(NVIEW)
        LD E,A
        LD D,0
        LD HL,VIEWIDX
        ADD HL,DE
        LD A,(SCAN)
        LD (HL),A
        LD HL,NVIEW
        INC (HL)
BVNEXT  LD HL,SCAN
        INC (HL)
        JP BVLP
BVDONE  LD A,(NVIEW)
        OR A
        JP Z,BVEMPTY
        LD B,A
        LD A,(SEL)
        CP B
        JP C,BVTOP
        LD A,B
        DEC A
        LD (SEL),A
BVTOP   LD B,A
        LD A,(TOPROW)
        CP B
        JP C,BVBOT
        LD A,B
        LD (TOPROW),A
        RET
BVBOT   LD C,A
        LD A,B
        SUB C
        CP NROWS
        RET C
        LD A,B
        SUB NROWS-1
        LD (TOPROW),A
        RET
BVEMPTY XOR A
        LD (SEL),A
        LD (TOPROW),A
        RET
; Selected record pointer or carry if no selection.
SELECT  LD A,(NVIEW)
        OR A
        JP Z,NOSEL
        LD A,(SEL)
        JP VIEWREC
NOSEL   SCF
        RET
VIEWREC LD E,A
        LD D,0
        LD HL,VIEWIDX
        ADD HL,DE
        LD A,(HL)
        CALL RECBASE
        OR A
        RET
; UI draws bounded, printable 79-column lines with no screen scrolling.
REDRAW  CALL BUILDV
        XOR A
        LD (DIRTY),A
        LD A,(HDRDIRT)
        OR A
        JP Z,DRAWBEG
        XOR A
        LD (HDRDIRT),A
        LD B,0
        LD C,0
        CALL ATPOS
        CALL HEADON
        LD DE,TITLE
        CALL PRINT
        LD A,(ONLYCTL)
        OR A
        LD DE,ALLTXT
        JP Z,VIEWTXT
        LD DE,CTLTXT
VIEWTXT CALL PRINT
        LD A,(SHOWHID)
        OR A
        LD DE,HNOTXT
        JP Z,HVTXT
        LD DE,HYES
HVTXT   CALL PRINT
        CALL INVOFF
        LD B,1
        LD C,0
        CALL ATPOS
        CALL HEADON
        LD DE,COLS
        CALL PRINT
        CALL INVOFF
        LD B,22
        LD C,0
        CALL ATPOS
        CALL HELPON
        LD DE,HELP1
        CALL PRINT
        LD B,23
        LD C,0
        CALL ATPOS
        LD DE,HELP2
        CALL PRINT
        LD A,(TERMTYP)
        CP 2
        CALL Z,INVOFF
DRAWBEG LD A,2
        LD (ROW),A
        LD A,(TOPROW)
        LD (ORD),A
DRAWLP  CALL BLANKROW
        LD A,(NVIEW)
        LD B,A
        LD A,(ORD)
        CP B
        JP NC,DRAWOUT
        LD B,A
        LD A,(SEL)
        CP B
        JP NZ,NOMARK
        LD A,'>'
        LD (ROWBUF),A
NOMARK  LD A,B
        CALL VIEWREC
        LD (REC),HL
        BIT 1,(HL)
        JP Z,ROWNAME
        LD A,'x'
        LD (ROWBUF+1),A
ROWNAME LD DE,NAMEOFF
        ADD HL,DE
        LD A,(HL)
        OR A
        JP NZ,NAMEOK
        LD HL,(REC)
        INC HL
NAMEOK  LD DE,ROWBUF+3
        LD B,32
        LD C,16
        CALL ROWABBR
        LD HL,(REC)
        LD DE,STATEOF
        ADD HL,DE
        LD DE,ROWBUF+36
        LD B,15
        CALL ROWCOPY
        LD HL,(REC)
        LD DE,CUROFF
        ADD HL,DE
        LD DE,ROWBUF+53
        LD B,7
        CALL ROWCOPY
        LD HL,(REC)
        LD DE,TARGOFF
        ADD HL,DE
        LD DE,ROWBUF+62
        LD B,7
        CALL ROWCOPY
        LD HL,(REC)
        CALL KIND
        OR A
        JP Z,DRAWOUT
        LD DE,ROWBUF+71
        CP 5
        LD HL,NUMMARK
        JP Z,MARKEY
        CP 4
        LD HL,SELMARK
        JP Z,MARKEY
        CP 3
        LD HL,LKMARK
        JP Z,MARKEY
        CP 2
        LD HL,THMARK
        JP Z,MARKEY
        LD HL,(REC)
        BIT 2,(HL)
        LD HL,DIMMARK
        JP NZ,MARKEY
        LD HL,SWMARK
MARKEY  LD B,7
        CALL ROWCOPY
DRAWOUT CALL DRAWROW
        LD HL,ORD
        INC (HL)
        LD HL,ROW
        INC (HL)
        LD A,(HL)
        CP 2+NROWS
        JP C,DRAWLP
        CALL BLANKROW
        CALL SELECT
        JP C,NODETAIL
        INC HL
        LD DE,ROWBUF+4
        LD B,75
        LD C,24
        CALL ROWABBR
NODETAIL LD HL,KEYLBL
        LD DE,ROWBUF
        LD B,4
        CALL ROWCOPY
        LD A,20
        LD (ROW),A
        CALL DRAWROW
        CALL BLANKROW
        LD HL,(STATUS)
        LD DE,ROWBUF
        LD B,60
        LD C,12
        CALL ROWABBR
        LD A,(FULLFLG)
        OR A
        JP Z,NOTFULL
        LD HL,MONTXT
        CP 1
        JP Z,FULLROW
        LD HL,FULLTXT
FULLROW LD DE,ROWBUF+61
        LD B,18
        CALL ROWCOPY
NOTFULL LD A,(HIDMOD)
        OR A
        JP Z,NOSAVEM
        LD A,'*'
        LD (ROWBUF+78),A
NOSAVEM LD A,21
        LD (ROW),A
        CALL DRAWROW
        RET
BLANKROW LD HL,ROWBUF
        LD DE,ROWBUF+1
        LD BC,78
        LD (HL),' '
        LDIR
        LD A,'$'
        LD (DE),A
        RET
; Copy B columns. For longer strings keep C leading characters,
; three dots and the remaining trailing characters. ASCII strings only.
ROWABBR PUSH HL
        PUSH BC
        XOR A
RABLEN  CP (HL)             ; A remains zero, scan to terminator
        JP Z,RABEND
        INC HL
        DJNZ RABLEN
        CP (HL)
        JP Z,RABEND         ; exactly fits
        ; HL is at width, scan to NUL, then compute suffix pointer.
RABTAIL INC HL
        CP (HL)
        JP NZ,RABTAIL
        POP BC
        LD A,B
        SUB C
        SUB 3
        LD (ABTAIL),A
        PUSH DE
        LD E,A
        LD D,0
        OR A
        SBC HL,DE
        POP DE
        LD (ABPTR),HL
        POP HL
        LD B,C
        CALL ROWCOPY
        LD A,'.'
        LD (DE),A
        INC DE
        LD (DE),A
        INC DE
        LD (DE),A
        INC DE
        LD HL,(ABPTR)
        LD A,(ABTAIL)
        LD B,A
        JP ROWCOPY
RABEND  POP BC
        POP HL
        JP ROWCOPY
ROWCOPY LD A,(HL)
        OR A
        RET Z
        CP '$'
        JP Z,ROWDOT
        CP 32
        JP C,ROWDOT
        CP 127
        JP C,ROWCH
ROWDOT  LD A,'.'
ROWCH   LD (DE),A
        INC HL
        INC DE
        DJNZ ROWCOPY
        RET
; A cached row is printed only when its contents have changed.
DRAWROW LD A,(ROW)
        LD L,A
        LD H,0
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL          ; row * 16
        LD D,H
        LD E,L
        ADD HL,HL
        ADD HL,HL          ; row * 64
        ADD HL,DE          ; row * 80
        LD DE,SCRCACHE
        ADD HL,DE
        PUSH HL
        LD DE,ROWBUF
        LD B,79
CMPROW  LD A,(DE)
        CP (HL)
        JP NZ,ROWNEW
        INC HL
        INC DE
        DJNZ CMPROW
        POP HL
        RET
ROWNEW  POP DE
        LD HL,ROWBUF
        LD BC,79
        LDIR
        LD A,(ROW)
        LD B,A
        LD C,0
        CALL ATPOS
        LD A,(ROW)
        CP 21
        JP NZ,ROWSEL
        CALL HELPON           ; status line: yellow on blue in ANSI
ROWSEL  LD A,(ROWBUF)
        CP '>'
        CALL Z,INVON
        LD DE,ROWBUF
        CALL PRINT
        JP INVOFF
; Terminal output. All positions are zero-based at the call sites.
; SOROC is unchanged. VT100 uses 7-bit CSI; ANSI adds 16-colour SGR.
INVON   LD A,(TERMTYP)
        OR A
        LD DE,INVST
        JP Z,PRINT
        CP 1
        LD DE,VTINV
        JP Z,PRINT
        LD DE,ANSEL
        JP PRINT
INVOFF  LD A,(TERMTYP)
        OR A
        LD DE,INVEN
        JP Z,PRINT
        CP 1
        LD DE,VTNORM
        JP Z,PRINT
        LD DE,ANNORM
        JP PRINT
HEADON  LD A,(TERMTYP)
        CP 2
        JP NZ,INVON
        LD DE,ANHEAD
        JP PRINT
HELPON  LD A,(TERMTYP)
        CP 2
        RET NZ
        LD DE,ANHELP
        JP PRINT
ATPOS   LD A,(TERMTYP)
        OR A
        JP NZ,VTAT
        PUSH BC
        LD A,27
        CALL PUTC
        LD A,'='
        CALL PUTC
        POP BC
        PUSH BC
        LD A,B
        ADD A,32
        CALL PUTC
        POP BC
        LD A,C
        ADD A,32
        JP PUTC
; A single BDOS string call for ANSI CUP (up to 8 bytes).
; Fixed buffer uses two decimal digits per coordinate (01..80).
VTAT    LD HL,VTCUP+2
        LD A,B
        INC A
        CALL DECPAIR
        INC HL                ; skip semicolon
        LD A,C
        INC A
        CALL DECPAIR
        LD DE,VTCUP
        JP PRINT
; A=1..80, HL=destination. Preserve BC and advance HL by two.
DECPAIR PUSH BC
        LD B,'0'
DCPLOOP CP 10
        JP C,DCPEND
        SUB 10
        INC B
        JP DCPLOOP
DCPEND  LD (HL),B
        INC HL
        ADD A,'0'
        LD (HL),A
        INC HL
        POP BC
        RET
CLS     LD A,(TERMTYP)
        OR A
        LD DE,CLRTXT
        JP Z,PRINT
        CP 1
        LD DE,VTCLR
        JP Z,PRINT
        LD DE,ANCLR
        JP PRINT
; Reset to the caller's default palette before leaving the application.
; No alternate screen or cursor-visibility extension required.
TERMDONE LD A,(TERMTYP)
        OR A
        JP Z,CLS
        LD DE,VTCLR
        JP PRINT
SETMSG  LD (STATUS),HL
        LD A,1
        LD (DIRTY),A
        RET
; Keyboard: Soroc arrows / WordStar / vi keys, page up/down, filters.
GETKEY  LD A,(PENDKEY)
        OR A
        JP Z,RAWKEY
        PUSH AF
        XOR A
        LD (PENDKEY),A
        POP AF
        RET
RAWKEY  CALL KEYBYTE
        LD B,A
        LD A,(TERMTYP)
        OR A
        LD A,B
        RET Z                 ; existing SOROC input is unchanged
        CP 3
        JP Z,ESRESET          ; Ctrl-C always aborts immediately
        OR A
        JP Z,ESIDLE
        LD B,A
        LD A,(ESSTATE)
        OR A
        JP Z,ESFIRST
        LD A,ESCWAIT
        LD (ESTIME),A
        LD A,(ESSTATE)
        CP 1
        JP Z,ESPREF
        CP 2
        JP Z,ESCSI
        CP 3
        JP Z,ESSS3
        JP ESDRAIN
ESFIRST LD A,B
        CP 27
        RET NZ
        LD A,1
        JP ESSTART
ESPREF  LD A,B
        CP '['
        LD A,2
        JP Z,ESSTART
        LD A,B
        CP 'O'
        LD A,3
        JP Z,ESSTART
        ; Ignore unsupported ESC/Alt sequences, not application commands.
        XOR A
        JP ESRESET
ESSTART LD (ESSTATE),A
        LD A,ESCWAIT
        LD (ESTIME),A
        XOR A
        RET
ESCSI   LD A,B
        CP '['
        LD A,6
        JP Z,ESSTART
        LD A,B
        CP '5'
        LD A,4
        JP Z,ESSTART
        LD A,B
        CP '6'
        LD A,5
        JP Z,ESSTART
        LD A,B
        JP ESARROW
ESSS3   LD A,B
        JP ESARROW
ESDRAIN LD A,B
        CP '~'
        JP NZ,ESOTHER
        LD A,(ESSTATE)
        CP 4
        LD A,'u'
        JP Z,ESRESET
        LD A,(ESSTATE)
        CP 5
        LD A,'d'
        JP Z,ESRESET
        XOR A
        JP ESRESET
ESARROW CP 'A'
        LD A,'k'
        JP Z,ESRESET
        LD A,B
        CP 'B'
        LD A,'j'
        JP Z,ESRESET
        LD A,B
        CP 'C'
        LD A,'+'
        JP Z,ESRESET
        LD A,B
        CP 'D'
        LD A,'-'
        JP Z,ESRESET
        LD A,B
ESOTHER CP 40H                ; CSI final bytes 40h..7Eh
        JP NC,ESIGNORE
        LD A,6                ; discard parameters/intermediates to final
        JP ESSTART
ESIGNORE XOR A
        JP ESRESET
ESIDLE  LD A,(ESSTATE)
        OR A
        RET Z
        LD HL,ESTIME
        DEC (HL)
        JP Z,ESTOUT
        XOR A
        RET
ESTOUT  LD A,(ESSTATE)
        CP 1
        LD A,27               ; only a lone ESC can become abort/quit
        JP Z,ESRESET
        XOR A                 ; incomplete CSI/SS3 is discarded
ESRESET PUSH AF
        XOR A
        LD (ESSTATE),A
        LD (ESTIME),A
        POP AF
        RET
KEYBYTE LD E,0FFH
        LD C,6
        CALL BDOS
        AND 7FH
        RET
KEYACT  CP 3
        JP Z,QUIT
        CP 27
        JP Z,QUIT
        CP 'q'
        JP Z,QUIT
        CP 'Q'
        JP Z,QUIT
        CP 0BH
        JP Z,UPKEY
        CP 5
        JP Z,UPKEY
        CP 'k'
        JP Z,UPKEY
        CP 0AH
        JP Z,DNKEY
        CP 18H
        JP Z,DNKEY
        CP 'j'
        JP Z,DNKEY
        CP ' '
        JP Z,TOGGLE
        CP '+'
        JP Z,PLUS
        CP '-'
        JP Z,MINUS
        AND 0DFH
        CP 'K'
        JP Z,UPKEY
        CP 'J'
        JP Z,DNKEY
        CP 'U'
        JP Z,PGUP
        CP 'D'
        JP Z,PGDN
        CP 'H'
        JP Z,HIDEKEY
        CP 'A'
        JP Z,ALLKEY
        CP 'F'
        JP Z,FILTKEY
        CP 'L'
        JP Z,LOCKKEY
        CP 'O'
        JP Z,UNLKKEY
        CP 'S'
        JP Z,SAVEKEY
        CP 'X'
        JP Z,QUITNET
        RET
UPKEY   LD A,(SEL)
        OR A
        RET Z
        DEC A
        JP SETSEL
DNKEY   LD A,(NVIEW)
        OR A
        RET Z
        LD B,A
        LD A,(SEL)
        INC A
        CP B
        RET NC
        JP SETSEL
PGUP    LD A,(SEL)
        SUB NROWS
        JP NC,SETSEL
        XOR A
        JP SETSEL
PGDN    LD A,(NVIEW)
        OR A
        RET Z
        LD B,A
        LD A,(SEL)
        ADD A,NROWS
        CP B
        JP C,SETSEL
        LD A,B
        DEC A
SETSEL  LD (SEL),A
        LD A,1
        LD (DIRTY),A
        CALL BUILDV
        RET
ALLKEY  LD A,(SHOWHID)
        XOR 1
        LD (SHOWHID),A
        JP RESETV
FILTKEY LD A,(ONLYCTL)
        XOR 1
        LD (ONLYCTL),A
RESETV  XOR A
        LD (SEL),A
        LD (TOPROW),A
        LD A,1
        LD (DIRTY),A
        LD (HDRDIRT),A
        JP BUILDV
HIDEKEY CALL SELECT
        RET C
        LD A,(HL)
        XOR 2
        LD (HL),A
        LD A,1
        LD (HIDMOD),A
        LD HL,HIDMSG
        CALL SETMSG
        JP BUILDV
SAVEKEY CALL SAVEHID
        RET
; Fixed command namespaces only. All publishes non-retained.
; Locks use explicit L/O keys, unlock requires confirmation.
TOGGLE  CALL SELECT
        RET C
        LD (REC),HL
        CALL KIND
        CP 1
        JP NZ,READONLY
        LD HL,(REC)
        LD DE,STATEOF
        ADD HL,DE
        PUSH HL
        LD DE,ONSTR
        CALL STREQ
        POP HL
        LD DE,OFFSTR
        JP Z,TOGSEND
        LD DE,OFFSTR
        CALL STREQ
        JP NZ,READONLY
        LD DE,ONSTR
TOGSEND LD (PAYPTR),DE
        LD HL,SETSUF
        LD (SUFFIX),HL
        JP COMMAND
PLUS    LD A,1
        JP TEMPCMD
MINUS   LD A,0FFH
TEMPCMD LD (STEP),A
        CALL SELECT
        RET C
        LD (REC),HL
        CALL KIND
        CP 2
        JP Z,NESTCMD
        CP 4
        JP Z,SELCMD
        CP 5
        JP Z,NUMCMD
        CP 1
        JP NZ,READONLY
        BIT 2,(HL)
        JP Z,READONLY
        JP DIMCMD
; Let HA handle the option list and numeric step/range.
; Payload is next/previous or increase/decrease (non-retained).
SELCMD  LD DE,NEXTSTR
        LD A,(STEP)
        CP 1
        JP Z,ADJSEND
        LD DE,PREVSTR
        JP ADJSEND
NUMCMD  LD DE,INCSTR
        LD A,(STEP)
        CP 1
        JP Z,ADJSEND
        LD DE,DECSTR
ADJSEND LD (PAYPTR),DE
        LD HL,SETSUF
        LD (SUFFIX),HL
        JP COMMAND
NESTCMD LD HL,(REC)
        LD DE,TARGOFF
        ADD HL,DE
        LD A,(HL)
        SUB '0'
        CP 10
        JP NC,READONLY
        LD B,A
        INC HL
        LD A,(HL)
        SUB '0'
        CP 10
        JP NC,READONLY
        LD C,A
        LD A,B
        ADD A,A
        ADD A,A
        ADD A,B
        ADD A,A
        ADD A,C
        LD B,A
        INC HL
        LD A,(HL)
        OR A
        JP Z,TEMPNUM
        CP '.'
        JP NZ,READONLY
TEMPNUM LD A,(STEP)
        ADD A,B
        CP 15
        JP C,TEMPRNG
        CP 27
        JP NC,TEMPRNG
        CALL BYTEFMT
        LD HL,TEMPSUF
        LD (SUFFIX),HL
        JP COMMAND
; Dimming uses HA native brightness 1..255, 26 units per step.
; SPACE remains the on/off control. Off + starts at about 10 percent.
DIMCMD  LD DE,STATEOF
        ADD HL,DE
        LD DE,OFFSTR
        CALL STREQ
        JP NZ,DIMON
        LD A,(STEP)
        CP 1
        JP NZ,READONLY
        LD A,26
        JP DIMSEND
DIMON   LD HL,(REC)
        LD DE,STATEOF
        ADD HL,DE
        LD DE,ONSTR
        CALL STREQ
        JP NZ,READONLY
        LD HL,(REC)
        LD DE,CUROFF
        ADD HL,DE
        CALL BYTEVAL
        JP C,READONLY
        LD B,A
        LD A,(STEP)
        CP 1
        LD A,B
        JP NZ,DIMDOWN
        ADD A,26
        JP NC,DIMSEND
        LD A,255
        JP DIMSEND
DIMDOWN SUB 26
        JP C,DIMMIN
        JP NZ,DIMSEND
DIMMIN  LD A,1
DIMSEND CALL BYTEFMT
        LD HL,BRISUF
        LD (SUFFIX),HL
        JP COMMAND
; Parse an unsigned decimal byte, returning carry on invalid input.
BYTEVAL LD C,0
        LD A,(HL)
        CP '0'
        JP C,BYTEBAD
        CP '9'+1
        JP NC,BYTEBAD
BYTELP  LD A,(HL)
        OR A
        JP Z,BYTEOK
        SUB '0'
        CP 10
        JP NC,BYTEBAD
        LD B,A
        LD A,C
        CP 26
        JP NC,BYTEBAD
        ADD A,A
        ADD A,A
        ADD A,C
        ADD A,A
        ADD A,B
        JP C,BYTEBAD
        LD C,A
        INC HL
        JP BYTELP
BYTEOK  LD A,C
        OR A
        RET
BYTEBAD SCF
        RET
; A=0..255 -> NUL-terminated decimal, no leading zeroes.
BYTEFMT LD HL,TEMPTXT
        LD B,'0'
BFT100  CP 100
        JP C,BFTHUN
        SUB 100
        INC B
        JP BFT100
BFTHUN  LD C,B
        PUSH AF
        LD A,B
        CP '0'
        JP Z,BFTNOH
        LD (HL),B
        INC HL
BFTNOH  POP AF
        LD B,'0'
BFT10   CP 10
        JP C,BFTTEN
        SUB 10
        INC B
        JP BFT10
BFTTEN  PUSH AF
        LD A,B
        CP '0'
        JP NZ,BFTPUT
        LD A,C
        CP '0'
        JP Z,BFTNOT
BFTPUT  LD (HL),B
        INC HL
BFTNOT  POP AF
        ADD A,'0'
        LD (HL),A
        INC HL
        LD (HL),0
        LD HL,TEMPTXT
        LD (PAYPTR),HL
        RET
; L locks a selected unlocked entity; O requests unlock, Y confirms.
LOCKKEY CALL SELECT
        RET C
        LD (REC),HL
        CALL KIND
        CP 3
        JP NZ,READONLY
        LD DE,STATEOF
        ADD HL,DE
        LD DE,UNLSTR
        CALL STREQ
        JP NZ,READONLY
        LD DE,LOCKSTR
        JP LKSEND
UNLKKEY CALL SELECT
        RET C
        CALL KIND
        CP 3
        JP NZ,READONLY
        LD DE,STATEOF
        ADD HL,DE
        LD DE,LKDSTR
        CALL STREQ
        JP NZ,READONLY
        LD HL,CONFMSG
        CALL SETMSG
        CALL REDRAW
UNLKWT  CALL RAWKEY
        OR A
        JP Z,UNLKWT
        AND 0DFH
        CP 'Y'
        JP NZ,UNLKNO
        CALL SELECT
        RET C
        LD (REC),HL
        LD DE,ULKSTR
LKSEND  LD (PAYPTR),DE
        LD HL,SETSUF
        LD (SUFFIX),HL
        JP COMMAND
UNLKNO  LD HL,CANMSG
        JP SETMSG
COMMAND LD HL,TXBODY
        LD (HL),0
        INC HL
        LD (HL),0
        INC HL
        EX DE,HL
        LD HL,CTPREFIX
        CALL COPYZ
        LD HL,(REC)
        INC HL
        CALL COPYZ
        LD HL,(SUFFIX)
        CALL COPYZ
        PUSH DE
        EX DE,HL
        LD DE,TXBODY+2
        OR A
        SBC HL,DE
        LD A,L
        LD (TXBODY+1),A
        POP DE
        ; Preserve a printable trace of the exact topic and payload.
        PUSH DE
        LD HL,TXBODY+2
        LD DE,CMDTRACE+5
        CALL COPYZ
        LD A,' '
        LD (DE),A
        INC DE
        LD HL,(PAYPTR)
        CALL COPYZ
        POP DE
        LD HL,(PAYPTR)
        CALL COPYZ
        LD (TAIL),DE
        LD A,30H
        CALL SENDPK
        LD HL,CMDTRACE
        JP SETMSG
READONLY LD HL,ROMSG
        JP SETMSG
TEMPRNG LD HL,RNGMSG
        JP SETMSG
QUIT    LD A,(HIDMOD)
        OR A
        JP Z,QUITNET
        CALL SAVEHID
        LD A,(HIDMOD)
        OR A
        RET NZ
QUITNET LD HL,DISCPKT
        LD BC,2
        CALL SENDALL
        JP CLEAN
; CP/M files: current drive and user area, no host-side dependency.
; FCB initialized from 11-byte filename, DMA at FILEBUF.
INITFCB PUSH HL
        LD HL,FCB
        LD DE,FCB+1
        LD BC,35
        LD (HL),0
        LDIR
        POP HL
        LD DE,FCB+1
        LD BC,11
        LDIR
        LD DE,FILEBUF
        LD C,26
        JP BDOS
FOPEN   LD DE,FCB
        LD C,15
        JP BDOS
FCLOSE  LD DE,FCB
        LD C,16
        JP BDOS
FREAD   LD DE,FCB
        LD C,20
        JP BDOS
FWRITE  LD DE,FCB
        LD C,21
        JP BDOS
FMAKE   LD DE,FCB
        LD C,22
        JP BDOS
FDELETE LD DE,FCB
        LD C,19
        JP BDOS
LOADCFG LD HL,CFGNAME
        CALL INITFCB
        CALL FOPEN
        CP 0FFH
        JP Z,CFGERR
        LD A,128
        LD (CFIDX),A
        XOR A
        LD (CFEOF),A
        LD HL,HOST
        CALL CFGLINE
        LD HL,PORTTXT
        CALL CFGLINE
        LD HL,USER
        CALL CFGLINE
        LD HL,PASSWD
        CALL CFGLINE
        CALL LOADRULE
        CALL FCLOSE
        LD A,(HOST)
        OR A
        JP Z,CFGERR
        LD DE,1884
        LD HL,PORTTXT
        LD A,(HL)
        OR A
        JP Z,CFGPORT
        CALL GETNUM
        LD A,(HL)
        OR A
        JP NZ,CFGERR
CFGPORT LD A,D
        OR E
        JP Z,CFGERR
        LD (PORT),DE
        RET
; Read optional include/exclude lines after the original four lines.
; Blank lines and comments (# or ;) are ignored. Leading/trailing
; spaces are ignored for rules only, never for credentials.
LOADRULE LD A,(CFEOF)
        OR A
        RET NZ
        LD HL,CFGOPT
        CALL CFGLINE
        LD HL,CFGOPT
        CALL SKIPSP
        LD A,(HL)
        OR A
        JP Z,LOADRULE
        CP '#'
        JP Z,LOADRULE
        CP 3BH
        JP Z,LOADRULE
        PUSH HL
        LD DE,TERMWORD
        CALL PREFIX
        JP Z,GETTERM
        POP HL
        PUSH HL
        LD DE,INCWORD
        CALL PREFIX
        JP Z,GETINC
        POP HL
        LD DE,EXCWORD
        CALL PREFIX
        JP NZ,RULEERR
        LD A,2
        JP RULEARG
GETTERM POP DE
        CALL SKIPSP
        PUSH HL
TRMLOOP LD A,(HL)
        OR A
        JP Z,TRMCMP
        CP ' '
        JP Z,TRMEND
        CALL FOLDASC
        LD (HL),A
        INC HL
        JP TRMLOOP
TRMEND  LD (HL),0
        INC HL
        CALL SKIPSP
        LD A,(HL)
        OR A
        JP NZ,TERMERR
TRMCMP  POP HL
        PUSH HL
        LD DE,TSOROC
        CALL STREQ
        POP HL
        LD A,0
        JP Z,TERMSET
        PUSH HL
        LD DE,TVT100
        CALL STREQ
        POP HL
        LD A,1
        JP Z,TERMSET
        LD DE,TANSI
        CALL STREQ
        JP NZ,TERMERR
        LD A,2
TERMSET LD (TERMTYP),A
        JP LOADRULE
GETINC  POP DE
        LD A,1
RULEARG LD (RULETYP),A
        CALL SKIPSP
        LD A,(HL)
        OR A
        JP Z,RULEERR
        ; Strip optional leading house/ so both full paths and bare
        ; domain/entity substrings are accepted (case-sensitive prefix).
        PUSH HL
        LD DE,HPREFIX
        CALL PREFIX
        JP Z,RULEPFX
        POP HL
        JP RULETRM
RULEPFX POP DE
RULETRM LD (RULEPTR),HL
        LD (TRIMEND),HL
TRIMLP  LD A,(HL)
        OR A
        JP Z,TRIMDONE
        INC HL
        CP ' '
        JP Z,TRIMLP
        LD (TRIMEND),HL
        JP TRIMLP
TRIMDONE LD HL,(TRIMEND)
        LD (HL),0
        LD DE,(RULEPTR)
        OR A
        SBC HL,DE
        LD A,H
        OR A
        JP NZ,RULEERR
        LD A,L
        OR A
        JP Z,RULEERR
        CP 63
        JP NC,RULEERR
        LD A,(NRULE)
        CP MAXRULE
        JP NC,RULEERR
        ; 64-byte record = type, up to 62 characters, NUL.
        LD L,A
        LD H,0
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        LD DE,RULETAB
        ADD HL,DE
        LD A,(RULETYP)
        LD (HL),A
        INC HL
        EX DE,HL
        LD HL,(RULEPTR)
        CALL COPYZ
        LD HL,NRULE
        INC (HL)
        LD A,(RULETYP)
        CP 1
        JP NZ,LOADRULE
        LD HL,NINC
        INC (HL)
        JP LOADRULE
SKIPSP  LD A,(HL)
        CP ' '
        RET NZ
        INC HL
        JP SKIPSP
; Case-insensitive substring: HL haystack, DE needle. Z=found.
; Preserve HL, DE and BC. Empty needles are rejected by LOADRULE.
MATCHSTR PUSH HL
        PUSH DE
        PUSH BC
MSSTART PUSH HL
        PUSH DE
MSCHAR  LD A,(DE)
        OR A
        JP Z,MSHIT
        CALL FOLDASC
        LD C,A
        LD A,(HL)
        OR A
        JP Z,MSEND
        CALL FOLDASC
        CP C
        JP NZ,MSMISS
        INC HL
        INC DE
        JP MSCHAR
MSMISS  POP DE
        POP HL
        INC HL
        JP MSSTART
MSEND   POP DE
        POP HL
        LD A,1
        OR A
        JP MSRET
MSHIT   POP DE
        POP HL
        XOR A
MSRET   POP BC
        POP DE
        POP HL
        RET
FOLDASC CP 'a'
        RET C
        CP 7BH
        RET NC
        AND 0DFH
        RET
; Match the bare domain/entity key. No includes means allow by default.
; Any exclude wins. Carry set = reject.
RULEKEY LD A,(NRULE)
        OR A
        RET Z
        LD B,A
        XOR A
        LD (HITINC),A
        LD HL,RULETAB
RKLOOP  PUSH HL
        LD A,(HL)
        LD (RULETYP),A
        INC HL
        EX DE,HL
        LD HL,(KEYPTR)
        CALL MATCHSTR
        POP HL
        JP NZ,RKNEXT
        LD A,(RULETYP)
        CP 2
        JP Z,RKREJ
        LD A,1
        LD (HITINC),A
RKNEXT  LD DE,64
        ADD HL,DE
        DJNZ RKLOOP
        LD A,(NINC)
        OR A
        RET Z
        LD A,(HITINC)
        OR A
        RET NZ
RKREJ   SCF
        RET
; Test name payload only against exclusion rules. Case-insensitive
; ASCII search of the received JSON string (no JSON escape decoding).
RULENAME LD A,(NRULE)
        OR A
        RET Z
        LD B,A
        LD HL,RULETAB
RNLOOP  LD A,(HL)
        CP 2
        JP NZ,RNNEXT
        PUSH HL
        INC HL
        EX DE,HL
        LD HL,VALBUF
        CALL MATCHSTR
        POP HL
        JP Z,RKREJ
RNNEXT  LD DE,64
        ADD HL,DE
        DJNZ RNLOOP
        OR A
        RET
; Exact packed blacklist of keys whose friendly names were excluded.
; Only name-only exclusions consume space; key exclusions need no cache.
DENYLOOK LD HL,DENBUF
DLLOOP  LD DE,(DENEND)
        PUSH HL
        OR A
        SBC HL,DE
        POP HL
        JP Z,DLNONE
        PUSH HL
        LD DE,(KEYPTR)
        CALL STREQ
        POP HL
        RET Z
DLSKIP  LD A,(HL)
        INC HL
        OR A
        JP NZ,DLSKIP
        JP DLLOOP
DLNONE  LD A,1
        OR A
        RET
DENYADD LD HL,(DENEND)
        ; Reserve worst-case key bytes, avoiding any overflow.
        LD DE,KEYSIZE
        ADD HL,DE
        LD DE,DENBUF+DENMAX
        OR A
        SBC HL,DE
        JP C,DASPACE
        JP NZ,DENERR
DASPACE LD DE,(DENEND)
        LD HL,(KEYPTR)
        CALL COPYZ
        INC DE
        LD (DENEND),DE
        RET
; Read up to 100 characters per line, preserving spaces and case.
; CRLF/LF accepted; CP/M ^Z or physical EOF terminate last line.
CFGLINE LD (CFDEST),HL
        XOR A
        LD (CFLEN),A
CFLP    CALL CFGET
        JP C,CFEND
        CP 13
        JP Z,CFLP
        CP 10
        JP Z,CFEND
        CP 32
        JP C,CFGERR
        CP 127
        JP NC,CFGERR
        LD HL,(CFDEST)
        LD (HL),A
        INC HL
        LD (CFDEST),HL
        LD HL,CFLEN
        INC (HL)
        LD A,(HL)
        CP 101
        JP NC,CFGERR
        JP CFLP
CFEND   LD HL,(CFDEST)
        LD (HL),0
        RET
CFGET   LD A,(CFEOF)
        OR A
        JP NZ,CFDONE
        LD A,(CFIDX)
        CP 128
        JP C,CFBYTE
        CALL FREAD
        OR A
        JP NZ,CFDONE
        XOR A
        LD (CFIDX),A
CFBYTE  LD E,A
        LD D,0
        LD HL,FILEBUF
        ADD HL,DE
        LD A,(HL)
        CP 1AH
        JP Z,CFDONE
        OR A
        JP Z,CFDONE       ; allow NUL-padded imported CP/M text files
        LD HL,CFIDX
        INC (HL)
        OR A
        RET
CFDONE  LD A,1
        LD (CFEOF),A
        SCF
        RET
; HOME.HID is a simple binary list of NUL-terminated entity keys.
; Each key occupies one CP/M record. Hidden IDs survive name changes.
LOADHID LD HL,HIDNAME
        CALL INITFCB
        CALL FOPEN
        CP 0FFH
        RET Z
LHLOOP  CALL FREAD
        OR A
        JP NZ,LHDONE
        CALL HIDKEY
        JP C,LHLOOP
        CALL RULEKEY
        JP C,LHLOOP
        CALL FINDREC
        JP C,LHLOOP        ; quota reached: still try later hidden controls
        SET 1,(HL)
        JP LHLOOP
LHDONE  JP FCLOSE
; Validate a saved key and set KEYPTR. Carry set on malformed record.
HIDKEY  LD HL,FILEBUF
        LD A,(HL)
        OR A
        JP Z,HKERR
        LD B,KEYSIZE
HKCHK   LD A,(HL)
        OR A
        JP Z,HKGOOD
        CP 32
        JP C,HKERR
        CP 127
        JP NC,HKERR
        INC HL
        DJNZ HKCHK
HKERR   SCF
        RET
HKGOOD  LD HL,FILEBUF
        LD (KEYPTR),HL
        OR A
        RET
; Write a temporary file first. If a write/close fails the old list
; remains intact. If rename fails HOME.TMP can be recovered manually.
SAVEHID LD HL,TMPNAME
        CALL INITFCB
        CALL FDELETE
        LD HL,TMPNAME
        CALL INITFCB
        CALL FMAKE
        CP 0FFH
        JP Z,SVERR
        XOR A
        LD (SVIDX),A
SVLOOP  LD A,(SVIDX)
        LD HL,NENT
        CP (HL)
        JP Z,SVCLOSE
        CALL RECBASE
        BIT 1,(HL)
        JP Z,SVNEXT
        PUSH HL
        LD HL,FILEBUF
        LD DE,FILEBUF+1
        LD BC,127
        LD (HL),0
        LDIR
        POP HL
        INC HL
        LD DE,FILEBUF
        CALL COPYZ
        CALL FWRITE
        OR A
        JP NZ,SVFAIL
SVNEXT  LD HL,SVIDX
        INC (HL)
        JP SVLOOP
SVCLOSE CALL MERGEHID
        JP C,SVFAIL
        CALL FCLOSE
        CP 0FFH
        JP Z,SVERR
        LD HL,HIDNAME
        CALL INITFCB
        CALL FDELETE
        LD HL,TMPNAME
        CALL INITFCB
        LD HL,HIDNAME
        LD DE,FCB+17
        LD BC,11
        LDIR
        LD DE,FCB
        LD C,23
        CALL BDOS
        CP 0FFH
        JP Z,SVERR
        XOR A
        LD (HIDMOD),A
        LD HL,SAVEDMSG
        JP SETMSG
SVFAIL  CALL FCLOSE
SVERR   LD HL,SAVERR
        JP SETMSG
; Preserve saved hidden keys not in the current table (filtered or
; quota-limited). Keys present in the table have already been handled,
; so an explicitly unhidden key is not resurrected. Separate source FCB
; lets the open HOME.TMP destination continue using the same DMA buffer.
MERGEHID LD HL,OLDFCB
        LD DE,OLDFCB+1
        LD BC,35
        LD (HL),0
        LDIR
        LD HL,HIDNAME
        LD DE,OLDFCB+1
        LD BC,11
        LDIR
        LD DE,OLDFCB
        LD C,15
        CALL BDOS
        CP 0FFH
        JP Z,MHOK
MHLOOP  LD DE,OLDFCB
        LD C,20
        CALL BDOS
        OR A
        JP NZ,MHEND
        CALL HIDKEY
        JP C,MHLOOP
        CALL LOOKREC
        JP NC,MHLOOP
        CALL FWRITE
        OR A
        JP Z,MHLOOP
        LD DE,OLDFCB
        LD C,16
        CALL BDOS
        SCF
        RET
MHEND   LD DE,OLDFCB
        LD C,16
        CALL BDOS
MHOK    OR A
        RET
; Append length-prefixed NUL string (max 100 bytes) to TXBODY.
APPZSTR PUSH HL
        LD B,0
AZLEN   LD A,(HL)
        OR A
        JP Z,AZDONE
        INC B
        INC HL
        JP AZLEN
AZDONE  LD HL,(TAIL)
        LD (HL),0
        INC HL
        LD (HL),B
        INC HL
        EX DE,HL
        POP HL
        CALL COPYZ
        LD (TAIL),DE
        RET
; Poll one receive chunk. Z means no data, NZ means buffered data.
POLLRX  LD A,(RXLEFT)
        OR A
        RET NZ
        LD A,1
        LD (NXP+1),A
        LD A,16
        LD (NXP+2),A
        LD HL,RXBUF
        LD (NXP+3),HL
        CALL FCALL
        CP 0FFH
        JP Z,NETERR
        OR A
        JP Z,POLLEM
        LD (RXLEFT),A
        XOR A
        LD (RXPOS),A
        LD A,1
        OR A
        RET
POLLEM  CALL FBGET
        CP 17H
        JP NZ,NETERR
        XOR A
        RET
; While awaiting a packet, queue one keystroke; ESC/Ctrl-C abort.
CHECKKEY CALL RAWKEY
        OR A
        RET Z
        CP 3
        JP Z,CLEAN
        CP 27
        JP Z,CLEAN
        LD B,A
        LD A,(PENDKEY)
        OR A
        RET NZ
        LD A,B
        LD (PENDKEY),A
        RET
; Console helpers, preserve registers for GUI.
PUTC    PUSH BC
        PUSH DE
        PUSH HL
        LD E,A
        LD C,2
        CALL BDOS
        POP HL
        POP DE
        POP BC
        RET
PRINT   LD C,9
        JP BDOS
CFGERR  LD DE,CFGMSG
        JP ERROR
RULEERR LD DE,RULEMSG
        JP ERROR
TERMERR LD DE,TERMMSG
        JP ERROR
DENERR  LD DE,DENMSG
        JP ERROR
BADARG  JP CFGERR
BADPKT  LD DE,PKTMSG
        JP ERROR
DNSERR  LD DE,DNSMSG
        JP ERROR
REFUSED LD DE,REFMSG
        JP ERROR
SUBFAIL LD DE,SUBERR
        JP ERROR
NOSOCK  LD DE,SOCKMSG
        JP ERROR
NETERR  LD DE,NETMSG
ERROR   PUSH DE
        CALL TERMDONE
        POP DE
        CALL PRINT
        JP FINISH
CLEAN   CALL TERMDONE
FINISH  LD SP,STKTOP
        CALL WIPETX
        LD A,(HELD)
        OR A
        JP Z,EXIT
        LD A,(SOCKET)
        LD D,A
        LD E,1
        LD C,0FAH
        CALL BDOS
EXIT    LD DE,0080H
        LD C,26
        CALL BDOS
        LD C,0
        JP BDOS
WIPETX  XOR A
        LD HL,TXBODY
        LD B,0
WTXLP   LD (HL),A
        INC HL
        DJNZ WTXLP
        LD HL,PASSWD
        LD B,101
WPSLP   LD (HL),A
        INC HL
        DJNZ WPSLP
        LD HL,FILEBUF
        LD B,128
WFLP    LD (HL),A
        INC HL
        DJNZ WFLP
        RET

; MQTT packet framing and TCP routines adapted from mqtt.asm v0.2.
SENDPK  LD (TXHEAD),A
        LD HL,(TAIL)
        LD DE,TXBODY
        OR A
        SBC HL,DE
        LD (TXLEN),HL
        LD A,L
        AND 7FH
        LD (TXHEAD+1),A
        ADD HL,HL              ; H becomes length >> 7
        LD A,H
        LD BC,2
        OR A
        JP Z,HEADOK
        LD (TXHEAD+2),A
        LD A,(TXHEAD+1)
        OR 80H
        LD (TXHEAD+1),A
        INC BC
HEADOK  LD HL,TXHEAD
        CALL SENDALL
        LD HL,TXBODY
        LD BC,(TXLEN)
        JP SENDALL
; Decode MQTT Remaining Length, all four base-128 digits (28 bits).
; REMHI:REMAIN holds the unsigned count, no whole-packet buffer needed.
GETHEAD CALL RXBYTE
        LD (RXTYPE),A
        LD HL,0
        LD (REMHI),HL
        CALL RXBYTE
        LD B,A
        AND 7FH
        LD L,A
        LD H,0
        LD (REMAIN),HL
        BIT 7,B
        JP Z,HDONE
        CALL RXBYTE
        LD B,A
        AND 7FH
        LD L,A
        LD H,0
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        LD DE,(REMAIN)
        ADD HL,DE
        LD (REMAIN),HL
        BIT 7,B
        JP Z,HDONE
        CALL RXBYTE
        LD B,A
        AND 03H
        RRCA
        RRCA                    ; bits 0..1 become bits 14..15
        LD HL,(REMAIN)
        OR H
        LD H,A
        LD (REMAIN),HL
        LD A,B
        AND 7CH
        RRCA
        RRCA                    ; bits 2..6 become bits 16..20
        LD (REMHI),A
        BIT 7,B
        JP Z,HDONE
        CALL RXBYTE
        BIT 7,A
        JP NZ,BADPKT            ; no fifth digit permitted
        LD L,A
        LD H,0
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL
        ADD HL,HL               ; fourth digit shifted into bits 21..27
        LD DE,(REMHI)
        ADD HL,DE
        LD (REMHI),HL
HDONE   LD A,(RXTYPE)
        RET
; Z iff no body bytes remain. HL and A clobbered.
BODYLEN LD HL,(REMHI)
        LD A,H
        OR L
        RET NZ
        LD HL,(REMAIN)
        LD A,H
        OR L
        RET
BODYGET CALL BODYLEN
        JP Z,BADPKT
        LD HL,(REMAIN)
        LD A,H
        OR L
        JP NZ,BDEC
        LD HL,(REMHI)
        DEC HL
        LD (REMHI),HL
        LD HL,0
BDEC    DEC HL
        LD (REMAIN),HL
        JP RXBYTE


NETOPEN LD E,0
        LD C,0FAH
        CALL BDOS
        CP 4
        JP NC,NOSOCK
        LD (SOCKET),A
        ADD A,4
        LD (WPAR),A
        LD A,1
        LD (HELD),A
        LD B,0
        CALL WSET              ; TCP mode
        LD B,4
        LD A,0C1H
        CALL WSET
        LD B,5
        LD A,(SOCKET)
        ADD A,0E8H             ; separate local-port range
        CALL WSET
        LD HL,IPADDR
        LD B,0CH
        LD C,4
SETIP   LD A,(HL)
        PUSH HL
        PUSH BC
        CALL WSET
        POP BC
        POP HL
        INC HL
        INC B
        DEC C
        JP NZ,SETIP
        LD A,(PORT+1)
        LD B,10H
        CALL WSET
        LD A,(PORT)
        LD B,11H
        CALL WSET
        LD E,1                 ; OPEN
        CALL FBCMD
        CP 0FFH
        JP Z,NETERR
        CALL FBGET
        CP 13H
        JP NZ,NETERR
        LD E,4                 ; CONNECT
        CALL FBCMD
        CP 0FFH
        JP Z,NETERR
        LD HL,30000
        LD (WAITCNT),HL
CONWAIT CALL CHECKKEY
        CALL FBGET
        CP 17H
        RET Z
        OR A
        JP Z,NETERR
        CP 1CH
        JP Z,NETERR
        CALL TICK
        JP CONWAIT
WSET    LD (WPAR+2),A
        LD A,B
        LD (WPAR+1),A
        LD DE,WPAR
        LD C,0F9H
        JP BDOS
FBGET   LD E,0
FBCMD   LD A,(SOCKET)
        LD D,A
        LD C,0FBH
        JP BDOS
; FC descriptor: socket, op, count, little-endian AUX pointer.
; SENDALL handles partial writes. BC length, HL source.
SENDALL LD (TXPTR),HL
        LD (TXLEFT),BC
        LD HL,10000
        LD (WAITCNT),HL
SENDLP  LD HL,(TXLEFT)
        LD A,H
        OR L
        RET Z
        LD A,H
        OR A
        JP NZ,SEND16
        LD A,L
        CP 16
        JP C,SENDN
SEND16  LD A,16
SENDN   LD (NXP+2),A
        LD HL,(TXPTR)
        LD (NXP+3),HL
        XOR A
        LD (NXP+1),A
        CALL FCALL
        CP 0FFH
        JP Z,NETERR
        OR A
        JP Z,SENDWAIT
        LD E,A
        LD D,0
        LD HL,(TXPTR)
        ADD HL,DE
        LD (TXPTR),HL
        LD HL,(TXLEFT)
        OR A
        SBC HL,DE
        LD (TXLEFT),HL
        LD HL,10000
        LD (WAITCNT),HL
        JP SENDLP
SENDWAIT CALL FBGET
        CP 17H
        JP NZ,NETERR
        CALL TICK
        JP SENDLP
; RXBYTE reads one byte, fetching up to 16 via FC only when needed.
RXBYTE  LD A,(RXLEFT)
        OR A
        JP NZ,RXPOP
RXFETCH CALL CHECKKEY
        LD A,1
        LD (NXP+1),A
        LD A,16
        LD (NXP+2),A
        LD HL,RXBUF
        LD (NXP+3),HL
        CALL FCALL
        CP 0FFH
        JP Z,NETERR
        OR A
        JP NZ,RXGOT
        CALL FBGET
        CP 17H
        JP NZ,NETERR
        JP RXFETCH
RXGOT   LD (RXLEFT),A
        XOR A
        LD (RXPOS),A
RXPOP   LD A,(RXPOS)
        LD E,A
        LD D,0
        LD HL,RXBUF
        ADD HL,DE
        INC A
        LD (RXPOS),A
        LD A,(RXLEFT)
        DEC A
        LD (RXLEFT),A
        LD A,(HL)
        RET
FCALL   LD A,(SOCKET)
        LD (NXP),A
        LD DE,NXP
        LD C,0FCH
        JP BDOS
TICK    LD HL,(WAITCNT)
        DEC HL
        LD (WAITCNT),HL
        LD A,H
        OR L
        JP Z,NETERR
        RET

OCTET   LD C,0
        LD D,0
OCTLP   LD A,(HL)
        CP '0'
        JP C,OCTEND
        CP '9'+1
        JP NC,OCTEND
        SUB '0'
        LD E,A
        LD A,C
        ADD A,A
        JP C,OCTBAD
        LD B,A
        ADD A,A
        JP C,OCTBAD
        ADD A,A
        JP C,OCTBAD
        ADD A,B
        JP C,OCTBAD
        ADD A,E
        JP C,OCTBAD
        LD C,A
        INC D
        INC HL
        JP OCTLP
OCTEND  LD A,D
        OR A
        JP Z,OCTBAD
        LD A,C
        OR A
        RET
OCTBAD  SCF
        RET
; Read kernel DNS server (FD, E=6, D=octet index), as NETCAT does.
DNSINIT LD HL,DNSIP
        LD D,0
DNSLOOP PUSH HL
        PUSH DE
        LD E,6
        LD C,0FDH
        CALL BDOS
        POP DE
        POP HL
        LD (HL),A
        INC HL
        INC D
        LD A,D
        CP 4
        JP NZ,DNSLOOP
        RET

; Decimal parser, HL -> separator, DE unsigned number, overflow checked.
GETNUM  LD DE,0
        LD B,0
NUMLP   LD A,(HL)
        CP '0'
        JP C,NUMEND
        CP '9'+1
        JP NC,NUMEND
        SUB '0'
        PUSH HL
        PUSH BC
        EX DE,HL
        LD D,H
        LD E,L
        ADD HL,HL
        JP C,BADARG
        ADD HL,HL
        JP C,BADARG
        ADD HL,HL
        JP C,BADARG
        ADD HL,DE
        JP C,BADARG
        ADD HL,DE
        JP C,BADARG
        LD E,A
        LD D,0
        ADD HL,DE
        JP C,BADARG
        EX DE,HL
        POP BC
        POP HL
        INC HL
        INC B
        JP NUMLP
NUMEND  LD A,B
        OR A
        JP Z,BADARG
        RET
; Constant packets and filter list. SUBACK has seven return codes.
CONBODY DEFB 0,4,'M','Q','T','T',4,2,0,0,0,0
DISCPKT DEFB 0E0H,0
SUBBODY DEFB 0,1
        DEFB 0,15
        DEFM 'house/+/+/state'
        DEFB 0
        DEFB 0,23
        DEFM 'house/+/+/friendly_name'
        DEFB 0
        DEFB 0,35
        DEFM 'house/climate/+/current_temperature'
        DEFB 0
        DEFB 0,27
        DEFM 'house/climate/+/temperature'
        DEFB 0
        DEFB 0,27
        DEFM 'house/weather/+/temperature'
        DEFB 0
        DEFB 0,24
        DEFM 'house/light/+/brightness'
        DEFB 0
        DEFB 0,35
        DEFM 'house/light/+/supported_color_modes'
        DEFB 0
SUBEND
HPREFIX DEFM 'house/'
        DEFB 0
INCWORD DEFM 'include '
        DEFB 0
EXCWORD DEFM 'exclude '
        DEFB 0
TERMWORD DEFM 'terminal '
        DEFB 0
TSOROC  DEFM 'SOROC'
        DEFB 0
TVT100  DEFM 'VT100'
        DEFB 0
TANSI   DEFM 'ANSI'
        DEFB 0
CTPREFIX DEFM 'control/'
        DEFB 0
ASTATE  DEFM 'state'
        DEFB 0
ANAME   DEFM 'friendly_name'
        DEFB 0
ACURR   DEFM 'current_temperature'
        DEFB 0
ATARG   DEFM 'temperature'
        DEFB 0
ABRIGHT DEFM 'brightness'
        DEFB 0
AMODES  DEFM 'supported_color_modes'
        DEFB 0
MBRIGHT DEFM 'brightness'
        DEFB 0
MCOLT   DEFM 'color_temp'
        DEFB 0
MRGB    DEFM 'rgb'
        DEFB 0
MHS     DEFB 34,'h','s',34,0
MXY     DEFB 34,'x','y',34,0
MWHITE  DEFB 34,'w','h','i','t','e',34,0
LPREF   DEFM 'light/'
        DEFB 0
SPREF   DEFM 'switch/'
        DEFB 0
LKPREF  DEFM 'lock/'
        DEFB 0
SELPREF DEFM 'select/'
        DEFB 0
NUMPREF DEFM 'number/'
        DEFB 0
WEPREF  DEFM 'weather/'
        DEFB 0
NESTKEY DEFM 'climate/nest_thermostat'
        DEFB 0
SETSUF  DEFM '/set'
        DEFB 0
TEMPSUF DEFM '/temperature'
        DEFB 0
BRISUF  DEFM '/brightness'
        DEFB 0
ONSTR   DEFM 'on'
        DEFB 0
OFFSTR  DEFM 'off'
        DEFB 0
LKDSTR  DEFM 'locked'
        DEFB 0
UNLSTR  DEFM 'unlocked'
        DEFB 0
LOCKSTR DEFM 'lock'
        DEFB 0
ULKSTR  DEFM 'unlock'
        DEFB 0
SWMARK  DEFM 'TOGGLE'
        DEFB 0
THMARK  DEFM 'TEMP'
        DEFB 0
DIMMARK DEFM 'DIM +/-'
        DEFB 0
LKMARK  DEFM 'LOCK'
        DEFB 0
SELMARK DEFM 'SEL +/-'
        DEFB 0
NUMMARK DEFM 'NUM +/-'
        DEFB 0
NEXTSTR DEFM 'next'
        DEFB 0
PREVSTR DEFM 'previous'
        DEFB 0
INCSTR  DEFM 'increase'
        DEFB 0
DECSTR  DEFM 'decrease'
        DEFB 0
KEYLBL  DEFM 'ID: '
        DEFB 0
CFGNAME DEFM 'HOME    CFG'
HIDNAME DEFM 'HOME    HID'
TMPNAME DEFM 'HOME    TMP'
CLRTXT  DEFB 27,'*','$'
INVST   DEFB 27,')','$'
INVEN   DEFB 27,'(','$'
VTINV   DEFB 27,'[','7','m','$'
VTNORM  DEFB 27,'[','0','m','$'
VTCLR   DEFB 27,'[','0','m',27,'[','2','J',27,'[','H','$'
VTCUP   DEFB 27,'[','0','1',3BH,'0','1','H','$'
; Explicit SGR reset before every style avoids inherited attributes.
ANNORM  DEFB 27,'['
        DEFB '0',3BH,'1',3BH,'3','7',3BH,'4','4','m','$'
ANSEL   DEFB 27,'['
        DEFB '0',3BH,'3','0',3BH,'4','6','m','$'
ANHEAD  DEFB 27,'['
        DEFB '0',3BH,'1',3BH,'3','7',3BH,'4','6','m','$'
ANHELP  DEFB 27,'['
        DEFB '0',3BH,'1',3BH,'3','3',3BH,'4','4','m','$'
ANCLR   DEFB 27,'['
        DEFB '0',3BH,'1',3BH,'3','7',3BH,'4','4','m'
        DEFB 27,'[','2','J',27,'[','H','$'
BANNER  DEFM 'HOME 0.6 - Zapple-II'
        DEFB 13,10,'$'
RESMSG  DEFM 'Resolving broker...'
        DEFB 13,10,'$'
TITLE   DEFM ' HOME 0.6 | MQTT HOUSE MONITOR | $'
ALLTXT  DEFM 'ALL ENTITIES  | $'
CTLTXT  DEFM 'CONTROLS ONLY | $'
HNOTXT  DEFM 'HIDDEN OFF                    $'
HYES    DEFM 'HIDDEN ON                     $'
COLS    DEFM '   Device                           State            Now/Lvl  Target   Action  $'
HELP1   DEFM ' J/K move U/D page SPACE toggle +/- adjust L lock O unlock F controls$'
HELP2   DEFM ' H hide/unhide  A show hidden  S save  Q quit/save  X quit  ESC abort wait$'
WAITMSG DEFM 'Subscribing and discovering...'
        DEFB 0
READYMSG DEFM 'Live - last reported states. Select a device to act.'
        DEFB 0
HIDMSG  DEFM 'Visibility changed. S saves. A reveals hidden entities.'
        DEFB 0
SAVEDMSG DEFM 'Hidden list saved to HOME.HID.'
        DEFB 0
SAVERR  DEFM 'Save failed! Check disk space and HOME.TMP. Q retries.'
        DEFB 0
CONFMSG DEFM 'Unlock selected lock? Y confirms, any other key cancels.'
        DEFB 0
CANMSG  DEFM 'Unlock cancelled.'
        DEFB 0
ROMSG   DEFM 'Not controllable here, or current state is unknown.'
        DEFB 0
RNGMSG  DEFM 'Nest setpoint must be between 15 and 26 C.'
        DEFB 0
MONTXT  DEFM 'MONITOR LIMIT'
        DEFB 0
FULLTXT DEFM '154 TOTAL LIMIT'
        DEFB 0
CFGMSG  DEFM 'HOME.CFG invalid or missing. First four lines: host, port, user, password.'
        DEFB 13,10,'$'
RULEMSG DEFM 'Bad HOME.CFG filter: include/exclude, 1-62 chars, max 24 rules.'
        DEFB 13,10,'$'
TERMMSG DEFM 'Bad HOME.CFG terminal: use soroc, vt100 or ansi.'
        DEFB 13,10,'$'
DENMSG  DEFM 'Name exclusion cache full. Use narrower include or key excludes.'
        DEFB 13,10,'$'
PKTMSG  DEFM 'Malformed or unexpected MQTT packet.'
        DEFB 13,10,'$'
DNSMSG  DEFM 'DNS lookup failed. Check resolver or use IPv4.'
        DEFB 13,10,'$'
REFMSG  DEFM 'MQTT connection refused. Check HOME.CFG credentials.'
        DEFB 13,10,'$'
SUBERR  DEFM 'MQTT subscription rejected.'
        DEFB 13,10,'$'
SOCKMSG DEFM 'No free network socket.'
        DEFB 13,10,'$'
NETMSG  DEFM 'Network error or peer disconnected. Restart HOME.'
        DEFB 13,10,'$'
; Work area. Only explicitly initialized or written bytes are read.
HELD    DEFB 0
SOCKET  DEFB 0
IPADDR  DEFS 4
PORT    DEFW 0
HOSTPTR DEFW 0
TAIL    DEFW 0
TXHEAD  DEFS 3
TXLEN   DEFW 0
TXPTR   DEFW 0
TXLEFT  DEFW 0
WAITCNT DEFW 0
RXTYPE  DEFB 0
REMAIN  DEFW 0
REMHI   DEFW 0
RXPOS   DEFB 0
RXLEFT  DEFB 0
RXBUF   DEFS 16
WPAR    DEFS 3
NXP     DEFS 5
TXBODY  DEFS 256
HOST    DEFS 101
PORTTXT DEFS 101
USER    DEFS 101
PASSWD  DEFS 101
FCB     DEFS 36
FILEBUF DEFS 128
CFIDX   DEFB 0
CFEOF   DEFB 0
CFLEN   DEFB 0
CFDEST  DEFW 0
CFGOPT  DEFS 101
NRULE   DEFB 0
NINC    DEFB 0
RULETYP DEFB 0
RULEPTR DEFW 0
TRIMEND DEFW 0
HITINC  DEFB 0
DENEND  DEFW 0
DROPEND DEFW 0
OLDFCB  DEFS 36
RULETAB DEFS 1536      ; MAXRULE * 64
DENBUF  DEFS DENMAX
SVIDX   DEFB 0
NENT    DEFB 0
NMON    DEFB 0
NREAD   DEFB 0
NVIEW   DEFB 0
SCAN    DEFB 0
SEL     DEFB 0
TOPROW  DEFB 0
SHOWHID DEFB 0
ONLYCTL DEFB 0
HIDMOD  DEFB 0
FULLFLG DEFB 0
PENDKEY DEFB 0
TERMTYP DEFB 0          ; 0=SOROC, 1=VT100, 2=colour ANSI
ESSTATE DEFB 0          ; 0=idle, 1=ESC, 2=CSI, 3=SS3, 4/5=page, 6=discard
ESTIME  DEFB 0          ; countdown of consecutive empty polls
BURST   DEFB 0
DIRTY   DEFB 0
HDRDIRT DEFB 0
STATUS  DEFW 0
ROW     DEFB 0
ORD     DEFB 0
REC     DEFW 0
KEYPTR  DEFW 0
ATTR    DEFW 0
FIELD   DEFB 0
FLEN    DEFB 0
CHANGED DEFB 0
LEFT    DEFB 0
PTR     DEFW 0
STEP    DEFB 0
SUFFIX  DEFW 0
PAYPTR  DEFW 0
TEMPTXT DEFS 4
CMDTRACE DEFM 'Sent '
        DEFS 155
ABPTR   DEFW 0
ABTAIL  DEFB 0
TOPBUF  DEFS 160
VALBUF  DEFS 64
ROWBUF  DEFS 80
SCRCACHE DEFS 1920
VIEWIDX DEFS MAXENT
TABLE   DEFS TABSIZ
        DEFS 512
STKTOP
