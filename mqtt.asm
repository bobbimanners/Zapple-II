; MQTT.COM v0.2 - Zapple-II / CP/M 2.2
; MQTT 3.1.1, QoS 0, clean session, plaintext TCP, interactive SUB/PUB.
; IPv4 or DNS; optional CCP host/port/mode; broker-assigned ID. Keepalive zero.
; Build with Makefile: appends existing dnslib.asm to this source.
; Uses resident BDOS F9/FA/FB/FC; no direct hardware access/reset.
; Udo Munk Z80ASM dialect, labels <= 8 characters.
; v0.2 based on working v0.1; new features not yet tested on hardware.
BDOS    EQU 0005H
        ORG 0100H
START   LD SP,STKTOP
        XOR A
        LD (HELD),A
        LD (RXLEFT),A
        LD (RXPOS),A
        LD (HIDE),A
        LD (RETOPT),A           ; N: suppress retained; R: publish retained
        LD DE,BANNER
        CALL PRINT
        CALL GETARGS
        LD HL,(ARGHOST)
        LD A,H
        OR L
        JP NZ,HOSTOK
        LD DE,ASKIP
        CALL ASK
        LD HL,LINE
HOSTOK  LD A,(HL)
        OR A
        JP Z,BADARG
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
HOSTEND LD HL,(ARGPORT)
        LD A,H
        OR L
        JP NZ,PORTPAR
        LD DE,ASKPORT
        CALL ASK
        LD DE,1884
        LD HL,LINE
        LD A,(HL)
        OR A
        JP Z,PORTOK
PORTPAR CALL GETNUM
        LD A,(HL)
        OR A
        JP NZ,BADARG
PORTOK  LD A,D
        OR E
        JP Z,BADARG
        LD (PORT),DE
        LD HL,(ARGMODE)
        LD A,H
        OR L
        JP NZ,MODEPAR
        LD DE,ASKMODE
        CALL ASK
        LD HL,LINE
MODEPAR LD A,(HL)
        OR A
        JP Z,SUBMODE
        AND 0DFH
        LD B,A
        INC HL
        LD A,(HL)
        OR A
        JP NZ,BADARG
        LD A,B
        CP 'N'
        JP Z,NEWONLY
        CP 'R'
        JP Z,RETPUB
        CP 'S'
        JP Z,MODEOK
        CP 'P'
        JP NZ,BADARG
        JP MODEOK
NEWONLY LD A,1
        LD (RETOPT),A
SUBMODE LD A,'S'
        JP MODEOK
RETPUB  LD A,1
        LD (RETOPT),A
        LD A,'P'
MODEOK  LD (MODE),A
        ; CONNECT variable header and empty client ID.
        LD HL,CONBODY
        LD DE,TXBODY
        LD BC,12
        LDIR
        LD (TAIL),DE
        LD DE,ASKUSER
        CALL ASK
        LD A,(LINLEN)
        OR A
        JP Z,ANON
        LD A,0C2H
        LD (TXBODY+7),A
        CALL APPSTR
        LD A,1
        LD (HIDE),A
        LD DE,ASKPASS
        CALL ASK
        XOR A
        LD (HIDE),A
        CALL APPSTR
ANON    CALL NETOPEN
        LD A,10H
        CALL SENDPK
        CALL WIPETX
        ; CONNACK: 20 02 00 return-code.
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
        JP Z,ACCEPT
        PUSH AF
        LD DE,REFUSE
        CALL PRINT
        POP AF
        CALL HEXBYTE
        CALL NL
        JP CLEAN
ACCEPT  LD DE,CONMSG
        CALL PRINT
        LD HL,TXBODY
        LD (TAIL),HL
        LD A,(MODE)
        CP 'S'
        JP NZ,TOPASK
        LD (HL),0
        INC HL
        LD (HL),1              ; packet identifier 1
        INC HL
        LD (TAIL),HL
