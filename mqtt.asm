; MQTT.COM v0.1 - Zapple-II / CP/M 2.2
; MQTT 3.1.1, QoS 0, clean session, plaintext TCP, interactive SUB/PUB.
; Numeric IPv4 only. Broker-assigned client ID. Keepalive zero.
; Uses resident BDOS F9/FA/FB/FC; no direct hardware access/reset.
; Udo Munk Z80ASM dialect, labels <= 8 characters.
; First-pass implementation; not yet tested on hardware.
BDOS    EQU 0005H
        ORG 0100H
START   LD SP,STKTOP
        XOR A
        LD (HELD),A
        LD (RXLEFT),A
        LD (RXPOS),A
        LD (HIDE),A
        LD DE,BANNER
        CALL PRINT
        LD DE,ASKIP
        CALL ASK
        LD HL,LINE
        LD IX,IPADDR
        LD B,4
IPLOOP  PUSH BC
        CALL GETNUM
        POP BC
        LD A,D
        OR A
        JP NZ,BADARG
        LD (IX+0),E
        INC IX
        DEC B
        JP Z,IPEND
        LD A,(HL)
        CP '.'
        JP NZ,BADARG
        INC HL
        JP IPLOOP
IPEND   LD A,(HL)
        OR A
        JP NZ,BADARG
        LD DE,ASKPORT
        CALL ASK
        LD DE,1884
        LD A,(LINE)
        OR A
        JP Z,PORTOK
        LD HL,LINE
        CALL GETNUM
        LD A,(HL)
        OR A
        JP NZ,BADARG
PORTOK  LD A,D
        OR E
        JP Z,BADARG
        LD (PORT),DE
        LD DE,ASKMODE
        CALL ASK
        LD A,(LINE)
        AND 0DFH
        CP 'S'
        JP Z,MODEOK
        CP 'P'
        JP NZ,BADARG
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
        ; CONNACK: 20 02 00 return-code.
        CALL GETHEAD
        CP 20H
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
INPUB   CALL BODYGET           ; big-endian topic length
        LD (TOPLEFT+1),A
        CALL BODYGET
        LD (TOPLEFT),A
        LD HL,(TOPLEFT)
        LD A,H
        OR L
        JP Z,BADPKT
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
PAYLOOP LD HL,(REMAIN)
        LD A,H
        OR L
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
DRAIN   LD HL,(REMAIN)
        LD A,H
        OR L
        JP Z,MSGEND
        CALL BODYGET
        JP DRAIN
MSGEND  CALL NL
        JP SUBLOOP
SUBACK  LD HL,(REMAIN)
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
        LD A,30H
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
; Read header, decode base-128 RL up to 65535. Reject oversized packets
; cleanly rather than wrap/truncate the length or lose synchronization.
GETHEAD CALL RXBYTE
        LD (RXTYPE),A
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
        CP 4                   ; 3rd digit may only be 0..3
        JP NC,TOOBIG
        RRCA
        RRCA
        LD HL,(REMAIN)
        OR H
        LD H,A
        LD (REMAIN),HL
HDONE   LD A,(RXTYPE)
        RET
BODYGET LD HL,(REMAIN)
        LD A,H
        OR L
        JP Z,BADPKT
        DEC HL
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
TOOBIG  LD DE,BIGMSG
        JP ERROR
SUBFAIL LD DE,SUBERR
        JP ERROR
NOSOCK  LD DE,SOCKMSG
        JP ERROR
NETERR  LD DE,NETMSG
ERROR   CALL NLKEEP
        CALL PRINT
CLEAN   LD SP,STKTOP
        XOR A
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
NLKEEP  PUSH DE
        CALL NL
        POP DE
        RET

CONBODY DEFB 0,4,'M','Q','T','T',4,2,0,0,0,0
DISCPKT DEFB 0E0H,0
CRLF    DEFB 13,10,'$'
BANNER  DEFM 'MQTT 0.1 - Zapple-II'
        DEFB 13,10,'$'
ASKIP   DEFM 'Broker IPv4: $'
ASKPORT DEFM 'Port [1884]: $'
ASKMODE DEFM 'Subscribe or Publish [S/P]: $'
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
BIGMSG  DEFM 'Packet exceeds 65535 bytes.'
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