TOPASK  LD DE,ASKTOP
        CALL ASK
        LD A,(LINLEN)
        OR A
        JP Z,BADARG
        CALL APPSTR
        LD A,(MODE)
        CP 'P'
        JP Z,PUBMODE
        LD HL,(TAIL)
        LD (HL),0              ; requested QoS 0
        INC HL
        LD (TAIL),HL
        LD A,82H
        CALL SENDPK
        LD DE,SUBMSG
        CALL PRINT
        ; SUBACK and PUBLISH can arrive in either order.
SUBLOOP CALL GETHEAD
        CP 90H
        JP Z,SUBACK
        CP 30H
        JP Z,INPUB
        CP 31H
        JP NZ,BADPKT
        LD A,(RETOPT)
        OR A
        JP Z,INPUB
        ; Retained PUBLISH: discard whole body without printing it.
SKIPRET CALL BODYLEN
        JP Z,SUBLOOP
        CALL BODYGET
        JP SKIPRET
INPUB   CALL BODYGET           ; big-endian topic length
        LD (TOPLEFT+1),A
        CALL BODYGET
        LD (TOPLEFT),A
        LD HL,(TOPLEFT)
        LD A,H
        OR L
        JP Z,BADPKT
        LD DE,(REMHI)
        LD A,D
        OR E
        JP NZ,TOPLOOP
        LD DE,(REMAIN)
        OR A
        SBC HL,DE
        JP C,TOPLOOP
        JP NZ,BADPKT
TOPLOOP LD HL,(TOPLEFT)
        LD A,H
        OR L
        JP Z,PAYLOAD
        DEC HL
        LD (TOPLEFT),HL
        CALL BODYGET
        CALL SAFECHR
        JP TOPLOOP
PAYLOAD LD A,' '
        CALL PUTC
        ; Display at most 256 payload bytes, drain remainder silently.
        LD HL,256
        LD (DISPLAY),HL
PAYLOOP CALL BODYLEN
        JP Z,MSGEND
        CALL BODYGET
        LD HL,(DISPLAY)
        LD B,A
        LD A,H
        OR L
        JP Z,TRUNC
        DEC HL
        LD (DISPLAY),HL
        LD A,B
        CALL SAFECHR
        JP PAYLOOP
TRUNC   LD DE,ELLIPS
        CALL PRINT
DRAIN   CALL BODYLEN
        JP Z,MSGEND
        CALL BODYGET
        JP DRAIN
MSGEND  CALL NL
        JP SUBLOOP
SUBACK  LD HL,(REMHI)
        LD A,H
        OR L
        JP NZ,BADPKT
        LD HL,(REMAIN)
        LD DE,3
        OR A
        SBC HL,DE
        JP NZ,BADPKT
        CALL BODYGET
        OR A
        JP NZ,BADPKT
        CALL BODYGET
        CP 1
        JP NZ,BADPKT
        CALL BODYGET
        OR A
        JP NZ,SUBFAIL
        JP SUBLOOP
PUBMODE LD DE,ASKPAY
        CALL ASK
        CALL APPRAW
        LD A,(RETOPT)
        OR 30H
        CALL SENDPK
        LD DE,PUBMSG
        CALL PRINT
        JP BYE

; Packet construction. APPSTR appends two-byte length + line.
APPSTR  LD HL,(TAIL)
        LD (HL),0
        INC HL
        LD A,(LINLEN)
        LD (HL),A
        INC HL
        LD (TAIL),HL
APPRAW  LD A,(LINLEN)
        OR A
        RET Z
        LD C,A
        LD B,0
        LD HL,LINE
        LD DE,(TAIL)
        LDIR
        LD (TAIL),DE
        RET
; A=type/flags. Outbound body <= 256 bytes (two RL digits suffice).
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

; Network setup through Zapple-II resident BDOS services.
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
CHECKKEY LD E,0FFH
        LD C,6
        CALL BDOS
        CP 3
        JP Z,CLEAN             ; abort even during handshake
        CP 27
        JP Z,CLEAN
        RET

; Optional CCP arguments: MQTT [host [port [S|N|P|R]]].
; Keep username, password, topic and payload interactive (case-sensitive).
GETARGS LD HL,0
        LD (ARGHOST),HL
        LD (ARGPORT),HL
        LD (ARGMODE),HL
        LD A,(0080H)
        OR A
        RET Z
        CP 128
        JP NC,BADARG
        LD C,A
        LD B,0
        LD HL,0081H
        LD DE,CMDTXT
        LDIR
        XOR A
        LD (DE),A
        LD HL,CMDTXT
        CALL SKIPSP
        LD A,(HL)
        OR A
        RET Z
        CP '?'
        JP Z,HELP
        LD (ARGHOST),HL
        CALL ENDTOK
        CALL SKIPSP
        LD A,(HL)
        OR A
        RET Z
        LD (ARGPORT),HL
        CALL ENDTOK
        CALL SKIPSP
        LD A,(HL)
        OR A
        RET Z
        LD (ARGMODE),HL
        CALL ENDTOK
        CALL SKIPSP
        LD A,(HL)
        OR A
        RET Z
        JP BADARG
SKIPSP  LD A,(HL)
        CP ' '
        JP Z,SPNEXT
        CP 9
        RET NZ
SPNEXT  INC HL
        JP SKIPSP
ENDTOK  LD A,(HL)
        OR A
        RET Z
        CP ' '
        JP Z,TOKEND
        CP 9
        JP Z,TOKEND
        INC HL
        JP ENDTOK
TOKEND  LD (HL),0
        INC HL
        RET
; Parse an IPv4 octet, preserving IX. Carry set if not numeric/0..255.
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
; Prompt and read up to 120 printable bytes. Manual echo preserves case;
; password input is not echoed. ESC/Ctrl-C exits. Excess input rejected.
ASK     CALL PRINT
        XOR A
        LD (LINLEN),A
        LD HL,LINE
        LD (INPTR),HL
ASKLP   LD E,0FFH
        LD C,6
        CALL BDOS
        OR A
        JP Z,ASKLP
        CP 3
        JP Z,CLEAN
        CP 27
        JP Z,CLEAN
        CP 13
        JP Z,ASKEND
        CP 8
        JP Z,ASKBACK
        CP 127
        JP Z,ASKBACK
        CP 32
        JP C,ASKLP
        CP 127
        JP NC,ASKLP
        LD B,A
        LD A,(LINLEN)
        CP 120
        JP NC,BADARG
        INC A
        LD (LINLEN),A
        LD HL,(INPTR)
        LD (HL),B
        INC HL
        LD (INPTR),HL
        LD A,(HIDE)
        OR A
        JP NZ,ASKLP
        LD A,B
        CALL PUTC
        JP ASKLP
ASKBACK LD A,(LINLEN)
        OR A
        JP Z,ASKLP
        DEC A
        LD (LINLEN),A
        LD HL,(INPTR)
        DEC HL
        LD (INPTR),HL
        LD A,(HIDE)
        OR A
        JP NZ,ASKLP
        LD A,8
        CALL PUTC
        LD A,' '
        CALL PUTC
        LD A,8
        CALL PUTC
        JP ASKLP
ASKEND  LD HL,(INPTR)
        LD (HL),0
        JP NL
SAFECHR CP 32
        JP C,NOTPRINT
        CP 127
        JP C,PUTC
NOTPRINT LD A,'.'
PUTC    LD E,A
        LD C,2
        JP BDOS
PRINT   LD C,9
        JP BDOS
NL      LD DE,CRLF
        JP PRINT
HEXBYTE PUSH AF
        RRCA
        RRCA
        RRCA
        RRCA
        CALL HEXDIG
        POP AF
HEXDIG  AND 0FH
        ADD A,'0'
        CP '9'+1
        JP C,PUTC
        ADD A,7
        JP PUTC
BYE     LD HL,DISCPKT
        LD BC,2
        CALL SENDALL
        JP CLEAN
BADARG  LD DE,ARGMSG
        JP ERROR
BADPKT  LD DE,PKTMSG
        JP ERROR
DNSERR  LD DE,DNSMSG
        JP ERROR
HELP    LD DE,HELPTXT
        CALL PRINT
        JP CLEAN
SUBFAIL LD DE,SUBERR
        JP ERROR
NOSOCK  LD DE,SOCKMSG
        JP ERROR
NETERR  LD DE,NETMSG
ERROR   CALL NLKEEP
        CALL PRINT
CLEAN   LD SP,STKTOP
        CALL WIPETX
        LD A,(HELD)
        OR A
        JP Z,EXIT
        LD A,(SOCKET)
        LD D,A
        LD E,1
        LD C,0FAH
        CALL BDOS
EXIT    LD C,0
        JP BDOS
WIPETX  XOR A
        LD HL,TXBODY
        LD B,0                 ; wipe first 256 bytes incl credentials
WIPE    LD (HL),A
        INC HL
        DJNZ WIPE
        LD HL,LINE
        LD B,121
WIPELN  LD (HL),A
        INC HL
        DJNZ WIPELN
        RET
NLKEEP  PUSH DE
        CALL NL
        POP DE
        RET

CONBODY DEFB 0,4,'M','Q','T','T',4,2,0,0,0,0
DISCPKT DEFB 0E0H,0
CRLF    DEFB 13,10,'$'
BANNER  DEFM 'MQTT 0.2 - Zapple-II'
        DEFB 13,10,'$'
ASKIP   DEFM 'Broker hostname or IPv4: $'
ASKPORT DEFM 'Port [1884]: $'
ASKMODE DEFM 'Subscribe/New only/Publish/Retain [S/N/P/R, S]: $'
ASKUSER DEFM 'Username (blank = anonymous): $'
ASKPASS DEFM 'Password (hidden): $'
ASKTOP  DEFM 'Topic: $'
ASKPAY  DEFM 'Message: $'
CONMSG  DEFM 'Connected.'
        DEFB 13,10,'$'
SUBMSG  DEFM 'Receiving (Esc or Ctrl-C to quit).'
        DEFB 13,10,'$'
PUBMSG  DEFM 'Publish sent (QoS 0).'
        DEFB 13,10,'$'
REFUSE  DEFM 'CONNACK rejected: 0x$'
ARGMSG  DEFM 'Invalid input.'
        DEFB 13,10,'$'
PKTMSG  DEFM 'Unexpected or malformed MQTT packet.'
        DEFB 13,10,'$'
DNSMSG  DEFM 'DNS lookup failed. Check resolver or use IPv4.'
        DEFB 13,10,'$'
RESMSG  DEFM 'Resolving hostname...'
        DEFB 13,10,'$'
HELPTXT DEFM 'MQTT [host [port [S|N|P|R]]]'
        DEFB 13,10
        DEFM 'S=subscribe, N=new messages only, P=publish,'
        DEFB 13,10
        DEFM 'R=publish retained. Default port 1884.'
        DEFB 13,10,'$'
SUBERR  DEFM 'Subscription rejected.'
        DEFB 13,10,'$'
SOCKMSG DEFM 'No free network socket.'
        DEFB 13,10,'$'
NETMSG  DEFM 'Network error or peer disconnected.'
        DEFB 13,10,'$'
ELLIPS  DEFM ' ...$'
HELD    DEFB 0
SOCKET  DEFB 0
IPADDR  DEFS 4
PORT    DEFW 0
MODE    DEFB 0
RETOPT  DEFB 0
HOSTPTR DEFW 0
ARGHOST DEFW 0
ARGPORT DEFW 0
ARGMODE DEFW 0
CMDTXT  DEFS 128
HIDE    DEFB 0
LINE    DEFS 121
LINLEN  DEFB 0
INPTR   DEFW 0
TAIL    DEFW 0
TXHEAD  DEFS 3
TXLEN   DEFW 0
TXPTR   DEFW 0
TXLEFT  DEFW 0
WAITCNT DEFW 0
RXTYPE  DEFB 0
REMAIN  DEFW 0
REMHI   DEFW 0
TOPLEFT DEFW 0
DISPLAY DEFW 0
RXPOS   DEFB 0
RXLEFT  DEFB 0
RXBUF   DEFS 16
WPAR    DEFS 3
NXP     DEFS 5
TXBODY  DEFS 256
        DEFS 256
STKTOP
