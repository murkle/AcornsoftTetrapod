ENTRY GameEntry
ORG &0E00
; =============================================================================
; TETRAPOD (Acornsoft, 1984 - Written by Nick Reeves)
; Annotated, modification-friendly source for BBC 6502 Web Assembler
; =============================================================================
; Target assembler: https://github.com/tobybuk/BBCMicro_6502WebCompiler
;
; Original DFS image files:
;   $.!BOOT    load &0000  exec &0000  len &002E  (*BASIC / CHAIN "TETRA")
;   $.TETRA    load &1900  exec &1900  len &0D00  (Mode 7 instructions viewer)
;   $.TETRAPO  load &1900  exec &8023  len &08EF  (Loader + ENVELOPE 1..10)
;   $.TETRA?   load &1E00  exec &421A  len &2493  (Game + disc relocator)
;
; Original $.TETRA? SHA-256:  d51f45c6eb9f1326f3d3eb372de582c942f0e26e63d7f1da76d1a61d40c0d202
; Runtime &0E00-&3219 SHA-256: d0221050f1db4e151168905b3abefb752ffd9c7ef5e4316fadaf8fd39ae262f5
; Runtime length:             &241A (9242 bytes)
; Runtime entry point:        GameEntry (&2333)
;
; BBC BASIC loader setup
; ----------------------
; These @basic statements are consumed by BBC 6502 Web Assembler's
; "Save boot disk..." / "Run in jsbeeb" generator and emit no 6502 bytes.
;
; Tetrapod runs at &0E00-&3219, which overlaps Acorn DFS workspace (&0E00-&18FF).
; The original $.TETRA? disc relocator calls OSBYTE &8C (*TAPE) before copying
; the game down to &0E00, and $.TETRAPO disables Escape (*FX200,3) and defines
; ENVELOPE 1..10 for OSWORD 7 sound effects.
; @basic *TAPE
; @basic *FX200,3
; @basic ENVELOPE1,1,1,1,63,1,64,1,40,0,0,0,40,0
; @basic ENVELOPE2,1,1,1,58,1,59,1,54,0,0,0,54,0
; @basic ENVELOPE3,1,1,1,53,1,54,1,68,0,0,0,68,0
; @basic ENVELOPE4,1,1,1,48,1,49,1,83,0,0,0,83,0
; @basic ENVELOPE5,1,1,1,43,1,44,1,97,0,0,0,97,0
; @basic ENVELOPE6,1,1,1,38,1,39,1,111,0,0,0,111,0
; @basic ENVELOPE7,1,1,1,33,1,34,1,126,0,0,0,126,0
; @basic ENVELOPE8,1,0,0,0,0,0,0,126,-2,-1,-1,126,106
; @basic ENVELOPE9,1,-4,-3,-2,12,12,12,126,-4,-2,-1,126,86
; @basic ENVELOPE10,1,-1,1,-1,3,6,3,4,-1,-3,-1,124,93
;
; MEMORY MAP & MODIFICATION NOTES
; -------------------------------
;   &0E00-&15FF  ShiftTable0..ShiftTable7 (8 x 256-byte page-aligned tables).
;                MUST remain page-aligned: DrawEntitySprite computes the high
;                byte as (>ShiftTable0) + shift.
;   &1600-&1BC3  SpriteBankType1..8 (36 bytes per frame; indexed via symbolic
;                SpriteBasePtrLo / SpriteBasePtrHi).
;   &1BC4-&1E89  Lookup tables, CollisionDispatchTable (45 entries),
;                EntityUpdateTable (9 entries), SoundBlock/Presets, VDU strings.
;   &1E8A-&2FF9  6502 game engine, IRQ1V handler, AI, collision & sprite blitter.
;   &2FFA-&2FFF  6 bytes padding before MODE 1 screen RAM.
;   &3000-&3219  One-shot startup payload (InitPage7Data copied to &0700,
;                InitPage6Data copied to &06B0, Mode 7 title VDU, and
;                CopyInitTablesAndShowTitle at &31F9).
;
; IMPORTANT - MODE 1 SCREEN RAM BOUNDARY (&3000):
;   During gameplay, Tetrapod switches to MODE 1, whose screen RAM occupies
;   &3000-&7FFF. Anything assembled at &3000 or above is overwritten once a game
;   starts! All resident game code/data MUST stay below &3000 (currently ends
;   at &2FF9, leaving 6 free bytes in &2FFA-&2FFF unless space is freed or
;   unused bytes like the 5-byte dead stub at &2F66-&2F6A are reclaimed).
;
; Internal code and data tables (collision handlers, entity update handlers,
; sprite banks, and VDU messages) use symbolic labels rather than hardcoded
; addresses, so normal bug-fix insertions/deletions safely shift later code.
;
; BUG FIXES APPLIED
; -----------------
; 1. Zero-page entity array overflow (slot &18 / 7th simultaneous bullet):
;    Widened l003c/l0054/l006c from 24 (&18) to 25 (&19) bytes and shifted
;    l0084..l0089 to &0087..&008C (still inside safe user zero page &00-&8F).
; 2. Swapped BCS targets in downward Y-sorted list search (c29e8 / c2a07):
;    Fixed &29FF (BCS c2a45) and &2A14 (BCS c29e8), preventing Y-list desync
;    and missed collisions on downward bullet spawns, and avoiding full-list
;    tail scans on every movement.
; 3. Poison Orb bullet-owner check (sub_c2f90):
;    Added AND #1 before BEQ c2fa3 so enemy bullets spawning on a Poison Orb
;    (with bit 1 "undrawn" set) do not falsely enrage it or decrement l002c.
; 4. Uninitialized player fire cooldown (InitWave):
;    Zeroed l0021 on wave start so startup RAM garbage / end-of-wave cooldown
;    cannot delay the player's first shot.
; 5. Missing LDA l0026 after StepPRNG (UpdateEntityType7And8):
;    Loaded l0026 before EOR user_via_t1c_h (matching UpdateEntityType6) so
;    Red Devils and Poison Orbs use a full random byte instead of &00/&08.
; 6. CalcAngleBetweenEntities (0,0) out-of-bounds table read:
;    Guarded l0084 == 0 before division so (dx=0,dy=0) no longer reads past
;    the 33-byte AtanLookupTable into CollisionDispatchTable.
; 7. Score rollover at 100,000 (c257d):
;    Draws blank glyph (&A0) when remaining score digits reach 0, preventing
;    stale 9999 digits from lingering on the HUD after wrapping past 99990.
; 8. Multiple lizards targeting the same enemy (c2fae):
;    Only updates l044b[target] if this lizard owned it, and hands ownership
;    to any other active lizard still chasing that target before falling back
;    to the player (1).
; 9. Resident RAM headroom below MODE 1 screen RAM (&3000):
;    Moved one-shot startup routine InitSystemAndTitle (105 bytes) into the
;    disposable &3000+ startup area alongside CopyInitTablesAndShowTitle,
;    removed unreachable 5-byte dead stub (&2F66), and added FILL &3000-*,0
;    as an automatic overflow guard before InitPage7Data.
; =============================================================================

; -----------------------------------------------------------------------------
; BBC MOS, hardware & workspace constants
; -----------------------------------------------------------------------------
; Constants
osbyte_acknowledge_escape               = 126
osbyte_flush_buffer_class               = 15
osbyte_inkey                            = 129
osbyte_read_adc_or_get_buffer_status    = 128
osbyte_set_cursor_editing               = 4
osword_sound                            = 7

; Memory locations
l0000           = &0000
l0001           = &0001
l0002           = &0002
l0003           = &0003
l0004           = &0004
l0005           = &0005
l0006           = &0006
l0007           = &0007
l0008           = &0008
l0009           = &0009
l000a           = &000A
l000b           = &000B
l000c           = &000C
l000d           = &000D
l000e           = &000E
l000f           = &000F
l0010           = &0010
l0011           = &0011
l0012           = &0012
l0013           = &0013
l0014           = &0014
l0015           = &0015
l0016           = &0016
l0017           = &0017
l0018           = &0018
l0019           = &0019
l001a           = &001A
l001b           = &001B
l001c           = &001C
l001d           = &001D
l001e           = &001E
l001f           = &001F
l0020           = &0020
l0021           = &0021
l0022           = &0022
l0023           = &0023
l0024           = &0024
l0025           = &0025
l0026           = &0026
l0027           = &0027
l0028           = &0028
l0029           = &0029
l002a           = &002A
l002b           = &002B
l002c           = &002C
l002d           = &002D
l002e           = &002E
l002f           = &002F
l0030           = &0030
l0031           = &0031
l0032           = &0032
l0033           = &0033
l0034           = &0034
l0035           = &0035
l0036           = &0036
l0037           = &0037
l0038           = &0038
l0039           = &0039
l003a           = &003A
l003b           = &003B                     ; saved Y in PlaySoundPreset, and l003c - 1
l003c           = &003C                     ; Y-list prev[0..24]  (&003C-&0054, 25 bytes)
l0054           = &0055                     ; FIX: Y-list next[0..24] (&0055-&006D, 25 bytes; was &0054)
l0055           = l0054 + 1                 ; FIX: next[1] / next[X+1] (&0056; was &0055)
l0056           = l0054 + 2                 ; FIX: next[2]             (&0057; was &0056)
l006c           = &006E                     ; FIX: entity type[0..24] (&006E-&0086, 25 bytes; was &006C)
l006d           = l006c + 1                 ; FIX: type[1] (player)    (&006F; was &006D)
l0084           = &0087                     ; FIX: scratch 0 / ptr lo  (&0087; was &0084)
l0085           = &0088                     ; FIX: scratch 1 / ptr hi  (&0088; was &0085)
l0086           = &0089                     ; FIX: scratch 2           (&0089; was &0086)
l0087           = &008A                     ; FIX: scratch 3           (&008A; was &0087)
l0088           = &008B                     ; FIX: scratch 4           (&008B; was &0088)
l0089           = &008C                     ; FIX: scratch 5           (&008C; was &0089)
irq1v           = &0204
l0400           = &0400
l0419           = &0419
l0432           = &0432
l044a           = &044A
l044b           = &044B
l0464           = &0464
l047d           = &047D
l047e           = &047E
l0496           = &0496
l0497           = &0497
l04af           = &04AF
l04c8           = &04C8
l04c9           = &04C9
l04d0           = &04D0
l04d1           = &04D1
l04d8           = &04D8
l04e8           = &04E8
l0558           = &0558
l0571           = &0571
l058a           = &058A
l05a3           = &05A3
l05bc           = &05BC
l05bd           = &05BD
l05d5           = &05D5
l05ee           = &05EE
l05ef           = &05EF
l0607           = &0607
l0608           = &0608
l0620           = &0620
l0639           = &0639
l063a           = &063A
l0652           = &0652
l0653           = &0653
l06b0           = &06B0
l06b8           = &06B8
l06d8           = &06D8
l06e0           = &06E0
l0700           = &0700
l07b0           = &07B0
l07b8           = &07B8
l07d8           = &07D8
l07e0           = &07E0
system_via_ifr  = &FE4D
user_via_t1c_l  = &FE64
user_via_t1c_h  = &FE65
user_via_t1l_l  = &FE66
user_via_t2c_l  = &FE68
user_via_t2c_h  = &FE69
user_via_acr    = &FE6B
user_via_ifr    = &FE6D
user_via_ier    = &FE6E
osrdch          = &FFE0
oswrch          = &FFEE
osword          = &FFF1
osbyte          = &FFF4
lffff           = &FFFF


; -----------------------------------------------------------------------------
; Game image (&0E00-&3219)
; -----------------------------------------------------------------------------
; ShiftTable0..ShiftTable7 start directly at ORG &0E00 (page-aligned).

ShiftTable0:
    EQUB   0,   1,   2,   3,   4,   5,   6,   7,   8,   9, &0A, &0B, &0C, &0D, &0E, &0F  ; &0E00: 00 01 02...
    EQUB &10, &11, &12, &13, &14, &15, &16, &17, &18, &19, &1A, &1B, &1C, &1D, &1E, &1F  ; &0E10: 10 11 12...
    EQUB &20, &21, &22, &23, &24, &25, &26, &27, &28, &29, &2A, &2B, &2C, &2D, &2E, &2F  ; &0E20: 20 21 22...
    EQUB &30, &31, &32, &33, &34, &35, &36, &37, &38, &39, &3A, &3B, &3C, &3D, &3E, &3F  ; &0E30: 30 31 32...
    EQUB &40, &41, &42, &43, &44, &45, &46, &47, &48, &49, &4A, &4B, &4C, &4D, &4E, &4F  ; &0E40: 40 41 42...
    EQUB &50, &51, &52, &53, &54, &55, &56, &57, &58, &59, &5A, &5B, &5C, &5D, &5E, &5F  ; &0E50: 50 51 52...
    EQUB &60, &61, &62, &63, &64, &65, &66, &67, &68, &69, &6A, &6B, &6C, &6D, &6E, &6F  ; &0E60: 60 61 62...
    EQUB &70, &71, &72, &73, &74, &75, &76, &77, &78, &79, &7A, &7B, &7C, &7D, &7E, &7F  ; &0E70: 70 71 72...
    EQUB &80, &81, &82, &83, &84, &85, &86, &87, &88, &89, &8A, &8B, &8C, &8D, &8E, &8F  ; &0E80: 80 81 82...
    EQUB &90, &91, &92, &93, &94, &95, &96, &97, &98, &99, &9A, &9B, &9C, &9D, &9E, &9F  ; &0E90: 90 91 92...
    EQUB &A0, &A1, &A2, &A3, &A4, &A5, &A6, &A7, &A8, &A9, &AA, &AB, &AC, &AD, &AE, &AF  ; &0EA0: A0 A1 A2...
    EQUB &B0, &B1, &B2, &B3, &B4, &B5, &B6, &B7, &B8, &B9, &BA, &BB, &BC, &BD, &BE, &BF  ; &0EB0: B0 B1 B2...
    EQUB &C0, &C1, &C2, &C3, &C4, &C5, &C6, &C7, &C8, &C9, &CA, &CB, &CC, &CD, &CE, &CF  ; &0EC0: C0 C1 C2...
    EQUB &D0, &D1, &D2, &D3, &D4, &D5, &D6, &D7, &D8, &D9, &DA, &DB, &DC, &DD, &DE, &DF  ; &0ED0: D0 D1 D2...
    EQUB &E0, &E1, &E2, &E3, &E4, &E5, &E6, &E7, &E8, &E9, &EA, &EB, &EC, &ED, &EE, &EF  ; &0EE0: E0 E1 E2...
    EQUB &F0, &F1, &F2, &F3, &F4, &F5, &F6, &F7, &F8, &F9, &FA, &FB, &FC, &FD, &FE, &FF  ; &0EF0: F0 F1 F2...
ShiftTable1:
    EQUB   0,   8,   4, &0C,   2, &0A,   6, &0E,   1,   9,   5, &0D,   3, &0B,   7, &0F  ; &0F00: 00 08 04...
    EQUB &80, &88, &84, &8C, &82, &8A, &86, &8E, &81, &89, &85, &8D, &83, &8B, &87, &8F  ; &0F10: 80 88 84...
    EQUB &40, &48, &44, &4C, &42, &4A, &46, &4E, &41, &49, &45, &4D, &43, &4B, &47, &4F  ; &0F20: 40 48 44...
    EQUB &C0, &C8, &C4, &CC, &C2, &CA, &C6, &CE, &C1, &C9, &C5, &CD, &C3, &CB, &C7, &CF  ; &0F30: C0 C8 C4...
    EQUB &20, &28, &24, &2C, &22, &2A, &26, &2E, &21, &29, &25, &2D, &23, &2B, &27, &2F  ; &0F40: 20 28 24...
    EQUB &A0, &A8, &A4, &AC, &A2, &AA, &A6, &AE, &A1, &A9, &A5, &AD, &A3, &AB, &A7, &AF  ; &0F50: A0 A8 A4...
    EQUB &60, &68, &64, &6C, &62, &6A, &66, &6E, &61, &69, &65, &6D, &63, &6B, &67, &6F  ; &0F60: 60 68 64...
    EQUB &E0, &E8, &E4, &EC, &E2, &EA, &E6, &EE, &E1, &E9, &E5, &ED, &E3, &EB, &E7, &EF  ; &0F70: E0 E8 E4...
    EQUB &10, &18, &14, &1C, &12, &1A, &16, &1E, &11, &19, &15, &1D, &13, &1B, &17, &1F  ; &0F80: 10 18 14...
    EQUB &90, &98, &94, &9C, &92, &9A, &96, &9E, &91, &99, &95, &9D, &93, &9B, &97, &9F  ; &0F90: 90 98 94...
    EQUB &50, &58, &54, &5C, &52, &5A, &56, &5E, &51, &59, &55, &5D, &53, &5B, &57, &5F  ; &0FA0: 50 58 54...
    EQUB &D0, &D8, &D4, &DC, &D2, &DA, &D6, &DE, &D1, &D9, &D5, &DD, &D3, &DB, &D7, &DF  ; &0FB0: D0 D8 D4...
    EQUB &30, &38, &34, &3C, &32, &3A, &36, &3E, &31, &39, &35, &3D, &33, &3B, &37, &3F  ; &0FC0: 30 38 34...
    EQUB &B0, &B8, &B4, &BC, &B2, &BA, &B6, &BE, &B1, &B9, &B5, &BD, &B3, &BB, &B7, &BF  ; &0FD0: B0 B8 B4...
    EQUB &70, &78, &74, &7C, &72, &7A, &76, &7E, &71, &79, &75, &7D, &73, &7B, &77, &7F  ; &0FE0: 70 78 74...
    EQUB &F0, &F8, &F4, &FC, &F2, &FA, &F6, &FE, &F1, &F9, &F5, &FD, &F3, &FB, &F7, &FF  ; &0FF0: F0 F8 F4...
ShiftTable2:
    EQUB   0,   8,   1,   9,   2, &0A,   3, &0B,   4, &0C,   5, &0D,   6, &0E,   7, &0F  ; &1000: 00 08 01...
    EQUB &80, &88, &81, &89, &82, &8A, &83, &8B, &84, &8C, &85, &8D, &86, &8E, &87, &8F  ; &1010: 80 88 81...
    EQUB &10, &18, &11, &19, &12, &1A, &13, &1B, &14, &1C, &15, &1D, &16, &1E, &17, &1F  ; &1020: 10 18 11...
    EQUB &90, &98, &91, &99, &92, &9A, &93, &9B, &94, &9C, &95, &9D, &96, &9E, &97, &9F  ; &1030: 90 98 91...
    EQUB &20, &28, &21, &29, &22, &2A, &23, &2B, &24, &2C, &25, &2D, &26, &2E, &27, &2F  ; &1040: 20 28 21...
    EQUB &A0, &A8, &A1, &A9, &A2, &AA, &A3, &AB, &A4, &AC, &A5, &AD, &A6, &AE, &A7, &AF  ; &1050: A0 A8 A1...
    EQUB &30, &38, &31, &39, &32, &3A, &33, &3B, &34, &3C, &35, &3D, &36, &3E, &37, &3F  ; &1060: 30 38 31...
    EQUB &B0, &B8, &B1, &B9, &B2, &BA, &B3, &BB, &B4, &BC, &B5, &BD, &B6, &BE, &B7, &BF  ; &1070: B0 B8 B1...
    EQUB &40, &48, &41, &49, &42, &4A, &43, &4B, &44, &4C, &45, &4D, &46, &4E, &47, &4F  ; &1080: 40 48 41...
    EQUB &C0, &C8, &C1, &C9, &C2, &CA, &C3, &CB, &C4, &CC, &C5, &CD, &C6, &CE, &C7, &CF  ; &1090: C0 C8 C1...
    EQUB &50, &58, &51, &59, &52, &5A, &53, &5B, &54, &5C, &55, &5D, &56, &5E, &57, &5F  ; &10A0: 50 58 51...
    EQUB &D0, &D8, &D1, &D9, &D2, &DA, &D3, &DB, &D4, &DC, &D5, &DD, &D6, &DE, &D7, &DF  ; &10B0: D0 D8 D1...
    EQUB &60, &68, &61, &69, &62, &6A, &63, &6B, &64, &6C, &65, &6D, &66, &6E, &67, &6F  ; &10C0: 60 68 61...
    EQUB &E0, &E8, &E1, &E9, &E2, &EA, &E3, &EB, &E4, &EC, &E5, &ED, &E6, &EE, &E7, &EF  ; &10D0: E0 E8 E1...
    EQUB &70, &78, &71, &79, &72, &7A, &73, &7B, &74, &7C, &75, &7D, &76, &7E, &77, &7F  ; &10E0: 70 78 71...
    EQUB &F0, &F8, &F1, &F9, &F2, &FA, &F3, &FB, &F4, &FC, &F5, &FD, &F6, &FE, &F7, &FF  ; &10F0: F0 F8 F1...
ShiftTable3:
    EQUB   0,   4,   2,   6,   1,   5,   3,   7,   8, &0C, &0A, &0E,   9, &0D, &0B, &0F  ; &1100: 00 04 02...
    EQUB &40, &44, &42, &46, &41, &45, &43, &47, &48, &4C, &4A, &4E, &49, &4D, &4B, &4F  ; &1110: 40 44 42...
    EQUB &20, &24, &22, &26, &21, &25, &23, &27, &28, &2C, &2A, &2E, &29, &2D, &2B, &2F  ; &1120: 20 24 22...
    EQUB &60, &64, &62, &66, &61, &65, &63, &67, &68, &6C, &6A, &6E, &69, &6D, &6B, &6F  ; &1130: 60 64 62...
    EQUB &10, &14, &12, &16, &11, &15, &13, &17, &18, &1C, &1A, &1E, &19, &1D, &1B, &1F  ; &1140: 10 14 12...
    EQUB &50, &54, &52, &56, &51, &55, &53, &57, &58, &5C, &5A, &5E, &59, &5D, &5B, &5F  ; &1150: 50 54 52...
    EQUB &30, &34, &32, &36, &31, &35, &33, &37, &38, &3C, &3A, &3E, &39, &3D, &3B, &3F  ; &1160: 30 34 32...
    EQUB &70, &74, &72, &76, &71, &75, &73, &77, &78, &7C, &7A, &7E, &79, &7D, &7B, &7F  ; &1170: 70 74 72...
    EQUB &80, &84, &82, &86, &81, &85, &83, &87, &88, &8C, &8A, &8E, &89, &8D, &8B, &8F  ; &1180: 80 84 82...
    EQUB &C0, &C4, &C2, &C6, &C1, &C5, &C3, &C7, &C8, &CC, &CA, &CE, &C9, &CD, &CB, &CF  ; &1190: C0 C4 C2...
    EQUB &A0, &A4, &A2, &A6, &A1, &A5, &A3, &A7, &A8, &AC, &AA, &AE, &A9, &AD, &AB, &AF  ; &11A0: A0 A4 A2...
    EQUB &E0, &E4, &E2, &E6, &E1, &E5, &E3, &E7, &E8, &EC, &EA, &EE, &E9, &ED, &EB, &EF  ; &11B0: E0 E4 E2...
    EQUB &90, &94, &92, &96, &91, &95, &93, &97, &98, &9C, &9A, &9E, &99, &9D, &9B, &9F  ; &11C0: 90 94 92...
    EQUB &D0, &D4, &D2, &D6, &D1, &D5, &D3, &D7, &D8, &DC, &DA, &DE, &D9, &DD, &DB, &DF  ; &11D0: D0 D4 D2...
    EQUB &B0, &B4, &B2, &B6, &B1, &B5, &B3, &B7, &B8, &BC, &BA, &BE, &B9, &BD, &BB, &BF  ; &11E0: B0 B4 B2...
    EQUB &F0, &F4, &F2, &F6, &F1, &F5, &F3, &F7, &F8, &FC, &FA, &FE, &F9, &FD, &FB, &FF  ; &11F0: F0 F4 F2...
ShiftTable4:
    EQUB   0,   4,   8, &0C,   1,   5,   9, &0D,   2,   6, &0A, &0E,   3,   7, &0B, &0F  ; &1200: 00 04 08...
    EQUB &40, &44, &48, &4C, &41, &45, &49, &4D, &42, &46, &4A, &4E, &43, &47, &4B, &4F  ; &1210: 40 44 48...
    EQUB &80, &84, &88, &8C, &81, &85, &89, &8D, &82, &86, &8A, &8E, &83, &87, &8B, &8F  ; &1220: 80 84 88...
    EQUB &C0, &C4, &C8, &CC, &C1, &C5, &C9, &CD, &C2, &C6, &CA, &CE, &C3, &C7, &CB, &CF  ; &1230: C0 C4 C8...
    EQUB &10, &14, &18, &1C, &11, &15, &19, &1D, &12, &16, &1A, &1E, &13, &17, &1B, &1F  ; &1240: 10 14 18...
    EQUB &50, &54, &58, &5C, &51, &55, &59, &5D, &52, &56, &5A, &5E, &53, &57, &5B, &5F  ; &1250: 50 54 58...
    EQUB &90, &94, &98, &9C, &91, &95, &99, &9D, &92, &96, &9A, &9E, &93, &97, &9B, &9F  ; &1260: 90 94 98...
    EQUB &D0, &D4, &D8, &DC, &D1, &D5, &D9, &DD, &D2, &D6, &DA, &DE, &D3, &D7, &DB, &DF  ; &1270: D0 D4 D8...
    EQUB &20, &24, &28, &2C, &21, &25, &29, &2D, &22, &26, &2A, &2E, &23, &27, &2B, &2F  ; &1280: 20 24 28...
    EQUB &60, &64, &68, &6C, &61, &65, &69, &6D, &62, &66, &6A, &6E, &63, &67, &6B, &6F  ; &1290: 60 64 68...
    EQUB &A0, &A4, &A8, &AC, &A1, &A5, &A9, &AD, &A2, &A6, &AA, &AE, &A3, &A7, &AB, &AF  ; &12A0: A0 A4 A8...
    EQUB &E0, &E4, &E8, &EC, &E1, &E5, &E9, &ED, &E2, &E6, &EA, &EE, &E3, &E7, &EB, &EF  ; &12B0: E0 E4 E8...
    EQUB &30, &34, &38, &3C, &31, &35, &39, &3D, &32, &36, &3A, &3E, &33, &37, &3B, &3F  ; &12C0: 30 34 38...
    EQUB &70, &74, &78, &7C, &71, &75, &79, &7D, &72, &76, &7A, &7E, &73, &77, &7B, &7F  ; &12D0: 70 74 78...
    EQUB &B0, &B4, &B8, &BC, &B1, &B5, &B9, &BD, &B2, &B6, &BA, &BE, &B3, &B7, &BB, &BF  ; &12E0: B0 B4 B8...
    EQUB &F0, &F4, &F8, &FC, &F1, &F5, &F9, &FD, &F2, &F6, &FA, &FE, &F3, &F7, &FB, &FF  ; &12F0: F0 F4 F8...
ShiftTable5:
    EQUB   0,   2,   1,   3,   8, &0A,   9, &0B,   4,   6,   5,   7, &0C, &0E, &0D, &0F  ; &1300: 00 02 01...
    EQUB &20, &22, &21, &23, &28, &2A, &29, &2B, &24, &26, &25, &27, &2C, &2E, &2D, &2F  ; &1310: 20 22 21...
    EQUB &10, &12, &11, &13, &18, &1A, &19, &1B, &14, &16, &15, &17, &1C, &1E, &1D, &1F  ; &1320: 10 12 11...
    EQUB &30, &32, &31, &33, &38, &3A, &39, &3B, &34, &36, &35, &37, &3C, &3E, &3D, &3F  ; &1330: 30 32 31...
    EQUB &80, &82, &81, &83, &88, &8A, &89, &8B, &84, &86, &85, &87, &8C, &8E, &8D, &8F  ; &1340: 80 82 81...
    EQUB &A0, &A2, &A1, &A3, &A8, &AA, &A9, &AB, &A4, &A6, &A5, &A7, &AC, &AE, &AD, &AF  ; &1350: A0 A2 A1...
    EQUB &90, &92, &91, &93, &98, &9A, &99, &9B, &94, &96, &95, &97, &9C, &9E, &9D, &9F  ; &1360: 90 92 91...
    EQUB &B0, &B2, &B1, &B3, &B8, &BA, &B9, &BB, &B4, &B6, &B5, &B7, &BC, &BE, &BD, &BF  ; &1370: B0 B2 B1...
    EQUB &40, &42, &41, &43, &48, &4A, &49, &4B, &44, &46, &45, &47, &4C, &4E, &4D, &4F  ; &1380: 40 42 41...
    EQUB &60, &62, &61, &63, &68, &6A, &69, &6B, &64, &66, &65, &67, &6C, &6E, &6D, &6F  ; &1390: 60 62 61...
    EQUB &50, &52, &51, &53, &58, &5A, &59, &5B, &54, &56, &55, &57, &5C, &5E, &5D, &5F  ; &13A0: 50 52 51...
    EQUB &70, &72, &71, &73, &78, &7A, &79, &7B, &74, &76, &75, &77, &7C, &7E, &7D, &7F  ; &13B0: 70 72 71...
    EQUB &C0, &C2, &C1, &C3, &C8, &CA, &C9, &CB, &C4, &C6, &C5, &C7, &CC, &CE, &CD, &CF  ; &13C0: C0 C2 C1...
    EQUB &E0, &E2, &E1, &E3, &E8, &EA, &E9, &EB, &E4, &E6, &E5, &E7, &EC, &EE, &ED, &EF  ; &13D0: E0 E2 E1...
    EQUB &D0, &D2, &D1, &D3, &D8, &DA, &D9, &DB, &D4, &D6, &D5, &D7, &DC, &DE, &DD, &DF  ; &13E0: D0 D2 D1...
    EQUB &F0, &F2, &F1, &F3, &F8, &FA, &F9, &FB, &F4, &F6, &F5, &F7, &FC, &FE, &FD, &FF  ; &13F0: F0 F2 F1...
ShiftTable6:
    EQUB   0,   2,   4,   6,   8, &0A, &0C, &0E,   1,   3,   5,   7,   9, &0B, &0D, &0F  ; &1400: 00 02 04...
    EQUB &20, &22, &24, &26, &28, &2A, &2C, &2E, &21, &23, &25, &27, &29, &2B, &2D, &2F  ; &1410: 20 22 24...
    EQUB &40, &42, &44, &46, &48, &4A, &4C, &4E, &41, &43, &45, &47, &49, &4B, &4D, &4F  ; &1420: 40 42 44...
    EQUB &60, &62, &64, &66, &68, &6A, &6C, &6E, &61, &63, &65, &67, &69, &6B, &6D, &6F  ; &1430: 60 62 64...
    EQUB &80, &82, &84, &86, &88, &8A, &8C, &8E, &81, &83, &85, &87, &89, &8B, &8D, &8F  ; &1440: 80 82 84...
    EQUB &A0, &A2, &A4, &A6, &A8, &AA, &AC, &AE, &A1, &A3, &A5, &A7, &A9, &AB, &AD, &AF  ; &1450: A0 A2 A4...
    EQUB &C0, &C2, &C4, &C6, &C8, &CA, &CC, &CE, &C1, &C3, &C5, &C7, &C9, &CB, &CD, &CF  ; &1460: C0 C2 C4...
    EQUB &E0, &E2, &E4, &E6, &E8, &EA, &EC, &EE, &E1, &E3, &E5, &E7, &E9, &EB, &ED, &EF  ; &1470: E0 E2 E4...
    EQUB &10, &12, &14, &16, &18, &1A, &1C, &1E, &11, &13, &15, &17, &19, &1B, &1D, &1F  ; &1480: 10 12 14...
    EQUB &30, &32, &34, &36, &38, &3A, &3C, &3E, &31, &33, &35, &37, &39, &3B, &3D, &3F  ; &1490: 30 32 34...
    EQUB &50, &52, &54, &56, &58, &5A, &5C, &5E, &51, &53, &55, &57, &59, &5B, &5D, &5F  ; &14A0: 50 52 54...
    EQUB &70, &72, &74, &76, &78, &7A, &7C, &7E, &71, &73, &75, &77, &79, &7B, &7D, &7F  ; &14B0: 70 72 74...
    EQUB &90, &92, &94, &96, &98, &9A, &9C, &9E, &91, &93, &95, &97, &99, &9B, &9D, &9F  ; &14C0: 90 92 94...
    EQUB &B0, &B2, &B4, &B6, &B8, &BA, &BC, &BE, &B1, &B3, &B5, &B7, &B9, &BB, &BD, &BF  ; &14D0: B0 B2 B4...
    EQUB &D0, &D2, &D4, &D6, &D8, &DA, &DC, &DE, &D1, &D3, &D5, &D7, &D9, &DB, &DD, &DF  ; &14E0: D0 D2 D4...
    EQUB &F0, &F2, &F4, &F6, &F8, &FA, &FC, &FE, &F1, &F3, &F5, &F7, &F9, &FB, &FD, &FF  ; &14F0: F0 F2 F4...
ShiftTable7:
    EQUB   0,   1,   8,   9,   4,   5, &0C, &0D,   2,   3, &0A, &0B,   6,   7, &0E, &0F  ; &1500: 00 01 08...
    EQUB &10, &11, &18, &19, &14, &15, &1C, &1D, &12, &13, &1A, &1B, &16, &17, &1E, &1F  ; &1510: 10 11 18...
    EQUB &80, &81, &88, &89, &84, &85, &8C, &8D, &82, &83, &8A, &8B, &86, &87, &8E, &8F  ; &1520: 80 81 88...
    EQUB &90, &91, &98, &99, &94, &95, &9C, &9D, &92, &93, &9A, &9B, &96, &97, &9E, &9F  ; &1530: 90 91 98...
    EQUB &40, &41, &48, &49, &44, &45, &4C, &4D, &42, &43, &4A, &4B, &46, &47, &4E, &4F  ; &1540: 40 41 48...
    EQUB &50, &51, &58, &59, &54, &55, &5C, &5D, &52, &53, &5A, &5B, &56, &57, &5E, &5F  ; &1550: 50 51 58...
    EQUB &C0, &C1, &C8, &C9, &C4, &C5, &CC, &CD, &C2, &C3, &CA, &CB, &C6, &C7, &CE, &CF  ; &1560: C0 C1 C8...
    EQUB &D0, &D1, &D8, &D9, &D4, &D5, &DC, &DD, &D2, &D3, &DA, &DB, &D6, &D7, &DE, &DF  ; &1570: D0 D1 D8...
    EQUB &20, &21, &28, &29, &24, &25, &2C, &2D, &22, &23, &2A, &2B, &26, &27, &2E, &2F  ; &1580: 20 21 28...
    EQUB &30, &31, &38, &39, &34, &35, &3C, &3D, &32, &33, &3A, &3B, &36, &37, &3E, &3F  ; &1590: 30 31 38...
    EQUB &A0, &A1, &A8, &A9, &A4, &A5, &AC, &AD, &A2, &A3, &AA, &AB, &A6, &A7, &AE, &AF  ; &15A0: A0 A1 A8...
    EQUB &B0, &B1, &B8, &B9, &B4, &B5, &BC, &BD, &B2, &B3, &BA, &BB, &B6, &B7, &BE, &BF  ; &15B0: B0 B1 B8...
    EQUB &60, &61, &68, &69, &64, &65, &6C, &6D, &62, &63, &6A, &6B, &66, &67, &6E, &6F  ; &15C0: 60 61 68...
    EQUB &70, &71, &78, &79, &74, &75, &7C, &7D, &72, &73, &7A, &7B, &76, &77, &7E, &7F  ; &15D0: 70 71 78...
    EQUB &E0, &E1, &E8, &E9, &E4, &E5, &EC, &ED, &E2, &E3, &EA, &EB, &E6, &E7, &EE, &EF  ; &15E0: E0 E1 E8...
    EQUB &F0, &F1, &F8, &F9, &F4, &F5, &FC, &FD, &F2, &F3, &FA, &FB, &F6, &F7, &FE, &FF  ; &15F0: F0 F1 F8...
SpriteBankType1:
    EQUB   0, &F3,   0, &33, &F3, &C0, &73, &F3, &E2, &73, &F3, &E2  ; &1600: 00 F3 00...
    EQUB &F3, &F3, &F3, &F3, &F3, &F3, &F3, &F3, &F3, &F3, &F3, &F3  ; &160C: F3 F3 F3...
    EQUB &73, &F3, &E2, &73, &F3, &E2, &33, &F3, &C0,   0, &F3,   0  ; &1618: 73 F3 E2...
    EQUB   0, &F9,   0, &31, &F9, &C8, &71, &F9, &E8, &73, &F3, &E2  ; &1624: 00 F9 00...
    EQUB &F3, &F3, &F3, &F3, &F3, &F3, &F3, &F3, &F3, &F3, &F3, &F3  ; &1630: F3 F3 F3...
    EQUB &76, &F6, &E6, &76, &F6, &E6, &32, &F6, &C4,   0, &F6,   0  ; &163C: 76 F6 E6...
    EQUB   0, &FC,   0, &30, &FC, &CC, &71, &F9, &EC, &71, &F9, &E8  ; &1648: 00 FC 00...
    EQUB &F3, &F3, &F9, &F3, &F3, &F3, &F7, &F3, &F3, &F6, &F6, &F3  ; &1654: F3 F3 F9...
    EQUB &76, &F6, &E6, &74, &FE, &E6, &30, &FC, &CC,   0, &FC,   0  ; &1660: 76 F6 E6...
    EQUB   0, &F6,   0, &30, &FE, &C4, &71, &FC, &EE, &71, &F8, &EC  ; &166C: 00 F6 00...
    EQUB &F3, &F9, &F8, &F7, &F3, &F9, &F6, &F3, &F3, &FE, &F6, &F3  ; &1678: F3 F9 F8...
    EQUB &74, &FE, &E6, &70, &FC, &EE, &31, &F8, &CC,   0, &F9,   0  ; &1684: 74 FE E6...
    EQUB   0, &F3,   0, &30, &F7, &C0, &70, &FE, &E2, &71, &FC, &EE  ; &1690: 00 F3 00...
    EQUB &F3, &F8, &FC, &F7, &F3, &FC, &FE, &F3, &F1, &FC, &FF, &F3  ; &169C: F3 F8 FC...
    EQUB &70, &FC, &E6, &73, &FC, &EE, &33, &F1, &CC,   0, &F3,   0  ; &16A8: 70 FC E6...
    EQUB   0, &F1,   0, &30, &F7, &C8, &70, &FF, &E0, &73, &FC, &E2  ; &16B4: 00 F1 00...
    EQUB &F7, &F8, &FF, &FE, &F1, &FC, &FC, &F7, &F8, &F0, &FE, &F1  ; &16C0: F7 F8 FF...
    EQUB &73, &FC, &E6, &77, &F0, &EE, &32, &F3, &CC,   0, &F7,   0  ; &16CC: 73 FC E6...
    EQUB   0, &F0,   0, &30, &F3, &CC, &70, &FF, &E8, &73, &FE, &E0  ; &16D8: 00 F0 00...
    EQUB &FF, &F0, &F7, &FC, &F1, &FF, &F0, &FF, &FC, &F3, &FE, &F0  ; &16E4: FF F0 F7...
    EQUB &77, &F8, &E2, &76, &F0, &EE, &30, &F7, &CC,   0, &FF,   0  ; &16F0: 77 F8 E2...
    EQUB   0, &F0,   0, &30, &F0, &CC, &71, &FF, &EE, &77, &FF, &E0  ; &16FC: 00 F0 00...
    EQUB &FE, &F0, &F0, &F0, &F0, &FF, &F1, &FF, &FF, &FF, &FF, &F0  ; &1708: FE F0 F0...
    EQUB &76, &F0, &E0, &70, &F0, &EE, &31, &FF, &CC,   0, &FF,   0  ; &1714: 76 F0 E0...
    EQUB   0, &F0,   0, &30, &F0, &C0, &77, &FF, &EE, &77, &FF, &EE  ; &1720: 00 F0 00...
    EQUB &F0, &F0, &F0, &F0, &F0, &F0, &FF, &FF, &FF, &FF, &FF, &FF  ; &172C: F0 F0 F0...
    EQUB &70, &F0, &E0, &70, &F0, &E0, &33, &FF, &CC,   0, &FF,   0  ; &1738: 70 F0 E0...
SpriteBankType2:
    EQUB   0,   0,   0, &C0,   0,   0, &F0, &33, &88, &30, &E6,   0  ; &1744: 00 00 00...
    EQUB &10, &C0,   0, &FF, &E0,   0,   0, &70, &FF,   0, &30, &C3  ; &1750: 10 C0 00...
    EQUB   0, &76, &C3, &11, &DC, &E1,   0,   1, &78,   0,   1, &2C  ; &175C: 00 76 C3...
    EQUB &C0,   0,   0, &E0,   0,   0, &70,   0,   0, &30, &F7, &88  ; &1768: C0 00 00...
    EQUB &10, &C0, &88, &33, &E0, &88, &EE, &70, &88,   0, &30, &C3  ; &1774: 10 C0 88...
    EQUB   0, &32, &C3,   0, &76, &E1,   0, &45, &78,   0, &45, &2C  ; &1780: 00 32 C3...
    EQUB &60, &44,   0, &60, &44,   0, &30, &44,   0, &30, &C4, &44  ; &178C: 60 44 00...
    EQUB &10, &C0, &44, &11, &E0, &CC, &33, &70, &88, &22, &30, &C3  ; &1798: 10 C0 44...
    EQUB &22, &32, &C3,   0, &32, &E1,   0, &23, &78,   0, &23, &2C  ; &17A4: 22 32 C3...
    EQUB &C0, &22,   0, &E0, &22,   0, &70, &66,   0, &30, &C4,   0  ; &17B0: C0 22 00...
    EQUB &10, &C0,   0, &11, &E0, &77, &11, &70, &CC, &11, &30, &C3  ; &17BC: 10 C0 00...
    EQUB &11, &FE, &C3,   0, &10, &E1,   0,   1, &78,   0,   1, &2C  ; &17C8: 11 FE C3...
SpriteBankType4:
    EQUB   0,   0,   0, &33, &88,   0, &77, &EE,   0, &77, &CF,   8  ; &17D4: 00 00 00...
    EQUB &FF, &0F, &0E, &CF, &0F, &0F, &CF, &0F, &0F, &FF, &0F, &0E  ; &17E0: FF 0F 0E...
    EQUB &77, &CF,   8, &77, &EE,   0, &33, &88,   0,   0,   0,   0  ; &17EC: 77 CF 08...
    EQUB &11,   0,   0, &33, &CC,   0, &77, &FF,   0, &FF, &CF,   8  ; &17F8: 11 00 00...
    EQUB &EF, &0F, &0C, &8F, &0F, &0E, &CF, &0F, &0F, &EF, &0F, &0F  ; &1804: EF 0F 0C...
    EQUB &FF, &8F, &0C, &77, &EE,   0, &33,   0,   0,   0,   0,   0  ; &1810: FF 8F 0C...
    EQUB &11, &CC,   0, &33, &EE,   0, &77, &FF,   0, &FF, &FF, &88  ; &181C: 11 CC 00...
    EQUB &CF, &0F, &0C, &CF, &0F, &0C, &EF, &0F, &0E, &FF, &0F, &0F  ; &1828: CF 0F 0C...
    EQUB &FF, &8F, &0F, &77, &CF, &0E,   0,   0,   0,   0,   0,   0  ; &1834: FF 8F 0F...
    EQUB   0, &EE,   0, &33, &FF,   0, &77, &FF,   0, &67, &FF, &88  ; &1840: 00 EE 00...
    EQUB &CF, &0F,   8, &EF, &0F, &0C, &EF, &0F, &0C, &FF, &0F, &0E  ; &184C: CF 0F 08...
    EQUB &FF, &8F, &0E, &11, &8F, &0E,   0,   0,   0,   0,   0,   0  ; &1858: FF 8F 0E...
    EQUB   0, &FF,   0, &33, &FF,   0, &77, &FF, &88, &67, &3F, &88  ; &1864: 00 FF 00...
    EQUB &EF, &0F,   8, &EF, &0F, &0C, &FF, &0F, &0C, &FF, &0F, &0E  ; &1870: EF 0F 08...
    EQUB &33, &0F, &0E,   0,   7, &0E,   0,   1, &0C,   0,   0,   0  ; &187C: 33 0F 0E...
    EQUB   0, &FF, &88, &33, &FF, &88, &77, &7F, &88, &67, &1F, &CC  ; &1888: 00 FF 88...
    EQUB &FF, &0F, &CC, &FF, &0F, &0C, &FF, &0F, &0C, &77, &0F, &0C  ; &1894: FF 0F CC...
    EQUB &11, &0F, &0C,   0,   7, &0C,   0,   1, &0C,   0,   0,   0  ; &18A0: 11 0F 0C...
    EQUB &11, &FF, &88, &33, &FF, &CC, &77, &3F, &CC, &FF, &1F, &CC  ; &18AC: 11 FF 88...
    EQUB &FF, &0F, &CC, &FF, &0F, &4C, &77, &0F, &0C, &33, &0F, &0C  ; &18B8: FF 0F CC...
    EQUB &11, &0F, &0C,   0, &0F, &0C,   0,   3, &0C,   0,   1,   8  ; &18C4: 11 0F 0C...
    EQUB &11, &FF, &88, &33, &BF, &CC, &77, &9F, &EE, &FF, &0F, &EE  ; &18D0: 11 FF 88...
    EQUB &77, &0F, &CC, &77, &0F, &4C, &23, &0F, &4C, &23, &0F,   8  ; &18DC: 77 0F CC...
    EQUB   1, &0F,   8,   0, &0F,   8,   0,   7,   0,   0,   3,   0  ; &18E8: 01 0F 08...
    EQUB   0, &FF,   0, &33, &FF, &CC, &77, &9F, &EE, &77, &9F, &EE  ; &18F4: 00 FF 00...
    EQUB &77, &0F, &EE, &33, &0F, &CC, &23, &0F, &4C,   1, &0F,   8  ; &1900: 77 0F EE...
    EQUB   1, &0F,   8,   0, &0F,   0,   0, &0F,   0,   0,   6,   0  ; &190C: 01 0F 08...
SpriteBankType5:
    EQUB   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0  ; &1918: 00 00 00...
    EQUB   0,   6,   0,   0, &0F,   0,   0, &0F,   0,   0,   6,   0  ; &1924: 00 06 00...
    EQUB   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0  ; &1930: 00 00 00...
    EQUB   0,   0,   0,   0,   0,   0,   0,   0,   0,   0, &0F,   0  ; &193C: 00 00 00...
    EQUB   1, &69,   8,   1, &F0,   8,   1, &F0,   8,   1, &69,   8  ; &1948: 01 69 08...
    EQUB   0, &0F,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0  ; &1954: 00 0F 00...
    EQUB   0,   0,   0,   0, &60,   0, &10, &F0, &80, &30, &FF, &C0  ; &1960: 00 00 00...
    EQUB &31, &FF, &C8, &71, &FF, &E8, &71, &FF, &E8, &31, &FF, &C8  ; &196C: 31 FF C8...
    EQUB &30, &FF, &C0, &10, &F0, &80,   0, &60,   0,   0,   0,   0  ; &1978: 30 FF C0...
    EQUB   0, &FF,   0, &33, &FF, &CC, &77, &FF, &EE, &77, &FF, &EE  ; &1984: 00 FF 00...
    EQUB &FF, &FF, &FF, &FF, &FF, &FF, &FF, &FF, &FF, &FF, &FF, &FF  ; &1990: FF FF FF...
    EQUB &77, &FF, &EE, &77, &FF, &EE, &33, &FF, &CC,   0, &FF,   0  ; &199C: 77 FF EE...
SpriteBankType6:
    EQUB   0,   0,   0,   3, &0C,   0,   3, &0F,   0, &23, &0F, &0C  ; &19A8: 00 00 00...
    EQUB &77, &F0, &E0, &FF, &F8, &F0, &FF, &F8, &F0, &77, &F0, &E0  ; &19B4: 77 F0 E0...
    EQUB &23, &0F, &0C,   3, &0F,   0,   3, &0C,   0,   0,   0,   0  ; &19C0: 23 0F 0C...
    EQUB   1,   8,   0,   1, &0E,   0,   1, &0F,   0, &77, &0F,   8  ; &19CC: 01 08 00...
    EQUB &FF, &F0, &84, &FF, &F8, &E0, &77, &F8, &F0, &76, &F0, &F0  ; &19D8: FF F0 84...
    EQUB   7, &0F, &E0,   7, &0F,   8,   3,   8,   0,   0,   0,   0  ; &19E4: 07 0F E0...
    EQUB   0, &0C,   0,   0, &0E,   0, &33, &0F,   0, &FF, &8F,   8  ; &19F0: 00 0C 00...
    EQUB &FF, &E9, &0C, &77, &F8, &C2, &77, &F0, &E0,   7, &F0, &F0  ; &19FC: FF E9 0C...
    EQUB &0F, &1E, &F0,   7, &0F, &48,   0,   0,   0,   0,   0,   0  ; &1A08: 0F 1E F0...
    EQUB   0,   6,   0,   0, &0F,   0, &77, &8F,   8, &77, &CB,   8  ; &1A14: 00 06 00...
    EQUB &77, &E9, &0C, &77, &F8, &0C, &16, &F0, &C2, &0F, &78, &E0  ; &1A20: 77 E9 0C...
    EQUB &0F, &3C, &E0,   3, &0F, &E0,   0,   0,   0,   0,   0,   0  ; &1A2C: 0F 3C E0...
    EQUB   0,   3,   0, &33, &8F,   8, &77, &8F,   8, &77, &CB,   8  ; &1A38: 00 03 00...
    EQUB &77, &ED, &0C, &16, &F8, &0C, &0F, &F0, &84, &0F, &78, &C2  ; &1A44: 77 ED 0C...
    EQUB   7, &3C, &E0,   0, &1E, &E0,   0,   1, &C0,   0,   0,   0  ; &1A50: 07 3C E0...
    EQUB   0,   1,   8, &33, &CF,   8, &33, &CF, &0C, &33, &ED, &0C  ; &1A5C: 00 01 08...
    EQUB &37, &ED, &0C, &1E, &F0, &0C, &0F, &F0, &84,   7, &78, &84  ; &1A68: 37 ED 0C...
    EQUB   3, &3C, &C0,   0, &3C, &C0,   0, &12, &C0,   0,   0,   0  ; &1A74: 03 3C C0...
    EQUB &11, &88,   8, &11, &EF, &0C, &33, &EF, &0C, &33, &EF, &0C  ; &1A80: 11 88 08...
    EQUB &1F, &FC, &0C, &0F, &F0, &0C,   7, &F0, &0C,   3, &78, &84  ; &1A8C: 1F FC 0C...
    EQUB   1, &78, &84,   0, &78, &C0,   0, &34, &80,   0, &10, &80  ; &1A98: 01 78 84...
    EQUB   0, &CC,   0, &11, &FF, &0C, &11, &FF, &0E, &1F, &FE, &0E  ; &1AA4: 00 CC 00...
    EQUB &0F, &F6, &0E,   7, &F0, &0C,   7, &F0, &0C,   3, &F0, &0C  ; &1AB0: 0F F6 0E...
    EQUB   1, &F0, &84,   0, &78, &80,   0, &70, &80,   0, &30,   0  ; &1ABC: 01 F0 84...
    EQUB   0, &66,   0,   0, &FF,   0, &17, &FF, &8E,   7, &FF, &0E  ; &1AC8: 00 66 00...
    EQUB   7, &F6, &0E,   7, &F0, &0E,   3, &F0, &0C,   3, &F0, &0C  ; &1AD4: 07 F6 0E...
    EQUB   1, &F0,   8,   1, &F0,   8,   0, &F0,   0,   0, &60,   0  ; &1AE0: 01 F0 08...
SpriteBankType7:
    EQUB &60, &0F, &60, &43, &0F, &2C, &37, &BF, &8E, &2E, &AE, &8F  ; &1AEC: 60 0F 60...
    EQUB &3F, &BF, &8F, &0F, &0F, &0F, &1E, &50, &0F,   6, &A0, &0E  ; &1AF8: 3F BF 8F...
    EQUB &47, &0F, &2E, &44, &0F, &22, &44,   0, &77, &EE,   0,   0  ; &1B04: 47 0F 2E...
    EQUB &60, &0F, &60, &43, &0F, &2C, &17, &DF, &CE, &1F, &57, &47  ; &1B10: 60 0F 60...
    EQUB &1F, &DF, &CF, &0F, &0F, &0F, &0F, &A0, &87,   7, &50,   6  ; &1B1C: 1F DF CF...
    EQUB &47, &0F, &2E, &44, &0F, &22, &EE,   0, &22,   0,   0, &77  ; &1B28: 47 0F 2E...
SpriteBankType8:
    EQUB   6,   0,   6, &17, &9F, &8E,   6,   6,   6,   0, &F0,   0  ; &1B34: 06 00 06...
    EQUB &30, &F0, &C0, &70, &F0, &E0, &3F, &3F, &3F, &3F, &3F, &3F  ; &1B40: 30 F0 C0...
    EQUB &3F, &3F, &3F, &70, &F0, &E0, &30, &F0, &C0,   0, &F0,   0  ; &1B4C: 3F 3F 3F...
    EQUB &26,   0, &46, &37, &0F, &CE, &26, &66, &46,   0, &F0,   0  ; &1B58: 26 00 46...
    EQUB &30, &F0, &C0, &70, &F0, &E0, &9F, &9F, &9F, &9F, &9F, &9F  ; &1B64: 30 F0 C0...
    EQUB &9F, &9F, &9F, &70, &F0, &E0, &30, &F0, &C0,   0, &F0,   0  ; &1B70: 9F 9F 9F...
    EQUB &66,   0, &66, &67, &6F, &6E, &66, &66, &66,   0, &F0,   0  ; &1B7C: 66 00 66...
    EQUB &30, &F0, &C0, &70, &F0, &E0, &CF, &CF, &CF, &CF, &CF, &CF  ; &1B88: 30 F0 C0...
    EQUB &CF, &CF, &CF, &70, &F0, &E0, &30, &F0, &C0,   0, &F0,   0  ; &1B94: CF CF CF...
    EQUB &46,   0, &26, &47, &FF, &2E, &46,   6, &26,   0, &F0,   0  ; &1BA0: 46 00 26...
    EQUB &30, &F0, &C0, &70, &F0, &E0, &6F, &6F, &6F, &6F, &6F, &6F  ; &1BAC: 30 F0 C0...
    EQUB &6F, &6F, &6F, &70, &F0, &E0, &30, &F0, &C0,   0, &F0,   0  ; &1BB8: 6F 6F 6F...
; &1BC4 referenced 2 times by &2BBB, &2BFA
Table1BC4:
    EQUB &10, &0F, &0E, &0D, &0C, &0B, &0A,   9, &0C, &0D, &0D, &0E, &0E, &0F, &0F, &10  ; &1BC4: 10 0F 0E...
    EQUB &10, &10, &11, &11, &12, &12, &13, &13, &14, &17, &16, &15, &14, &13, &12, &11  ; &1BD4: 10 10 11...
; &1BE4 referenced 1 time by &25CF
AngleSpriteTransformTable:
    EQUB 0, 4,   8, &0C, &10, &14, &18, &1C, &20, &1E, &1A, &16, &12, &0E, &0A, 6  ; &1BE4: 00 04 08...
    EQUB 2, 7, &0B, &0F, &13, &17, &1B, &1F, &21, &1D, &19, &15, &11, &0D,   9, 5  ; &1BF4: 02 07 0B...
; &1C04 referenced 1 time by &25F4
EntityAngleShiftTable:
    EQUB 0, 0, 3, 0, 0, 0, 0, 0, 0         ; &1C04: 00 00 03...
; &1C0D referenced 1 time by &1FC1
AtanLookupTable:
    EQUB &18, &18, &18, &17, &17, &17, &17, &17, &17, &17, &16, &16, &16, &16, &16, &16  ; &1C0D: 18 18 18...
    EQUB &16, &15, &15, &15, &15, &15, &15, &15, &15, &15, &14, &14, &14, &14, &14, &14  ; &1C1D: 16 15 15...
    EQUB &14                               ; &1C2D: 14
; &1C2E referenced 1 time by &1F57
DefaultHiScoreName:
l1c31 = DefaultHiScoreName+3
    EQUB &41, &63, &6F, &72, &6E, &73, &6F, &66, &74, &0D, 8, 6  ; &1C2E: 41 63 6F...
; &1C31 referenced 2 times by &2E77, &2E80
; &1C3A referenced 1 time by &223D
CollisionRowOffsets:
    EQUB 0, 1, 3, 6, &0A, &0F, &15, &1C, &24  ; &1C3A: 00 01 03...
; &1C43 referenced 1 time by &2242
CollisionDispatchTable:
l1c44 = CollisionDispatchTable+1
    EQUW sub_c2eb2                         ; &1C43: B2 2E
; &1C44 referenced 1 time by &2248
    EQUW sub_c2eba                         ; &1C45: BA 2E
    EQUW c2f42                             ; &1C47: 42 2F
    EQUW sub_c2f4b                         ; &1C49: 4B 2F
    EQUW c2f42                             ; &1C4B: 42 2F
    EQUW c2f42                             ; &1C4D: 42 2F
    EQUW 0                                 ; &1C4F: 00 00
    EQUW 0                                 ; &1C51: 00 00
    EQUW 0                                 ; &1C53: 00 00
    EQUW 0                                 ; &1C55: 00 00
    EQUW sub_c2eb2                         ; &1C57: B2 2E
    EQUW c2f42                             ; &1C59: 42 2F
    EQUW sub_c2f53                         ; &1C5B: 53 2F
    EQUW 0                                 ; &1C5D: 00 00
    EQUW 0                                 ; &1C5F: 00 00
    EQUW sub_c2f5b                         ; &1C61: 5B 2F
    EQUW sub_c2f60                         ; &1C63: 60 2F
    EQUW sub_c2f60                         ; &1C65: 60 2F
    EQUW 0                                 ; &1C67: 00 00
    EQUW sub_c2f5b                         ; &1C69: 5B 2F
    EQUW c2f42                             ; &1C6B: 42 2F
    EQUW sub_c2eb2                         ; &1C6D: B2 2E
    EQUW c2f42                             ; &1C6F: 42 2F
    EQUW sub_c2f53                         ; &1C71: 53 2F
    EQUW 0                                 ; &1C73: 00 00
    EQUW sub_c2eb2                         ; &1C75: B2 2E
    EQUW sub_c2f6b                         ; &1C77: 6B 2F
    EQUW c2f42                             ; &1C79: 42 2F
    EQUW sub_c2f6e                         ; &1C7B: 6E 2F
    EQUW sub_c2f85                         ; &1C7D: 85 2F
    EQUW sub_c2f53                         ; &1C7F: 53 2F
    EQUW 0                                 ; &1C81: 00 00
    EQUW sub_c2eb2                         ; &1C83: B2 2E
    EQUW sub_c2f6b                         ; &1C85: 6B 2F
    EQUW c2f42                             ; &1C87: 42 2F
    EQUW c2f42                             ; &1C89: 42 2F
    EQUW sub_c2f90                         ; &1C8B: 90 2F
    EQUW c2f42                             ; &1C8D: 42 2F
    EQUW sub_c2f53                         ; &1C8F: 53 2F
    EQUW 0                                 ; &1C91: 00 00
    EQUW sub_c2eb2                         ; &1C93: B2 2E
    EQUW sub_c2f6b                         ; &1C95: 6B 2F
    EQUW c2f42                             ; &1C97: 42 2F
    EQUW c2f42                             ; &1C99: 42 2F
    EQUW c2f42                             ; &1C9B: 42 2F
; &1C9D referenced 1 time by &280E
BulletPixelMaskTable:
    EQUB &C0, &CC, &60, &66, &30, &33, &10, &11  ; &1C9D: C0 CC 60...
; &1CA5 referenced 2 times by &25E9, &2845
SpriteEdgeMaskTable:
l1ca6 = SpriteEdgeMaskTable+1
    EQUB 0, &FF, &88, &77, &CC, &33, &EE, &11  ; &1CA5: 00 FF 88...
; &1CA6 referenced 1 time by &284B
; &1CAD referenced 1 time by &2609
SpriteFrameOffsetLo:
    EQUB 0, &24, &48, &6C, &90, &B4, &D8, &FC, &20, &44  ; &1CAD: 00 24 48...
; &1CB7 referenced 1 time by &2610
SpriteFrameOffsetHi:
    EQUB 0, 0, 0, 0, 0, 0, 0, 0, 1, 1      ; &1CB7: 00 00 00...
; &1CC1 referenced 1 time by &25FD
EntityAnimStrideTable:
l1cc3 = EntityAnimStrideTable+2
    EQUB 0, 0, 1, 0, 0, 0, 0, 0, 0, &81, &83  ; &1CC1: 00 00 01...
; &1CC3 referenced 1 time by &2DED
; &1CCC referenced 1 time by &260C
SpriteBasePtrLo:
    EQUB 0                                 ; &1CCC: 00
    EQUB <SpriteBankType1                  ; &1CCD: 00
    EQUB <SpriteBankType2                  ; &1CCE: 44
    EQUB <SpriteBankType1                  ; &1CCF: 00
    EQUB <SpriteBankType4                  ; &1CD0: D4
    EQUB <SpriteBankType5                  ; &1CD1: 18
    EQUB <SpriteBankType6                  ; &1CD2: A8
    EQUB <SpriteBankType7                  ; &1CD3: EC
    EQUB <SpriteBankType8                  ; &1CD4: 34
; &1CD5 referenced 1 time by &2613
SpriteBasePtrHi:
    EQUB 0                                 ; &1CD5: 00
    EQUB >SpriteBankType1                  ; &1CD6: 16
    EQUB >SpriteBankType2                  ; &1CD7: 17
    EQUB >SpriteBankType1                  ; &1CD8: 16
    EQUB >SpriteBankType4                  ; &1CD9: 17
    EQUB >SpriteBankType5                  ; &1CDA: 19
    EQUB >SpriteBankType6                  ; &1CDB: 19
    EQUB >SpriteBankType7                  ; &1CDC: 1A
    EQUB >SpriteBankType8                  ; &1CDD: 1B
; &1CDE referenced 1 time by &2817
EntityColourMaskTable:
l1cdf = EntityColourMaskTable+1
    EQUB 0, 0, 0, 0, 0, 0, &80, &88, &55, 0  ; &1CDE: 00 00 00...
; &1CDF referenced 2 times by &2E50, &2EA4
; &1CE8 referenced 2 times by &1FE7, &2CEB
SoundBlock:
SoundBlockAmp = SoundBlock+2
SoundBlockPitch = SoundBlock+4
SoundBlockDur = SoundBlock+6
    EQUB 0, 0, 0, 0, 0, 0, 0, 0            ; &1CE8: 00 00 00...  - Channel (2 bytes); Amplitude (2 bytes); Pitch (2 bytes); Duration (2 bytes)
; &1CEA referenced 1 time by &2CF0
; &1CEC referenced 1 time by &2CF4
; &1CEE referenced 1 time by &2CF9
; &1CF0 referenced 1 time by &1FE4
SoundPresetTable:
l1cfe = SoundPresetTable+14
    EQUB &10,   8, 6, &0C, &11, 9, &A0, 7, &12, &0A, &E6, &13  ; &1CF0: 10 08 06...
    EQUB &12, &0A, 3, &13, &13, 0,   0, 0,   5, &10, &15  ; &1CFC: 12 0A 03...
; &1CFE referenced 1 time by &2CD9
; &1D07 referenced 1 time by &2558
EntityUpdateTable:
l1d08 = EntityUpdateTable+1
    EQUW UpdateEntityType0_Bullet          ; &1D07: 3F 2C
; &1D08 referenced 1 time by &255E
    EQUW UpdateEntityType1                 ; &1D09: 42 2C
    EQUW UpdateEntityType2                 ; &1D0B: 51 2C
    EQUW 0                                 ; &1D0D: 00 00
    EQUW UpdateEntityType4_Player          ; &1D0F: 87 2C
    EQUW UpdateEntityType5                 ; &1D11: C7 2C
    EQUW UpdateEntityType6                 ; &1D13: 24 2D
    EQUW UpdateEntityType7And8             ; &1D15: E0 2D
    EQUW UpdateEntityType7And8             ; &1D17: E0 2D
; &1D19 referenced 1 time by &2314
VduMessagePtrLo:
    EQUB <VduMsgGameHud                    ; &1D19: 31
    EQUB <VduMsgHiScoreHeader              ; &1D1A: 96
    EQUB <VduMsgEnterName                  ; &1D1B: E2
    EQUB <VduMsgPressToContinue            ; &1D1C: 0F
    EQUB <VduMsgBlankPaletteClg            ; &1D1D: 4E
    EQUB <VduMsgRestorePalette             ; &1D1E: 67
    EQUB <VduMsgSoundOn                    ; &1D1F: 6E
    EQUB <VduMsgSoundOff                   ; &1D20: 7C
; &1D21 referenced 1 time by &2319
VduMessagePtrHi:
    EQUB >VduMsgGameHud                    ; &1D21: 1D
    EQUB >VduMsgHiScoreHeader              ; &1D22: 1D
    EQUB >VduMsgEnterName                  ; &1D23: 1D
    EQUB >VduMsgPressToContinue            ; &1D24: 1E
    EQUB >VduMsgBlankPaletteClg            ; &1D25: 1E
    EQUB >VduMsgRestorePalette             ; &1D26: 1E
    EQUB >VduMsgSoundOn                    ; &1D27: 1E
    EQUB >VduMsgSoundOff                   ; &1D28: 1E
; &1D29 referenced 1 time by &231E
VduMessageLen:
    EQUB &64                               ; &1D29: 64
    EQUB &4B                               ; &1D2A: 4B
    EQUB &2C                               ; &1D2B: 2C
    EQUB &3E                               ; &1D2C: 3E
    EQUB &18                               ; &1D2D: 18
    EQUB 6                                 ; &1D2E: 06
    EQUB &0D                               ; &1D2F: 0D
    EQUB &0D                               ; &1D30: 0D
VduMsgGameHud:
    EQUB &10, 3, &BC, 4, &EC, 0, &10, 0, &20, &18, &80, 0, &12  ; &1D31: 10 03 BC...
    EQUB &10, 3, &CC, 4, &FC, 0,   0, 0, &10, &18, &82, 0, &12  ; &1D3E: 10 03 CC...
    EQUB &30                               ; &1D4B: 30
; &1D4C referenced 1 time by &2185
HudHiScoreDigits:
    EQUS "001  EROCS-IH   3  SEVIL  0     EROCS"  ; &1D4C: 30 30 31...
    EQUB 3, &F8,   0, &20,   4, &19,   5, 0, 0,   0, 0, 1, &13, 0, 0  ; &1D71: 03 F8 00...
    EQUB 0,   0,   2, &13,   0,   0,   0, 0, 3, &13, 0, 0,   0, 0, 0  ; &1D80: 00 00 02...
    EQUB 0, &20, &0A,   0, &17,   1, &16   ; &1D8F: 00 20 0A...
VduMsgHiScoreHeader:
    EQUS "E S A H C  O T  S E R O C S"     ; &1D96: 45 20 53...
    EQUB 2, 8, &1F, &93, &9D, &91, &8D, 2, 0, &1F  ; &1DB1: 02 08 1F...
    EQUS "E S A H C  O T  S E R O C S"     ; &1DBB: 45 20 53...
    EQUB 1, 8, &1F, &93, &9D, &91, &8D, 1, 0, &1F, 7, &16  ; &1DD6: 01 08 1F...
VduMsgEnterName:
    EQUB &0F, &1F                          ; &1DE2: 0F 1F
    EQUS "eman ruoy retne esaelP !snoi"    ; &1DE4: 65 6D 61...
    EQUS "talutargnoC"                     ; &1E00: 74 61 6C...
    EQUB &88, &17, 0, &1F                  ; &1E0B: 88 17 00...
VduMsgPressToContinue:
    EQUS "eunitnoc ot"                     ; &1E0F: 65 75 6E...
    EQUB &88, &18, &0C, &1F, &98           ; &1E1A: 88 18 0C...
    EQUS "nottuB kcitsyoJ"                 ; &1E1F: 6E 6F 74...
    EQUB &86, &2F, &87                     ; &1E2E: 86 2F 87
    EQUS "raB ecapS"                       ; &1E31: 72 61 42...
    EQUB &86                               ; &1E3A: 86
    EQUS "sserP"                           ; &1E3B: 73 73 65...
    EQUB &88, &17, 1, &1F, 0, 0, 0, 0, 0, 0, &20, &0A, 0, &17  ; &1E40: 88 17 01...
VduMsgBlankPaletteClg:
    EQUB &10, 0, 0, 0, 0, 0, &13, 0, 0, 0, 0, 1, &13, 0, 0, 0, 0, 2  ; &1E4E: 10 00 00...
    EQUB &13, 0, 0, 0, 0, 3, &13           ; &1E60: 13 00 00...
VduMsgRestorePalette:
    EQUB 0, 0, 0, 2, 2, &13, &14           ; &1E67: 00 00 00...
VduMsgSoundOn:
    EQUS " no dnuoS"                       ; &1E6E: 20 6E 6F...
    EQUB &82, &88, &16, &0C, &1F           ; &1E77: 82 88 16...
VduMsgSoundOff:
    EQUS "ffo dnuoS"                       ; &1E7C: 66 66 6F...
    EQUB &81, &88, &16, &0C, &1F           ; &1E85: 81 88 16...

; &1E8A referenced 2 times by &1EE8, &2363
CheckKeySoundOn:
    LDX #&AE                               ; &1E8A: A2 AE
    JSR TestKeyPressed                     ; &1E8C: 20 2A 23
    BEQ return_1                           ; &1E8F: F0 09
    LDA #0                                 ; &1E91: A9 00
    STA l0030                              ; &1E93: 85 30
    LDA #&20                               ; &1E95: A9 20
    STA c1ff5                              ; &1E97: 8D F5 1F
; &1E9A referenced 1 time by &1E8F
return_1:
    RTS                                    ; &1E9A: 60

; &1E9B referenced 2 times by &1EEB, &236D
CheckKeySoundOff:
    LDX #&EF                               ; &1E9B: A2 EF
    JSR TestKeyPressed                     ; &1E9D: 20 2A 23
    BEQ return_2                           ; &1EA0: F0 0E
    LDX #&13                               ; &1EA2: A2 13
    JSR PlaySoundPreset                    ; &1EA4: 20 E0 1F
    LDA #1                                 ; &1EA7: A9 01
    STA l0030                              ; &1EA9: 85 30
    LDA #&AD                               ; &1EAB: A9 AD
    STA c1ff5                              ; &1EAD: 8D F5 1F
; &1EB0 referenced 1 time by &1EA0
return_2:
    RTS                                    ; &1EB0: 60

HandleIRQ1V:
    LDA #2                                 ; &1EB1: A9 02
    BIT system_via_ifr                     ; &1EB3: 2C 4D FE
    BEQ c1ec2                              ; &1EB6: F0 0A
    LDA #0                                 ; &1EB8: A9 00
    STA user_via_t2c_l                     ; &1EBA: 8D 68 FE
    LDA #&7F                               ; &1EBD: A9 7F
    STA user_via_t2c_h                     ; &1EBF: 8D 69 FE
; &1EC2 referenced 1 time by &1EB6
c1ec2:
    BIT user_via_ifr                       ; &1EC2: 2C 6D FE
    BVS c1eca                              ; &1EC5: 70 03
; &1EC7 referenced 1 time by &1ECF
loop_c1ec7:
l1ec8 = loop_c1ec7+1
l1ec9 = loop_c1ec7+2
    JMP lffff                              ; &1EC7: 4C FF FF

; &1EC8 referenced 1 time by &1F23
; &1EC9 referenced 1 time by &1F29
; &1ECA referenced 1 time by &1EC5
c1eca:
    INC l0023                              ; &1ECA: E6 23
    LDA user_via_t1c_l                     ; &1ECC: AD 64 FE
    BVS loop_c1ec7                         ; &1ECF: 70 F6
; &1ED1 referenced 2 times by &1F1D, &2215
WaitStartPrompt:
    LDX #3                                 ; &1ED1: A2 03
    JSR PrintVduMessage                    ; &1ED3: 20 14 23
    LDA #&FF                               ; &1ED6: A9 FF
    STA l0031                              ; &1ED8: 85 31
; &1EDA referenced 1 time by &1F03
c1eda:
    LDA l0030                              ; &1EDA: A5 30
    CMP l0031                              ; &1EDC: C5 31
    BEQ c1ee8                              ; &1EDE: F0 08
    STA l0031                              ; &1EE0: 85 31
    EOR #6                                 ; &1EE2: 49 06
    TAX                                    ; &1EE4: AA
    JSR PrintVduMessage                    ; &1EE5: 20 14 23
; &1EE8 referenced 1 time by &1EDE
c1ee8:
    JSR CheckKeySoundOn                    ; &1EE8: 20 8A 1E
    JSR CheckKeySoundOff                   ; &1EEB: 20 9B 1E
    LDX #&9D                               ; &1EEE: A2 9D
    JSR TestKeyPressed                     ; &1EF0: 20 2A 23
    BEQ c1ef9                              ; &1EF3: F0 04
    LDA #0                                 ; &1EF5: A9 00
    BEQ c1f05                              ; &1EF7: F0 0C  - ALWAYS branch

; &1EF9 referenced 1 time by &1EF3
c1ef9:
    LDA #osbyte_read_adc_or_get_buffer_status  ; &1EF9: A9 80
    LDX #0                                 ; &1EFB: A2 00
    JSR osbyte                             ; &1EFD: 20 F4 FF  - Read the channel number last used for an ADC conversion and joystick fire buttons (X=0)
    TXA                                    ; &1F00: 8A  - X has the joystick fire buttons status in the lower two bits: bit 0=left button, bit 1=right button
    AND #1                                 ; &1F01: 29 01
    BEQ c1eda                              ; &1F03: F0 D5
; &1F05 referenced 1 time by &1EF7
c1f05:
    STA l002f                              ; &1F05: 85 2F
    RTS                                    ; &1F07: 60

; (InitSystemAndTitle relocated into disposable &3000+ startup area after CopyInitTablesAndShowTitle)

; &1F71 referenced 4 times by &20B7, &2F42, &2F60, &2FA3
CalcAngleBetweenEntities:
    STY l003a                              ; &1F71: 84 3A
    SEC                                    ; &1F73: 38
    LDA l05ee,Y                            ; &1F74: B9 EE 05
    SBC l05ee,X                            ; &1F77: FD EE 05
    LDA l0607,Y                            ; &1F7A: B9 07 06
    SBC l0607,X                            ; &1F7D: FD 07 06
    PHP                                    ; &1F80: 08
    BCS c1f87                              ; &1F81: B0 04
    EOR #&FF                               ; &1F83: 49 FF
    ADC #1                                 ; &1F85: 69 01
; &1F87 referenced 1 time by &1F81
c1f87:
    STA l0084                              ; &1F87: 85 84
    SEC                                    ; &1F89: 38
    LDA l0639,Y                            ; &1F8A: B9 39 06
    SBC l0639,X                            ; &1F8D: FD 39 06
    LDA l0652,Y                            ; &1F90: B9 52 06
    SBC l0652,X                            ; &1F93: FD 52 06
    PHP                                    ; &1F96: 08
    BCS c1f9d                              ; &1F97: B0 04
    EOR #&FF                               ; &1F99: 49 FF
    ADC #1                                 ; &1F9B: 69 01
; &1F9D referenced 1 time by &1F97
c1f9d:
    CMP l0084                              ; &1F9D: C5 84
    PHP                                    ; &1F9F: 08
    BCC c1fa7                              ; &1FA0: 90 05
    LDY l0084                              ; &1FA2: A4 84
    STA l0084                              ; &1FA4: 85 84
    TYA                                    ; &1FA6: 98
; &1FA7 referenced 1 time by &1FA0
c1fa7:
    BIT l0084                              ; &1FA7: 24 84
    BPL c1fae                              ; &1FA9: 10 03
    LSR A                                  ; &1FAB: 4A
    LSR l0084                              ; &1FAC: 46 84
; &1FAE referenced 1 time by &1FA9
c1fae:
    LDY l0084                              ; FIX: guard (dx=0,dy=0) against 0/0 reading past AtanLookupTable
    BNE c1fae_nz
    INC l0084
c1fae_nz:
    LDY #6                                 ; &1FAE: A0 06
; &1FB0 referenced 1 time by &1FBA
loop_c1fb0:
    CMP l0084                              ; &1FB0: C5 84
    BCC c1fb6                              ; &1FB2: 90 02
    SBC l0084                              ; &1FB4: E5 84
; &1FB6 referenced 1 time by &1FB2
c1fb6:
    ROL l0085                              ; &1FB6: 26 85
    ASL A                                  ; &1FB8: 0A
    DEY                                    ; &1FB9: 88
    BNE loop_c1fb0                         ; &1FBA: D0 F4
    LDA l0085                              ; &1FBC: A5 85
    AND #&3F                               ; &1FBE: 29 3F
    TAY                                    ; &1FC0: A8
    LDA AtanLookupTable,Y                  ; &1FC1: B9 0D 1C
    PLP                                    ; &1FC4: 28
    BCS c1fcb                              ; &1FC5: B0 04
    EOR #&1F                               ; &1FC7: 49 1F
    ADC #9                                 ; &1FC9: 69 09
; &1FCB referenced 1 time by &1FC5
c1fcb:
    PLP                                    ; &1FCB: 28
    BCC c1fd2                              ; &1FCC: 90 04
    EOR #&1F                               ; &1FCE: 49 1F
    ADC #0                                 ; &1FD0: 69 00
; &1FD2 referenced 1 time by &1FCC
c1fd2:
    PLP                                    ; &1FD2: 28
    BCC c1fdb                              ; &1FD3: 90 06
    EOR #&1F                               ; &1FD5: 49 1F
    ADC #&10                               ; &1FD7: 69 10
    AND #&1F                               ; &1FD9: 29 1F
; &1FDB referenced 1 time by &1FD3
c1fdb:
    STA l001e                              ; &1FDB: 85 1E
    LDY l003a                              ; &1FDD: A4 3A
    RTS                                    ; &1FDF: 60

; &1FE0 referenced 7 times by &1EA4, &2356, &237E, &2AB8, &2B68, &2F3A, &2FD5
PlaySoundPreset:
    STY l003b                              ; &1FE0: 84 3B
    LDY #6                                 ; &1FE2: A0 06
; &1FE4 referenced 1 time by &1FED
loop_c1fe4:
    LDA SoundPresetTable,X                 ; &1FE4: BD F0 1C
    STA SoundBlock,Y                       ; &1FE7: 99 E8 1C
    DEX                                    ; &1FEA: CA
    DEY                                    ; &1FEB: 88
    DEY                                    ; &1FEC: 88
    BPL loop_c1fe4                         ; &1FED: 10 F5
; &1FEF referenced 1 time by &2CFE
CallOswordSound:
    LDX #<SoundBlock                       ; &1FEF: A2 E8
    LDY #>SoundBlock                       ; &1FF1: A0 1C
    LDA #osword_sound                      ; &1FF3: A9 07
; &1FF5 referenced 2 times by &1E97, &1EAD
c1ff5:
    JSR osword                             ; &1FF5: 20 F1 FF  - SOUND command
    LDY l003b                              ; &1FF8: A4 3B
    LDX l0037                              ; &1FFA: A6 37
    RTS                                    ; &1FFC: 60

; &1FFD referenced 1 time by &2336
ResetNewGame:
    LDX #4                                 ; &1FFD: A2 04
    STX l000d                              ; &1FFF: 86 0D
    DEX                                    ; &2001: CA  - X=3
    DEX                                    ; &2002: CA  - X=2
    STX l000f                              ; &2003: 86 0F
    STX l0019                              ; &2005: 86 19
    DEX                                    ; &2007: CA  - X=1
    STX l002a                              ; &2008: 86 2A
    STX l000c                              ; &200A: 86 0C
    DEX                                    ; &200C: CA  - X=0
    STX l0001                              ; &200D: 86 01
    STX l001a                              ; &200F: 86 1A
    STX l001b                              ; &2011: 86 1B
    STX l002d                              ; &2013: 86 2D
    STX l002e                              ; &2015: 86 2E
    JSR PrintVduMessage                    ; &2017: 20 14 23
    LDA #9                                 ; &201A: A9 09
    STA l002b                              ; &201C: 85 2B
    LDA #5                                 ; &201E: A9 05
    STA l002c                              ; &2020: 85 2C
    RTS                                    ; &2022: 60

; &2023 referenced 1 time by &2341
ReadPlayerInput:
    LDA l002f                              ; &2023: A5 2F
    BEQ c205a                              ; &2025: F0 33
    LDA #osbyte_read_adc_or_get_buffer_status  ; &2027: A9 80
    LDX #1                                 ; &2029: A2 01
    JSR osbyte                             ; &202B: 20 F4 FF  - Read the ADC conversion value for channel X=1
    LDA l0023                              ; &202E: A5 23
    LSR A                                  ; &2030: 4A
    BCS c203d                              ; &2031: B0 0A
    CPY #&BF                               ; &2033: C0 BF  - X and Y contain the ADC value read (low,high)
    BCC c2045                              ; &2035: 90 0E
    LDA #&80                               ; &2037: A9 80
    STA l0032                              ; &2039: 85 32
    BNE c2045                              ; &203B: D0 08  - ALWAYS branch

; &203D referenced 1 time by &2031
c203d:
    CPY #&40                               ; &203D: C0 40
    BCS c2045                              ; &203F: B0 04
    LDA #&40                               ; &2041: A9 40
    STA l0032                              ; &2043: 85 32
; &2045 referenced 3 times by &2035, &203B, &203F
c2045:
    LDA #osbyte_read_adc_or_get_buffer_status  ; &2045: A9 80
    LDX #2                                 ; &2047: A2 02
    JSR osbyte                             ; &2049: 20 F4 FF  - Read the ADC conversion value for channel X=2
    CPY #&C0                               ; &204C: C0 C0  - X and Y contain the ADC value read (low,high)
    BCC c2086                              ; &204E: 90 36
    LDA l0497                              ; &2050: AD 97 04
    ORA #1                                 ; &2053: 09 01
    STA l0497                              ; &2055: 8D 97 04
    BNE c2086                              ; &2058: D0 2C  - ALWAYS branch

; &205A referenced 1 time by &2025
c205a:
    LDA l0023                              ; &205A: A5 23
    LSR A                                  ; &205C: 4A
    BCS c206c                              ; &205D: B0 0D
    LDX #&9E                               ; &205F: A2 9E
    JSR TestKeyPressed                     ; &2061: 20 2A 23
    BEQ c2077                              ; &2064: F0 11
    LDA #&80                               ; &2066: A9 80
    STA l0032                              ; &2068: 85 32
    BNE c2077                              ; &206A: D0 0B  - ALWAYS branch

; &206C referenced 1 time by &205D
c206c:
    LDX #&BD                               ; &206C: A2 BD
    JSR TestKeyPressed                     ; &206E: 20 2A 23
    BEQ c2077                              ; &2071: F0 04
    LDA #&40                               ; &2073: A9 40
    STA l0032                              ; &2075: 85 32
; &2077 referenced 3 times by &2064, &206A, &2071
c2077:
    LDX #&FF                               ; &2077: A2 FF
    JSR TestKeyPressed                     ; &2079: 20 2A 23
    BEQ c2086                              ; &207C: F0 08
    LDA l0497                              ; &207E: AD 97 04
    ORA #1                                 ; &2081: 09 01
    STA l0497                              ; &2083: 8D 97 04
; &2086 referenced 3 times by &204E, &2058, &207C
c2086:
    DEC l0021                              ; &2086: C6 21
    BPL c20b0                              ; &2088: 10 26
    INC l0021                              ; &208A: E6 21
    LDA l001d                              ; &208C: A5 1D
    BEQ c20b0                              ; &208E: F0 20
    LDA l002f                              ; &2090: A5 2F
    BEQ c20a1                              ; &2092: F0 0D
    LDA #osbyte_read_adc_or_get_buffer_status  ; &2094: A9 80
    LDX #0                                 ; &2096: A2 00
    JSR osbyte                             ; &2098: 20 F4 FF  - Read the channel number last used for an ADC conversion and joystick fire buttons (X=0)
    TXA                                    ; &209B: 8A  - X has the joystick fire buttons status in the lower two bits: bit 0=left button, bit 1=right button
    LSR A                                  ; &209C: 4A
    BCC c20b0                              ; &209D: 90 11
    BCS c20a8                              ; &209F: B0 07  - ALWAYS branch

; &20A1 referenced 1 time by &2092
c20a1:
    LDX #&B6                               ; &20A1: A2 B6
    JSR TestKeyPressed                     ; &20A3: 20 2A 23
    BEQ c20b0                              ; &20A6: F0 08
; &20A8 referenced 1 time by &209F
c20a8:
    LDA #1                                 ; &20A8: A9 01
    STA l0022                              ; &20AA: 85 22
    LDA #&19                               ; &20AC: A9 19
    STA l0021                              ; &20AE: 85 21
; &20B0 referenced 4 times by &2088, &208E, &209D, &20A6
c20b0:
    LDX l0033                              ; &20B0: A6 33
    BEQ c20bd                              ; &20B2: F0 09
    LDY l044b,X                            ; &20B4: BC 4B 04
    JSR CalcAngleBetweenEntities           ; &20B7: 20 71 1F
    STA l0558,X                            ; &20BA: 9D 58 05
; &20BD referenced 1 time by &20B2
c20bd:
    LDA l0400,X                            ; &20BD: BD 00 04
    STA l0033                              ; &20C0: 85 33
; &20C2 referenced 1 time by &20C6
loop_c20c2:
    LDA l0023                              ; &20C2: A5 23
    CMP l000e                              ; &20C4: C5 0E
    BEQ loop_c20c2                         ; &20C6: F0 FA
    STA l000e                              ; &20C8: 85 0E
    RTS                                    ; &20CA: 60

; &20CB referenced 1 time by &238B
ShowHighScoreTable:
    LDX #1                                 ; &20CB: A2 01
    JSR PrintVduMessage                    ; &20CD: 20 14 23
    LDX #&FF                               ; &20D0: A2 FF
; &20D2 referenced 1 time by &20E5
loop_c20d2:
    LDA l002e                              ; &20D2: A5 2E
; &20D4 referenced 1 time by &20DC
loop_c20d4:
    INX                                    ; &20D4: E8
    CPX #8                                 ; &20D5: E0 08
    BEQ c212b                              ; &20D7: F0 52
    CMP l04d0,X                            ; &20D9: DD D0 04
    BCC loop_c20d4                         ; &20DC: 90 F6
    BNE c20e7                              ; &20DE: D0 07
    LDA l002d                              ; &20E0: A5 2D
    CMP l04c8,X                            ; &20E2: DD C8 04
    BCC loop_c20d2                         ; &20E5: 90 EB
; &20E7 referenced 1 time by &20DE
c20e7:
    TXA                                    ; &20E7: 8A
    STA l0087                              ; &20E8: 85 87
    ASL A                                  ; &20EA: 0A
    ASL A                                  ; &20EB: 0A
    ASL A                                  ; &20EC: 0A
    ASL A                                  ; &20ED: 0A
    STA l0085                              ; &20EE: 85 85
    LDA #6                                 ; &20F0: A9 06
    STA l0086                              ; &20F2: 85 86
    LDY #&6F                               ; &20F4: A0 6F
; &20F6 referenced 1 time by &2116
c20f6:
    CPY l0085                              ; &20F6: C4 85
    BMI c2119                              ; &20F8: 30 1F
    LDX #&0F                               ; &20FA: A2 0F
; &20FC referenced 1 time by &2104
loop_c20fc:
    LDA l04d8,Y                            ; &20FC: B9 D8 04
    STA l04e8,Y                            ; &20FF: 99 E8 04
    DEY                                    ; &2102: 88
    DEX                                    ; &2103: CA
    BPL loop_c20fc                         ; &2104: 10 F6
    LDX l0086                              ; &2106: A6 86
    LDA l04c8,X                            ; &2108: BD C8 04
    STA l04c9,X                            ; &210B: 9D C9 04
    LDA l04d0,X                            ; &210E: BD D0 04
    STA l04d1,X                            ; &2111: 9D D1 04
    DEC l0086                              ; &2114: C6 86
    JMP c20f6                              ; &2116: 4C F6 20

; &2119 referenced 1 time by &20F8
c2119:
    LDA #&0D                               ; &2119: A9 0D
    INY                                    ; &211B: C8
    STA l04d8,Y                            ; &211C: 99 D8 04
    LDX l0087                              ; &211F: A6 87
    LDA l002d                              ; &2121: A5 2D
    STA l04c8,X                            ; &2123: 9D C8 04
    LDA l002e                              ; &2126: A5 2E
    STA l04d0,X                            ; &2128: 9D D0 04
; &212B referenced 1 time by &20D7
c212b:
    STX l0087                              ; &212B: 86 87
    LDX #0                                 ; &212D: A2 00
; &212F referenced 1 time by &21AB
c212f:
    LDA #&1F                               ; &212F: A9 1F
    JSR oswrch                             ; &2131: 20 EE FF  - Write character 31
    LDA #7                                 ; &2134: A9 07
    JSR oswrch                             ; &2136: 20 EE FF  - Write character 7
    TXA                                    ; &2139: 8A
    ASL A                                  ; &213A: 0A
    ADC #6                                 ; &213B: 69 06
    JSR oswrch                             ; &213D: 20 EE FF  - Write character
    TXA                                    ; &2140: 8A
    CLC                                    ; &2141: 18
    ADC #&31                               ; &2142: 69 31
    JSR oswrch                             ; &2144: 20 EE FF  - Write character
    LDA #&2E                               ; &2147: A9 2E
    JSR oswrch                             ; &2149: 20 EE FF  - Write character 46
    LDA #&20                               ; &214C: A9 20
    JSR oswrch                             ; &214E: 20 EE FF  - Write character 32
    STA l0088                              ; &2151: 85 88
    LDA l04c8,X                            ; &2153: BD C8 04
    STA l0084                              ; &2156: 85 84
    LDA l04d0,X                            ; &2158: BD D0 04
    STA l0085                              ; &215B: 85 85
    LDY #3                                 ; &215D: A0 03
; &215F referenced 1 time by &2189
c215f:
    LDA #3                                 ; &215F: A9 03
    STA l0086                              ; &2161: 85 86
    LDA #0                                 ; &2163: A9 00
; &2165 referenced 1 time by &216C
loop_c2165:
    ASL l0084                              ; &2165: 06 84
    ROL l0085                              ; &2167: 26 85
    ROL A                                  ; &2169: 2A
    DEC l0086                              ; &216A: C6 86
    BPL loop_c2165                         ; &216C: 10 F7
    CMP #0                                 ; &216E: C9 00
    BEQ c217c                              ; &2170: F0 0A
    PHA                                    ; &2172: 48
    LDA #&30                               ; &2173: A9 30
    STA l0088                              ; &2175: 85 88
    PLA                                    ; &2177: 68
    ORA #&30                               ; &2178: 09 30
    BNE c217e                              ; &217A: D0 02  - ALWAYS branch

; &217C referenced 1 time by &2170
c217c:
    LDA l0088                              ; &217C: A5 88
; &217E referenced 1 time by &217A
c217e:
    JSR oswrch                             ; &217E: 20 EE FF  - Write character
    CPX #0                                 ; &2181: E0 00
    BNE c2188                              ; &2183: D0 03
    STA HudHiScoreDigits,Y                 ; &2185: 99 4C 1D
; &2188 referenced 1 time by &2183
c2188:
    DEY                                    ; &2188: 88
    BPL c215f                              ; &2189: 10 D4
    LDA #&30                               ; &218B: A9 30
    JSR oswrch                             ; &218D: 20 EE FF  - Write character 48
    LDA #&20                               ; &2190: A9 20
    JSR oswrch                             ; &2192: 20 EE FF  - Write character 32
    TXA                                    ; &2195: 8A
    ASL A                                  ; &2196: 0A
    ASL A                                  ; &2197: 0A
    ASL A                                  ; &2198: 0A
    ASL A                                  ; &2199: 0A
    TAY                                    ; &219A: A8
; &219B referenced 1 time by &21A4
loop_c219b:
    LDA l04d8,Y                            ; &219B: B9 D8 04
    JSR oswrch                             ; &219E: 20 EE FF  - Write character
    INY                                    ; &21A1: C8
    CMP #&0D                               ; &21A2: C9 0D
    BNE loop_c219b                         ; &21A4: D0 F5
    INX                                    ; &21A6: E8
    CPX #8                                 ; &21A7: E0 08
    BCS c21ae                              ; &21A9: B0 03
    JMP c212f                              ; &21AB: 4C 2F 21

; &21AE referenced 1 time by &21A9
c21ae:
    LDA l0087                              ; &21AE: A5 87
    CMP #8                                 ; &21B0: C9 08
    BEQ c2215                              ; &21B2: F0 61
    LDX #2                                 ; &21B4: A2 02
    JSR PrintVduMessage                    ; &21B6: 20 14 23
    LDA l0087                              ; &21B9: A5 87
    ASL A                                  ; &21BB: 0A
    PHA                                    ; &21BC: 48
    ADC #6                                 ; &21BD: 69 06
    JSR oswrch                             ; &21BF: 20 EE FF  - Write character
    LDA #&86                               ; &21C2: A9 86
    JSR oswrch                             ; &21C4: 20 EE FF  - Write character 134
    LDA #osbyte_set_cursor_editing         ; &21C7: A9 04
    LDX #1                                 ; &21C9: A2 01
    JSR osbyte                             ; &21CB: 20 F4 FF  - Disable cursor editing (edit keys give ASCII 135-139) (X=1)
    LDA #osbyte_flush_buffer_class         ; &21CE: A9 0F
    LDX #1                                 ; &21D0: A2 01
    JSR osbyte                             ; &21D2: 20 F4 FF  - Flush input buffers (X non-zero)
    PLA                                    ; &21D5: 68
    ASL A                                  ; &21D6: 0A
    ASL A                                  ; &21D7: 0A
    ASL A                                  ; &21D8: 0A
    ADC #&D8                               ; &21D9: 69 D8
    STA l0084                              ; &21DB: 85 84
    LDA #4                                 ; &21DD: A9 04
    ADC #0                                 ; &21DF: 69 00
    STA l0085                              ; &21E1: 85 85
    LDY #0                                 ; &21E3: A0 00
; &21E5 referenced 7 times by &21EC, &21F7, &2202, &2208, &220C, &2212, &221A
c21e5:
    JSR osrdch                             ; &21E5: 20 E0 FF  - Read a character from the current input stream
    BCC c21fa                              ; &21E8: 90 10
    CMP #&1B                               ; &21EA: C9 1B  - A=character read
    BNE c21e5                              ; &21EC: D0 F7
    LDA #osbyte_acknowledge_escape         ; &21EE: A9 7E
    STY l0086                              ; &21F0: 84 86
    JSR osbyte                             ; &21F2: 20 F4 FF  - Clear escape condition and perform escape effects
    LDY l0086                              ; &21F5: A4 86
    JMP c21e5                              ; &21F7: 4C E5 21

; &21FA referenced 1 time by &21E8
c21fa:
    STA (l0084),Y                          ; &21FA: 91 84
    CMP #&0D                               ; &21FC: C9 0D
    BEQ c2215                              ; &21FE: F0 15
    CMP #&20                               ; &2200: C9 20
    BCC c21e5                              ; &2202: 90 E1
    CMP #&7F                               ; &2204: C9 7F
    BEQ c2218                              ; &2206: F0 10
    BCS c21e5                              ; &2208: B0 DB
    CPY #&0F                               ; &220A: C0 0F
    BEQ c21e5                              ; &220C: F0 D7
    INY                                    ; &220E: C8
; &220F referenced 1 time by &221D
loop_c220f:
    JSR oswrch                             ; &220F: 20 EE FF  - Write character
    JMP c21e5                              ; &2212: 4C E5 21

; &2215 referenced 2 times by &21B2, &21FE
c2215:
    JMP WaitStartPrompt                    ; &2215: 4C D1 1E

; &2218 referenced 1 time by &2206
c2218:
    CPY #0                                 ; &2218: C0 00
    BEQ c21e5                              ; &221A: F0 C9
    DEY                                    ; &221C: 88
    BPL loop_c220f                         ; &221D: 10 F0
; &221F referenced 2 times by &29E2, &2A41
DispatchCollision:
    STX l0035                              ; &221F: 86 35
    STY l0038                              ; &2221: 84 38
    LDA l006c,Y                            ; &2223: B9 6C 00
    STA l0039                              ; &2226: 85 39
    LDA l006c,X                            ; &2228: B5 6C
    CMP l0039                              ; &222A: C5 39
    BCS c2232                              ; &222C: B0 04
    LDX l0038                              ; &222E: A6 38
    LDY l0035                              ; &2230: A4 35
; &2232 referenced 1 time by &222C
c2232:
    STX l0036                              ; &2232: 86 36
    STY l0039                              ; &2234: 84 39
    LDA l006c,X                            ; &2236: B5 6C
    TAX                                    ; &2238: AA
    LDA l006c,Y                            ; &2239: B9 6C 00
    CLC                                    ; &223C: 18
    ADC CollisionRowOffsets,X              ; &223D: 7D 3A 1C
    ASL A                                  ; &2240: 0A
    TAX                                    ; &2241: AA
    LDA CollisionDispatchTable,X           ; &2242: BD 43 1C
    STA l2257                              ; &2245: 8D 57 22
    LDA l1c44,X                            ; &2248: BD 44 1C
    STA l2258                              ; &224B: 8D 58 22
    LDA l0002                              ; &224E: A5 02
    ORA #&40                               ; &2250: 09 40
    STA l0002                              ; &2252: 85 02
    LDX l0036                              ; &2254: A6 36
sub_c2256:
l2257 = sub_c2256+1
l2258 = sub_c2256+2
    JSR lffff                              ; &2256: 20 FF FF
; &2257 referenced 1 time by &2245
; &2258 referenced 1 time by &224B
    LDX l0035                              ; &2259: A6 35
    LDY l0038                              ; &225B: A4 38
    RTS                                    ; &225D: 60

; &225E referenced 1 time by &24F7
sub_c225e:
    ASL A                                  ; &225E: 0A
    ASL A                                  ; &225F: 0A
    ASL A                                  ; &2260: 0A
    ASL A                                  ; &2261: 0A
; &2262 referenced 2 times by &2504, &25A6
sub_c2262:
    STA l2277                              ; &2262: 8D 77 22
    TYA                                    ; &2265: 98
    ASL A                                  ; &2266: 0A
    ASL A                                  ; &2267: 0A
    ASL A                                  ; &2268: 0A
    ASL A                                  ; &2269: 0A
    ADC #&71                               ; &226A: 69 71
    STA l0084                              ; &226C: 85 84
    LDA #&30                               ; &226E: A9 30
    ADC #0                                 ; &2270: 69 00
    STA l0085                              ; &2272: 85 85
    ; Copy 15 bytes of memory from l0700
    LDY #0                                 ; &2274: A0 00
; &2276 referenced 1 time by &227E
loop_c2276:
l2277 = loop_c2276+1
    LDA l0700,Y                            ; &2276: B9 00 07
; &2277 referenced 1 time by &2262
    STA (l0084),Y                          ; &2279: 91 84
    INY                                    ; &227B: C8
    CPY #&0F                               ; &227C: C0 0F
    BNE loop_c2276                         ; &227E: D0 F6
    RTS                                    ; &2280: 60

; &2281 referenced 2 times by &24CB, &2F35
ActiveListInsert:
    STY l003a                              ; &2281: 84 3A
    LDY l0400                              ; &2283: AC 00 04
    TXA                                    ; &2286: 8A
    STA l0432,Y                            ; &2287: 99 32 04
    STA l0400                              ; &228A: 8D 00 04
    TYA                                    ; &228D: 98
    STA l0400,X                            ; &228E: 9D 00 04
    LDA #0                                 ; &2291: A9 00
    STA l0432,X                            ; &2293: 9D 32 04
    LDY l003a                              ; &2296: A4 3A
    RTS                                    ; &2298: 60

; &2299 referenced 2 times by &2B6F, &2FAE
ActiveListRemove:
    CPX l0033                              ; &2299: E4 33
    BNE c22a2                              ; &229B: D0 05
    LDA l0400,X                            ; &229D: BD 00 04
    STA l0033                              ; &22A0: 85 33
; &22A2 referenced 1 time by &229B
c22a2:
    STY l003a                              ; &22A2: 84 3A
    LDA l0432,X                            ; &22A4: BD 32 04
    LDY l0400,X                            ; &22A7: BC 00 04
    STA l0432,Y                            ; &22AA: 99 32 04
    TYA                                    ; &22AD: 98
    LDY l0432,X                            ; &22AE: BC 32 04
    STA l0400,Y                            ; &22B1: 99 00 04
    LDY l003a                              ; &22B4: A4 3A
    RTS                                    ; &22B6: 60

; &22B7 referenced 1 time by &2BDE
SecondaryListInsert:
    STY l003a                              ; &22B7: 84 3A
    LDY l0571                              ; &22B9: AC 71 05
    TXA                                    ; &22BC: 8A
    STA l0419,Y                            ; &22BD: 99 19 04
    STA l0571                              ; &22C0: 8D 71 05
    TYA                                    ; &22C3: 98
    STA l0571,X                            ; &22C4: 9D 71 05
    LDA #0                                 ; &22C7: A9 00
    STA l0419,X                            ; &22C9: 9D 19 04
    STA l0496,X                            ; &22CC: 9D 96 04
    INC l0005                              ; &22CF: E6 05
    INC l0018                              ; &22D1: E6 18
    LDY l003a                              ; &22D3: A4 3A
    RTS                                    ; &22D5: 60

; &22D6 referenced 3 times by &2BD9, &2EC6, &2ED9
SecondaryListRemove:
    STY l003a                              ; &22D6: 84 3A
    LDA l0419,X                            ; &22D8: BD 19 04
    LDY l0571,X                            ; &22DB: BC 71 05
    STA l0419,Y                            ; &22DE: 99 19 04
    TYA                                    ; &22E1: 98
    LDY l0419,X                            ; &22E2: BC 19 04
    STA l0571,Y                            ; &22E5: 99 71 05
    DEC l0005                              ; &22E8: C6 05
    DEC l0018                              ; &22EA: C6 18
    LDA #&80                               ; &22EC: A9 80
    STA l0496,X                            ; &22EE: 9D 96 04
    LDY l003a                              ; &22F1: A4 3A
    RTS                                    ; &22F3: 60

; &22F4 referenced 2 times by &1F17, &2485
NextRandomByte:
    STY l003a                              ; &22F4: 84 3A
    LDY #&10                               ; &22F6: A0 10
; &22F8 referenced 1 time by &22FC
loop_c22f8:
    JSR StepPRNG                           ; &22F8: 20 01 23
    DEY                                    ; &22FB: 88
    BNE loop_c22f8                         ; &22FC: D0 FA
    LDY l003a                              ; &22FE: A4 3A
    RTS                                    ; &2300: 60

; &2301 referenced 5 times by &22F8, &2D6A, &2DB3, &2E41, &2E88
StepPRNG:
    LDA l0026                              ; &2301: A5 26
    AND #&0A                               ; &2303: 29 0A
    ADC #6                                 ; &2305: 69 06
    AND #8                                 ; &2307: 29 08
    CMP #8                                 ; &2309: C9 08
    ROR l0029                              ; &230B: 66 29
    ROR l0028                              ; &230D: 66 28
    ROR l0027                              ; &230F: 66 27
    ROR l0026                              ; &2311: 66 26
    RTS                                    ; &2313: 60

; &2314 referenced 7 times by &1ED3, &1EE5, &2017, &20CD, &21B6, &233B, &2509
PrintVduMessage:
    LDA VduMessagePtrLo,X                  ; &2314: BD 19 1D
    STA l0084                              ; &2317: 85 84
    LDA VduMessagePtrHi,X                  ; &2319: BD 21 1D
    STA l0085                              ; &231C: 85 85
    ; print message
    LDY VduMessageLen,X                    ; &231E: BC 29 1D
; &2321 referenced 1 time by &2327
loop_c2321:
    LDA (l0084),Y                          ; &2321: B1 84
    JSR oswrch                             ; &2323: 20 EE FF  - Write character
    DEY                                    ; &2326: 88
    BPL loop_c2321                         ; &2327: 10 F8
    RTS                                    ; &2329: 60

; &232A referenced 8 times by &1E8C, &1E9D, &1EF0, &2061, &206E, &2079, &20A3, &234F
TestKeyPressed:
    LDY #&FF                               ; &232A: A0 FF
    LDA #osbyte_inkey                      ; &232C: A9 81
    JSR osbyte                             ; &232E: 20 F4 FF  - Read a specific key (or read machine type)
    TXA                                    ; &2331: 8A
    RTS                                    ; &2332: 60

; &2333 referenced 1 time by &4251
GameEntry:
    JSR InitSystemAndTitle                 ; &2333: 20 08 1F
; &2336 referenced 1 time by &238E
c2336:
    JSR ResetNewGame                       ; &2336: 20 FD 1F
; &2339 referenced 2 times by &2383, &2389
c2339:
    LDX #4                                 ; &2339: A2 04
    JSR PrintVduMessage                    ; &233B: 20 14 23
    JSR InitWave                           ; &233E: 20 91 23
; &2341 referenced 2 times by &2376, &237A
c2341:
    JSR ReadPlayerInput                    ; &2341: 20 23 20
    JSR UpdateAllEntities                  ; &2344: 20 13 25
    LDA l0023                              ; &2347: A5 23
    AND #&1F                               ; &2349: 29 1F
    BNE c235f                              ; &234B: D0 12
    LDX #&8F                               ; &234D: A2 8F
    JSR TestKeyPressed                     ; &234F: 20 2A 23
    BEQ c2370                              ; &2352: F0 1C
    LDX #&13                               ; &2354: A2 13
    JSR PlaySoundPreset                    ; &2356: 20 E0 1F
    LDA #0                                 ; &2359: A9 00
    STA l002e                              ; &235B: 85 2E
    BEQ c238b                              ; &235D: F0 2C  - ALWAYS branch

; &235F referenced 1 time by &234B
c235f:
    CMP #&0A                               ; &235F: C9 0A
    BNE c2369                              ; &2361: D0 06
    JSR CheckKeySoundOn                    ; &2363: 20 8A 1E
    JMP c2370                              ; &2366: 4C 70 23

; &2369 referenced 1 time by &2361
c2369:
    CMP #&15                               ; &2369: C9 15
    BNE c2370                              ; &236B: D0 03
    JSR CheckKeySoundOff                   ; &236D: 20 9B 1E
; &2370 referenced 3 times by &2352, &2366, &236B
c2370:
    LDA l0001                              ; &2370: A5 01
    AND l0009                              ; &2372: 25 09
    ORA l000a                              ; &2374: 05 0A
    BNE c2341                              ; &2376: D0 C9
    DEC l000b                              ; &2378: C6 0B
    BPL c2341                              ; &237A: 10 C5
    LDX #&13                               ; &237C: A2 13
    JSR PlaySoundPreset                    ; &237E: 20 E0 1F
    LDA l0001                              ; &2381: A5 01
    BNE c2339                              ; &2383: D0 B4
    LDA l000d                              ; &2385: A5 0D
    CMP #1                                 ; &2387: C9 01
    BNE c2339                              ; &2389: D0 AE
; &238B referenced 1 time by &235D
c238b:
    JSR ShowHighScoreTable                 ; &238B: 20 CB 20
    JMP c2336                              ; &238E: 4C 36 23

; &2391 referenced 1 time by &233E
InitWave:
    LDA #&32                               ; &2391: A9 32
    STA l000b                              ; &2393: 85 0B
    LDA #0                                 ; &2395: A9 00
    STA l000a                              ; &2397: 85 0A
    STA l001c                              ; &2399: 85 1C
    STA l0000                              ; &239B: 85 00
    STA l0005                              ; &239D: 85 05
    STA l0018                              ; &239F: 85 18
    STA l0432                              ; &23A1: 8D 32 04
    STA l0400                              ; &23A4: 8D 00 04
    STA l0571                              ; &23A7: 8D 71 05
    STA l0419                              ; &23AA: 8D 19 04
    STA l0033                              ; &23AD: 85 33
    STA l0055                              ; &23AF: 85 55
    STA l0004                              ; &23B1: 85 04
    STA l05bd                              ; &23B3: 8D BD 05
    STA l0497                              ; &23B6: 8D 97 04
    STA l0021                              ; FIX: zero player fire cooldown on wave start
    STA l0022                              ; &23B9: 85 22
    STA l0032                              ; &23BB: 85 32
    LDA #&FF                               ; &23BD: A9 FF
    STA l05ef                              ; &23BF: 8D EF 05
    STA l063a                              ; &23C2: 8D 3A 06
    LDA #&6F                               ; &23C5: A9 6F
    STA l0653                              ; &23C7: 8D 53 06
    LDA #&4A                               ; &23CA: A9 4A
    STA l0608                              ; &23CC: 8D 08 06
    LDA #4                                 ; &23CF: A9 04
    STA l006d                              ; &23D1: 85 6D
    LDA #&18                               ; &23D3: A9 18
    STA l047e                              ; &23D5: 8D 7E 04
    LDA l000d                              ; &23D8: A5 0D
    ASL l0001                              ; &23DA: 06 01
    SED                                    ; &23DC: F8
    SBC #0                                 ; &23DD: E9 00
    CLD                                    ; &23DF: D8
    STA l000d                              ; &23E0: 85 0D
    ASL l0001                              ; &23E2: 06 01
    BEQ c2427                              ; &23E4: F0 41
    SED                                    ; &23E6: F8
    LDA l000d                              ; &23E7: A5 0D
    CLC                                    ; &23E9: 18
    ADC l000c                              ; &23EA: 65 0C
    STA l000d                              ; &23EC: 85 0D
    CLD                                    ; &23EE: D8
    DEC l002a                              ; &23EF: C6 2A
    BNE c2411                              ; &23F1: D0 1E
    INC l000f                              ; &23F3: E6 0F
    LDA #8                                 ; &23F5: A9 08
    CMP l000f                              ; &23F7: C5 0F
    BNE c2401                              ; &23F9: D0 06
    LDA #2                                 ; &23FB: A9 02
    STA l000f                              ; &23FD: 85 0F
    LSR l000c                              ; &23FF: 46 0C
; &2401 referenced 1 time by &23F9
c2401:
    LDA l000f                              ; &2401: A5 0F
    STA l0019                              ; &2403: 85 19
    STA l002a                              ; &2405: 85 2A
    DEC l002a                              ; &2407: C6 2A
    LDA #0                                 ; &2409: A9 00
    STA l001a                              ; &240B: 85 1A
    STA l001b                              ; &240D: 85 1B
    BEQ c2427                              ; &240F: F0 16  - ALWAYS branch

; &2411 referenced 1 time by &23F1
c2411:
    LDA l0019                              ; &2411: A5 19
    LSR A                                  ; &2413: 4A
    STA l0084                              ; &2414: 85 84
    ADC #0                                 ; &2416: 69 00
    STA l0019                              ; &2418: 85 19
    LDA l001a                              ; &241A: A5 1A
    LSR A                                  ; &241C: 4A
    PHA                                    ; &241D: 48
    ADC l0084                              ; &241E: 65 84
    STA l001a                              ; &2420: 85 1A
    PLA                                    ; &2422: 68
    ADC l001b                              ; &2423: 65 1B
    STA l001b                              ; &2425: 85 1B
; &2427 referenced 2 times by &23E4, &240F
c2427:
    LDA #8                                 ; &2427: A9 08
    SEC                                    ; &2429: 38
    SBC l000f                              ; &242A: E5 0F
    CMP #3                                 ; &242C: C9 03
    BCC c2432                              ; &242E: 90 02
    LDA #2                                 ; &2430: A9 02
; &2432 referenced 1 time by &242E
c2432:
    STA l0010                              ; &2432: 85 10
    LDA #4                                 ; &2434: A9 04
    STA l001d                              ; &2436: 85 1D
    LDA #3                                 ; &2438: A9 03
    STA l0008                              ; &243A: 85 08
    LDX #&12                               ; &243C: A2 12
    STX l044b                              ; &243E: 8E 4B 04
; &2441 referenced 1 time by &244C
loop_c2441:
    TXA                                    ; &2441: 8A
    STA l044a,X                            ; &2442: 9D 4A 04
    LDA #0                                 ; &2445: A9 00
    STA l006c,X                            ; &2447: 95 6C
    INX                                    ; &2449: E8
    CPX #&19                               ; &244A: E0 19
    BCC loop_c2441                         ; &244C: 90 F3
    STA l044a,X                            ; &244E: 9D 4A 04
    LDA l000f                              ; &2451: A5 0F
    STA l0009                              ; &2453: 85 09
    STA l0086                              ; &2455: 85 86
    LDA #8                                 ; &2457: A9 08
    STA l0085                              ; &2459: 85 85
    LDA #0                                 ; &245B: A9 00
    STA l0084                              ; &245D: 85 84
    LDX #&11                               ; &245F: A2 11
    STA l003c,X                            ; &2461: 95 3C
    STX l0054                              ; &2463: 86 54
    LDY l001b                              ; &2465: A4 1B
    LDA l0019                              ; &2467: A5 19
    PHA                                    ; &2469: 48
    LDA l001a                              ; &246A: A5 1A
    PHA                                    ; &246C: 48
; &246D referenced 1 time by &24DD
c246d:
    LDA #0                                 ; &246D: A9 00
    STA l0639,X                            ; &246F: 9D 39 06
    STA l05ee,X                            ; &2472: 9D EE 05
    STA l05bc,X                            ; &2475: 9D BC 05
    STA l04af,X                            ; &2478: 9D AF 04
    LDA l0084                              ; &247B: A5 84
    STA l0652,X                            ; &247D: 9D 52 06
    CLC                                    ; &2480: 18
    ADC #7                                 ; &2481: 69 07
    STA l0084                              ; &2483: 85 84
    JSR NextRandomByte                     ; &2485: 20 F4 22
    LDA l0026                              ; &2488: A5 26
    LSR A                                  ; &248A: 4A
    ADC #&0A                               ; &248B: 69 0A
    STA l0607,X                            ; &248D: 9D 07 06
    LDA l0027                              ; &2490: A5 27
    AND #&1F                               ; &2492: 29 1F
    STA l047d,X                            ; &2494: 9D 7D 04
    TXA                                    ; &2497: 8A
    STA l0055,X                            ; &2498: 95 55
    STA l003b,X                            ; &249A: 95 3B
    LSR A                                  ; &249C: 4A
    BCC c24d1                              ; &249D: 90 32
    DEC l0086                              ; &249F: C6 86
    BMI c24d1                              ; &24A1: 30 2E
; &24A3 referenced 1 time by &24AA
loop_c24a3:
    DEY                                    ; &24A3: 88
    BPL c24ac                              ; &24A4: 10 06
    DEC l0085                              ; &24A6: C6 85
    PLA                                    ; &24A8: 68
    TAY                                    ; &24A9: A8
    BPL loop_c24a3                         ; &24AA: 10 F7
; &24AC referenced 1 time by &24A4
c24ac:
    LDA l0085                              ; &24AC: A5 85
    STA l006c,X                            ; &24AE: 95 6C
    CMP #7                                 ; &24B0: C9 07
    BCC c24b9                              ; &24B2: 90 05
    LDA #&80                               ; &24B4: A9 80
    STA l05bc,X                            ; &24B6: 9D BC 05
; &24B9 referenced 1 time by &24B2
c24b9:
    LDA #1                                 ; &24B9: A9 01
    STA l044b,X                            ; &24BB: 9D 4B 04
    LDA #0                                 ; &24BE: A9 00
    STA l0496,X                            ; &24C0: 9D 96 04
    LDA #8                                 ; &24C3: A9 08
    STA l0558,X                            ; &24C5: 9D 58 05
    STA l0464,X                            ; &24C8: 9D 64 04
    JSR ActiveListInsert                   ; &24CB: 20 81 22
    JMP c24da                              ; &24CE: 4C DA 24

; &24D1 referenced 2 times by &249D, &24A1
c24d1:
    LDA #&80                               ; &24D1: A9 80
    STA l0496,X                            ; &24D3: 9D 96 04
    LDA #1                                 ; &24D6: A9 01
    STA l006c,X                            ; &24D8: 95 6C
; &24DA referenced 1 time by &24CE
c24da:
    DEX                                    ; &24DA: CA
    CPX #1                                 ; &24DB: E0 01
    BNE c246d                              ; &24DD: D0 8E
    LDX #&11                               ; &24DF: A2 11
; &24E1 referenced 1 time by &24E5
loop_c24e1:
    JSR DrawEntitySprite                   ; &24E1: 20 AA 25
    DEX                                    ; &24E4: CA
    BNE loop_c24e1                         ; &24E5: D0 FA
    LDA #1                                 ; &24E7: A9 01
    STA l0056                              ; &24E9: 85 56
    STA l003c                              ; &24EB: 85 3C
    LDA #&FF                               ; &24ED: A9 FF
    STA l0001                              ; &24EF: 85 01
    LDA l000d                              ; &24F1: A5 0D
    AND #&0F                               ; &24F3: 29 0F
    LDY #&0E                               ; &24F5: A0 0E
    JSR sub_c225e                          ; &24F7: 20 5E 22
    LDA l000d                              ; &24FA: A5 0D
    AND #&F0                               ; &24FC: 29 F0
    BNE c2502                              ; &24FE: D0 02
    LDA #&A0                               ; &2500: A9 A0
; &2502 referenced 1 time by &24FE
c2502:
    LDY #&0D                               ; &2502: A0 0D
    JSR sub_c2262                          ; &2504: 20 62 22
    LDX #5                                 ; &2507: A2 05
    JSR PrintVduMessage                    ; &2509: 20 14 23
    LDA #0                                 ; &250C: A9 00
    STA l0023                              ; &250E: 85 23
    STA l000e                              ; &2510: 85 0E
    RTS                                    ; &2512: 60

; &2513 referenced 1 time by &2344
UpdateAllEntities:
    LDA l000b                              ; &2513: A5 0B
    CMP #&32                               ; &2515: C9 32
    BNE c257d                              ; &2517: D0 64
; &2519 referenced 1 time by &2527
loop_c2519:
    LDA #0                                 ; &2519: A9 00
    STA l0011                              ; &251B: 85 11
    LDX l0054                              ; &251D: A6 54
    BNE c252b                              ; &251F: D0 0A
; &2521 referenced 5 times by &2534, &2539, &254C, &2570, &257A
c2521:
    LDX l0012                              ; &2521: A6 12
    BNE c252b                              ; &2523: D0 06
    LDA l0011                              ; &2525: A5 11
    BNE loop_c2519                         ; &2527: D0 F0
    BEQ c257d                              ; &2529: F0 52  - ALWAYS branch

; &252B referenced 2 times by &251F, &2523
c252b:
    LDA l0054,X                            ; &252B: B5 54
    STA l0012                              ; &252D: 85 12
    LDA l000e                              ; &252F: A5 0E
    CMP l05d5,X                            ; &2531: DD D5 05
    BEQ c2521                              ; &2534: F0 EB
    LDA l0496,X                            ; &2536: BD 96 04
    BMI c2521                              ; &2539: 30 E6
    LDA user_via_t2c_h                     ; &253B: AD 69 FE
    ASL A                                  ; &253E: 0A
    ADC l0652,X                            ; &253F: 7D 52 06
    CMP #&DF                               ; &2542: C9 DF
    BCC c254e                              ; &2544: 90 08
    CMP #&F8                               ; &2546: C9 F8
    BCS c254e                              ; &2548: B0 04
    INC l0011                              ; &254A: E6 11
    BCC c2521                              ; &254C: 90 D3  - ALWAYS branch

; &254E referenced 2 times by &2544, &2548
c254e:
    LDA #0                                 ; &254E: A9 00
    STA l0002                              ; &2550: 85 02
    STX l0003                              ; &2552: 86 03
    LDA l006c,X                            ; &2554: B5 6C
    ASL A                                  ; &2556: 0A
    TAY                                    ; &2557: A8
    LDA EntityUpdateTable,Y                ; &2558: B9 07 1D
    STA l2565                              ; &255B: 8D 65 25
    LDA l1d08,Y                            ; &255E: B9 08 1D
    STA l2566                              ; &2561: 8D 66 25
sub_c2564:
l2565 = sub_c2564+1
l2566 = sub_c2564+2
    JSR lffff                              ; &2564: 20 FF FF
; &2565 referenced 1 time by &255B
; &2566 referenced 1 time by &2561
    LDX l0003                              ; &2567: A6 03
    LDA l000e                              ; &2569: A5 0E
    STA l05d5,X                            ; &256B: 9D D5 05
    LDA l0002                              ; &256E: A5 02
    BMI c2521                              ; &2570: 30 AF
    JSR EraseEntitySprite                  ; &2572: 20 3C 28
    LDX l0003                              ; &2575: A6 03
    JSR DrawEntitySprite                   ; &2577: 20 AA 25
    JMP c2521                              ; &257A: 4C 21 25

; &257D referenced 2 times by &2517, &2529
c257d:
    DEC l0004                              ; &257D: C6 04
    BPL c258d                              ; &257F: 10 0C
    LDA l002d                              ; &2581: A5 2D
    STA l0006                              ; &2583: 85 06
    LDA l002e                              ; &2585: A5 2E
    STA l0007                              ; &2587: 85 07
    LDA #3                                 ; &2589: A9 03
    STA l0004                              ; &258B: 85 04
; &258D referenced 1 time by &257F
c258d:
    LDA l0006                              ; &258D: A5 06
    ORA l0007                              ; &258F: 05 07
    BNE c2598                              ; &2591: D0 05
    LDA #&A0                               ; FIX: blank glyph (&07A0) clears stale digits on 100,000 rollover
    BNE c25a4                              ; ALWAYS branch

; &2598 referenced 1 time by &2591
c2598:
    LDX #4                                 ; &2598: A2 04
    LDA #0                                 ; &259A: A9 00
; &259C referenced 1 time by &25A2
loop_c259c:
    LSR l0007                              ; &259C: 46 07
    ROR l0006                              ; &259E: 66 06
    ROR A                                  ; &25A0: 6A
    DEX                                    ; &25A1: CA
    BNE loop_c259c                         ; &25A2: D0 F8
c25a4:
    LDY l0004                              ; &25A4: A4 04
    JMP sub_c2262                          ; &25A6: tail-call (saves 1 byte & 12 cycles)

; &25AA referenced 4 times by &24E1, &2577, &2B0F, &2FCE
DrawEntitySprite:
    JSR CalcScreenAddress                  ; &25AA: 20 97 28
    LDY l006c,X                            ; &25AD: B4 6C
    BNE c25b4                              ; &25AF: D0 03
    JMP c27fa                              ; &25B1: 4C FA 27

; &25B4 referenced 1 time by &25AF
c25b4:
    LDA #0                                 ; &25B4: A9 00
    STA l0086                              ; &25B6: 85 86
    STA l0087                              ; &25B8: 85 87
    LDA l05bc,X                            ; &25BA: BD BC 05
    BPL c25c3                              ; &25BD: 10 04
    AND #&7F                               ; &25BF: 29 7F
    BPL c25d8                              ; &25C1: 10 15  - ALWAYS branch

; &25C3 referenced 1 time by &25BD
c25c3:
    STA l0084                              ; &25C3: 85 84
    CPY #1                                 ; &25C5: C0 01
    BNE c25cc                              ; &25C7: D0 03
    TAY                                    ; &25C9: A8
    BPL c25cf                              ; &25CA: 10 03
; &25CC referenced 1 time by &25C7
c25cc:
    LDY l047d,X                            ; &25CC: BC 7D 04
; &25CF referenced 1 time by &25CA
c25cf:
    LDA AngleSpriteTransformTable,Y        ; &25CF: B9 E4 1B
    LSR A                                  ; &25D2: 4A
    ROL l0086                              ; &25D3: 26 86
    LSR A                                  ; &25D5: 4A
    ROL l0087                              ; &25D6: 26 87
; &25D8 referenced 1 time by &25C1
c25d8:
    STA l0088                              ; &25D8: 85 88
    LDA l0620,X                            ; &25DA: BD 20 06
    EOR l0087                              ; &25DD: 45 87
    PHA                                    ; &25DF: 48
    CLC                                    ; &25E0: 18
    ADC #>ShiftTable0                      ; &25E1: 69 0E
    STA l0020                              ; &25E3: 85 20
    PLA                                    ; &25E5: 68
    EOR l0086                              ; &25E6: 45 86
    TAY                                    ; &25E8: A8
    LDA SpriteEdgeMaskTable,Y              ; &25E9: B9 A5 1C
    STA l0089                              ; &25EC: 85 89
    STX l0034                              ; &25EE: 86 34
    LDY l006c,X                            ; &25F0: B4 6C
    LDA l0088                              ; &25F2: A5 88
    LDX EntityAngleShiftTable,Y            ; &25F4: BE 04 1C
    BEQ c25fd                              ; &25F7: F0 04
; &25F9 referenced 1 time by &25FB
loop_c25f9:
    LSR A                                  ; &25F9: 4A
    DEX                                    ; &25FA: CA
    BNE loop_c25f9                         ; &25FB: D0 FC
; &25FD referenced 1 time by &25F7
c25fd:
    LDX EntityAnimStrideTable,Y            ; &25FD: BE C1 1C
    CLC                                    ; &2600: 18
    BEQ c2608                              ; &2601: F0 05
; &2603 referenced 1 time by &2606
loop_c2603:
    ADC l0084                              ; &2603: 65 84
    DEX                                    ; &2605: CA
    BNE loop_c2603                         ; &2606: D0 FB
; &2608 referenced 1 time by &2601
c2608:
    TAX                                    ; &2608: AA
    LDA SpriteFrameOffsetLo,X              ; &2609: BD AD 1C
    ADC SpriteBasePtrLo,Y                  ; &260C: 79 CC 1C
    PHA                                    ; &260F: 48
    LDA SpriteFrameOffsetHi,X              ; &2610: BD B7 1C
    ADC SpriteBasePtrHi,Y                  ; &2613: 79 D5 1C
    PHA                                    ; &2616: 48
    LDA l0087                              ; &2617: A5 87
    BEQ c261e                              ; &2619: F0 03
    JMP c2707                              ; &261B: 4C 07 27

; &261E referenced 1 time by &2619
c261e:
    LDA l0086                              ; &261E: A5 86
    BNE c2695                              ; &2620: D0 73
    PLA                                    ; &2622: 68
    STA l263a                              ; &2623: 8D 3A 26
    STA l264c                              ; &2626: 8D 4C 26
    STA l265e                              ; &2629: 8D 5E 26
    PLA                                    ; &262C: 68
    STA l2639                              ; &262D: 8D 39 26
    STA l264b                              ; &2630: 8D 4B 26
    STA l265d                              ; &2633: 8D 5D 26
    LDX #0                                 ; &2636: A2 00
; &2638 referenced 2 times by &267E, &2690
c2638:
l2639 = c2638+1
l263a = c2638+2
    LDY lffff,X                            ; &2638: BC FF FF
; &2639 referenced 1 time by &262D
; &263A referenced 1 time by &2623
    LDA (l001f),Y                          ; &263B: B1 1F
    AND l0089                              ; &263D: 25 89
    STA l0084                              ; &263F: 85 84
    EOR (l001f),Y                          ; &2641: 51 1F
    LDY #0                                 ; &2643: A0 00
    EOR (l0024),Y                          ; &2645: 51 24
    STA (l0024),Y                          ; &2647: 91 24
    INX                                    ; &2649: E8
sub_c264a:
l264b = sub_c264a+1
l264c = sub_c264a+2
    LDY lffff,X                            ; &264A: BC FF FF
; &264B referenced 1 time by &2630
; &264C referenced 1 time by &2626
    LDA (l001f),Y                          ; &264D: B1 1F
    AND l0089                              ; &264F: 25 89
    STA l0085                              ; &2651: 85 85
    EOR (l001f),Y                          ; &2653: 51 1F
    ORA l0084                              ; &2655: 05 84
    LDY #8                                 ; &2657: A0 08
    STA (l0024),Y                          ; &2659: 91 24
    INX                                    ; &265B: E8
sub_c265c:
l265d = sub_c265c+1
l265e = sub_c265c+2
    LDY lffff,X                            ; &265C: BC FF FF
; &265D referenced 1 time by &2633
; &265E referenced 1 time by &2629
    LDA (l001f),Y                          ; &265F: B1 1F
    AND l0089                              ; &2661: 25 89
    PHA                                    ; &2663: 48
    EOR (l001f),Y                          ; &2664: 51 1F
    ORA l0085                              ; &2666: 05 85
    LDY #&10                               ; &2668: A0 10
    STA (l0024),Y                          ; &266A: 91 24
    PLA                                    ; &266C: 68
    LDY #&18                               ; &266D: A0 18
    EOR (l0024),Y                          ; &266F: 51 24
    STA (l0024),Y                          ; &2671: 91 24
    INX                                    ; &2673: E8
    CPX #&24                               ; &2674: E0 24
    BCS c2692                              ; &2676: B0 1A
    INC l0024                              ; &2678: E6 24
    LDA l0024                              ; &267A: A5 24
    AND #7                                 ; &267C: 29 07
    BNE c2638                              ; &267E: D0 B8
    LDA l0024                              ; &2680: A5 24
    BNE c2686                              ; &2682: D0 02
    INC l0025                              ; &2684: E6 25
; &2686 referenced 1 time by &2682
c2686:
    ADC #&78                               ; &2686: 69 78
    STA l0024                              ; &2688: 85 24
    LDA l0025                              ; &268A: A5 25
    ADC #2                                 ; &268C: 69 02
    STA l0025                              ; &268E: 85 25
    BCC c2638                              ; &2690: 90 A6
; &2692 referenced 1 time by &2676
c2692:
    LDX l0034                              ; &2692: A6 34
    RTS                                    ; &2694: 60

; &2695 referenced 1 time by &2620
c2695:
    PLA                                    ; &2695: 68
    STA l26ae                              ; &2696: 8D AE 26
    STA l26c0                              ; &2699: 8D C0 26
    STA l26d2                              ; &269C: 8D D2 26
    PLA                                    ; &269F: 68
    STA l26ad                              ; &26A0: 8D AD 26
    STA l26bf                              ; &26A3: 8D BF 26
    STA l26d1                              ; &26A6: 8D D1 26
    CLC                                    ; &26A9: 18
    LDX #&23                               ; &26AA: A2 23
; &26AC referenced 2 times by &26F0, &2702
c26ac:
l26ad = c26ac+1
l26ae = c26ac+2
    LDY lffff,X                            ; &26AC: BC FF FF
; &26AD referenced 1 time by &26A0
; &26AE referenced 1 time by &2696
    LDA (l001f),Y                          ; &26AF: B1 1F
    AND l0089                              ; &26B1: 25 89
    STA l0084                              ; &26B3: 85 84
    EOR (l001f),Y                          ; &26B5: 51 1F
    LDY #&18                               ; &26B7: A0 18
    EOR (l0024),Y                          ; &26B9: 51 24
    STA (l0024),Y                          ; &26BB: 91 24
    DEX                                    ; &26BD: CA
sub_c26be:
l26bf = sub_c26be+1
l26c0 = sub_c26be+2
    LDY lffff,X                            ; &26BE: BC FF FF
; &26BF referenced 1 time by &26A3
; &26C0 referenced 1 time by &2699
    LDA (l001f),Y                          ; &26C1: B1 1F
    AND l0089                              ; &26C3: 25 89
    STA l0085                              ; &26C5: 85 85
    EOR (l001f),Y                          ; &26C7: 51 1F
    ORA l0084                              ; &26C9: 05 84
    LDY #&10                               ; &26CB: A0 10
    STA (l0024),Y                          ; &26CD: 91 24
    DEX                                    ; &26CF: CA
sub_c26d0:
l26d1 = sub_c26d0+1
l26d2 = sub_c26d0+2
    LDY lffff,X                            ; &26D0: BC FF FF
; &26D1 referenced 1 time by &26A6
; &26D2 referenced 1 time by &269C
    LDA (l001f),Y                          ; &26D3: B1 1F
    AND l0089                              ; &26D5: 25 89
    PHA                                    ; &26D7: 48
    EOR (l001f),Y                          ; &26D8: 51 1F
    ORA l0085                              ; &26DA: 05 85
    LDY #8                                 ; &26DC: A0 08
    STA (l0024),Y                          ; &26DE: 91 24
    PLA                                    ; &26E0: 68
    LDY #0                                 ; &26E1: A0 00
    EOR (l0024),Y                          ; &26E3: 51 24
    STA (l0024),Y                          ; &26E5: 91 24
    DEX                                    ; &26E7: CA
    BMI c2704                              ; &26E8: 30 1A
    INC l0024                              ; &26EA: E6 24
    LDA l0024                              ; &26EC: A5 24
    AND #7                                 ; &26EE: 29 07
    BNE c26ac                              ; &26F0: D0 BA
    LDA l0024                              ; &26F2: A5 24
    BNE c26f8                              ; &26F4: D0 02
    INC l0025                              ; &26F6: E6 25
; &26F8 referenced 1 time by &26F4
c26f8:
    ADC #&78                               ; &26F8: 69 78
    STA l0024                              ; &26FA: 85 24
    LDA l0025                              ; &26FC: A5 25
    ADC #2                                 ; &26FE: 69 02
    STA l0025                              ; &2700: 85 25
    BCC c26ac                              ; &2702: 90 A8
; &2704 referenced 1 time by &26E8
c2704:
    LDX l0034                              ; &2704: A6 34
    RTS                                    ; &2706: 60

; &2707 referenced 1 time by &261B
c2707:
    LDA l0086                              ; &2707: A5 86
    BNE c277e                              ; &2709: D0 73
    PLA                                    ; &270B: 68
    STA l2723                              ; &270C: 8D 23 27
    STA l2735                              ; &270F: 8D 35 27
    STA l2747                              ; &2712: 8D 47 27
    PLA                                    ; &2715: 68
    STA l2722                              ; &2716: 8D 22 27
    STA l2734                              ; &2719: 8D 34 27
    STA l2746                              ; &271C: 8D 46 27
    LDX #0                                 ; &271F: A2 00
; &2721 referenced 2 times by &2767, &2779
c2721:
l2722 = c2721+1
l2723 = c2721+2
    LDY lffff,X                            ; &2721: BC FF FF
; &2722 referenced 1 time by &2716
; &2723 referenced 1 time by &270C
    LDA (l001f),Y                          ; &2724: B1 1F
    AND l0089                              ; &2726: 25 89
    STA l0084                              ; &2728: 85 84
    EOR (l001f),Y                          ; &272A: 51 1F
    LDY #&18                               ; &272C: A0 18
    EOR (l0024),Y                          ; &272E: 51 24
    STA (l0024),Y                          ; &2730: 91 24
    INX                                    ; &2732: E8
sub_c2733:
l2734 = sub_c2733+1
l2735 = sub_c2733+2
    LDY lffff,X                            ; &2733: BC FF FF
; &2734 referenced 1 time by &2719
; &2735 referenced 1 time by &270F
    LDA (l001f),Y                          ; &2736: B1 1F
    AND l0089                              ; &2738: 25 89
    STA l0085                              ; &273A: 85 85
    EOR (l001f),Y                          ; &273C: 51 1F
    ORA l0084                              ; &273E: 05 84
    LDY #&10                               ; &2740: A0 10
    STA (l0024),Y                          ; &2742: 91 24
    INX                                    ; &2744: E8
sub_c2745:
l2746 = sub_c2745+1
l2747 = sub_c2745+2
    LDY lffff,X                            ; &2745: BC FF FF
; &2746 referenced 1 time by &271C
; &2747 referenced 1 time by &2712
    LDA (l001f),Y                          ; &2748: B1 1F
    AND l0089                              ; &274A: 25 89
    PHA                                    ; &274C: 48
    EOR (l001f),Y                          ; &274D: 51 1F
    ORA l0085                              ; &274F: 05 85
    LDY #8                                 ; &2751: A0 08
    STA (l0024),Y                          ; &2753: 91 24
    PLA                                    ; &2755: 68
    LDY #0                                 ; &2756: A0 00
    EOR (l0024),Y                          ; &2758: 51 24
    STA (l0024),Y                          ; &275A: 91 24
    INX                                    ; &275C: E8
    CPX #&24                               ; &275D: E0 24
    BCS c277b                              ; &275F: B0 1A
    INC l0024                              ; &2761: E6 24
    LDA l0024                              ; &2763: A5 24
    AND #7                                 ; &2765: 29 07
    BNE c2721                              ; &2767: D0 B8
    LDA l0024                              ; &2769: A5 24
    BNE c276f                              ; &276B: D0 02
    INC l0025                              ; &276D: E6 25
; &276F referenced 1 time by &276B
c276f:
    ADC #&78                               ; &276F: 69 78
    STA l0024                              ; &2771: 85 24
    LDA l0025                              ; &2773: A5 25
    ADC #2                                 ; &2775: 69 02
    STA l0025                              ; &2777: 85 25
    BCC c2721                              ; &2779: 90 A6
; &277B referenced 1 time by &275F
c277b:
    LDX l0034                              ; &277B: A6 34
    RTS                                    ; &277D: 60

; &277E referenced 1 time by &2709
c277e:
    PLA                                    ; &277E: 68
    STA l2797                              ; &277F: 8D 97 27
    STA l27a9                              ; &2782: 8D A9 27
    STA l27bb                              ; &2785: 8D BB 27
    PLA                                    ; &2788: 68
    STA l2796                              ; &2789: 8D 96 27
    STA l27a8                              ; &278C: 8D A8 27
    STA l27ba                              ; &278F: 8D BA 27
    CLC                                    ; &2792: 18
    LDX #&23                               ; &2793: A2 23
; &2795 referenced 2 times by &27D9, &27EB
c2795:
l2796 = c2795+1
l2797 = c2795+2
    LDY lffff,X                            ; &2795: BC FF FF
; &2796 referenced 1 time by &2789
; &2797 referenced 1 time by &277F
    LDA (l001f),Y                          ; &2798: B1 1F
    AND l0089                              ; &279A: 25 89
    STA l0084                              ; &279C: 85 84
    EOR (l001f),Y                          ; &279E: 51 1F
    LDY #0                                 ; &27A0: A0 00
    EOR (l0024),Y                          ; &27A2: 51 24
    STA (l0024),Y                          ; &27A4: 91 24
    DEX                                    ; &27A6: CA
sub_c27a7:
l27a8 = sub_c27a7+1
l27a9 = sub_c27a7+2
    LDY lffff,X                            ; &27A7: BC FF FF
; &27A8 referenced 1 time by &278C
; &27A9 referenced 1 time by &2782
    LDA (l001f),Y                          ; &27AA: B1 1F
    AND l0089                              ; &27AC: 25 89
    STA l0085                              ; &27AE: 85 85
    EOR (l001f),Y                          ; &27B0: 51 1F
    ORA l0084                              ; &27B2: 05 84
    LDY #8                                 ; &27B4: A0 08
    STA (l0024),Y                          ; &27B6: 91 24
    DEX                                    ; &27B8: CA
sub_c27b9:
l27ba = sub_c27b9+1
l27bb = sub_c27b9+2
    LDY lffff,X                            ; &27B9: BC FF FF
; &27BA referenced 1 time by &278F
; &27BB referenced 1 time by &2785
    LDA (l001f),Y                          ; &27BC: B1 1F
    AND l0089                              ; &27BE: 25 89
    PHA                                    ; &27C0: 48
    EOR (l001f),Y                          ; &27C1: 51 1F
    ORA l0085                              ; &27C3: 05 85
    LDY #&10                               ; &27C5: A0 10
    STA (l0024),Y                          ; &27C7: 91 24
    PLA                                    ; &27C9: 68
    LDY #&18                               ; &27CA: A0 18
    EOR (l0024),Y                          ; &27CC: 51 24
    STA (l0024),Y                          ; &27CE: 91 24
    DEX                                    ; &27D0: CA
    BMI c27ed                              ; &27D1: 30 1A
    INC l0024                              ; &27D3: E6 24
    LDA l0024                              ; &27D5: A5 24
    AND #7                                 ; &27D7: 29 07
    BNE c2795                              ; &27D9: D0 BA
    LDA l0024                              ; &27DB: A5 24
    BNE c27e1                              ; &27DD: D0 02
    INC l0025                              ; &27DF: E6 25
; &27E1 referenced 1 time by &27DD
c27e1:
    ADC #&78                               ; &27E1: 69 78
    STA l0024                              ; &27E3: 85 24
    LDA l0025                              ; &27E5: A5 25
    ADC #2                                 ; &27E7: 69 02
    STA l0025                              ; &27E9: 85 25
    BCC c2795                              ; &27EB: 90 A8
; &27ED referenced 1 time by &27D1
c27ed:
    LDX l0034                              ; &27ED: A6 34
    RTS                                    ; &27EF: 60

; &27F0 referenced 1 time by &283E
c27f0:
    LDA l058a,X                            ; &27F0: BD 8A 05
    STA l0024                              ; &27F3: 85 24
    LDA l05a3,X                            ; &27F5: BD A3 05
    STA l0025                              ; &27F8: 85 25
; &27FA referenced 1 time by &25B1
c27fa:
    LDA l0496,X                            ; &27FA: BD 96 04
    AND #1                                 ; &27FD: 29 01
    LSR A                                  ; &27FF: 4A
    STX l0034                              ; &2800: 86 34
    LDA l0620,X                            ; &2802: BD 20 06
    TAX                                    ; &2805: AA
    BCS c280a                              ; &2806: B0 02
    INX                                    ; &2808: E8
    SEC                                    ; &2809: 38
; &280A referenced 3 times by &2806, &2829, &2837
c280a:
    LDY #0                                 ; &280A: A0 00
    LDA (l0024),Y                          ; &280C: B1 24
    EOR BulletPixelMaskTable,X             ; &280E: 5D 9D 1C
    STA (l0024),Y                          ; &2811: 91 24
    LDY #8                                 ; &2813: A0 08
    LDA (l0024),Y                          ; &2815: B1 24
    EOR EntityColourMaskTable,X            ; &2817: 5D DE 1C
    STA (l0024),Y                          ; &281A: 91 24
    BCC c2839                              ; &281C: 90 1B
    CLC                                    ; &281E: 18
    INC l0024                              ; &281F: E6 24
    BNE c2825                              ; &2821: D0 02
    INC l0025                              ; &2823: E6 25
; &2825 referenced 1 time by &2821
c2825:
    LDA l0024                              ; &2825: A5 24
    AND #7                                 ; &2827: 29 07
    BNE c280a                              ; &2829: D0 DF
    LDA l0024                              ; &282B: A5 24
    ADC #&78                               ; &282D: 69 78
    STA l0024                              ; &282F: 85 24
    LDA l0025                              ; &2831: A5 25
    ADC #2                                 ; &2833: 69 02
    STA l0025                              ; &2835: 85 25
    BCC c280a                              ; &2837: 90 D1
; &2839 referenced 1 time by &281C
c2839:
    LDX l0034                              ; &2839: A6 34
    RTS                                    ; &283B: 60

; &283C referenced 4 times by &2572, &2B53, &2D13, &2FCB
EraseEntitySprite:
    LDY l006c,X                            ; &283C: B4 6C
    BEQ c27f0                              ; &283E: F0 B0
    STX l0034                              ; &2840: 86 34
    LDY l0620,X                            ; &2842: BC 20 06
    LDA SpriteEdgeMaskTable,Y              ; &2845: B9 A5 1C
    STA l2863                              ; &2848: 8D 63 28
    LDA l1ca6,Y                            ; &284B: B9 A6 1C
    STA l2874                              ; &284E: 8D 74 28
    LDA l058a,X                            ; &2851: BD 8A 05
    STA l0024                              ; &2854: 85 24
    LDA l05a3,X                            ; &2856: BD A3 05
    STA l0025                              ; &2859: 85 25
    CLC                                    ; &285B: 18
    LDX #&0C                               ; &285C: A2 0C
; &285E referenced 2 times by &2880, &2892
c285e:
    LDY #0                                 ; &285E: A0 00
    LDA (l0024),Y                          ; &2860: B1 24
sub_c2862:
l2863 = sub_c2862+1
    AND #&FF                               ; &2862: 29 FF
; &2863 referenced 1 time by &2848
    STA (l0024),Y                          ; &2864: 91 24
    TYA                                    ; &2866: 98  - A=0
    LDY #8                                 ; &2867: A0 08
    STA (l0024),Y                          ; &2869: 91 24
    LDY #&10                               ; &286B: A0 10
    STA (l0024),Y                          ; &286D: 91 24
    LDY #&18                               ; &286F: A0 18
    LDA (l0024),Y                          ; &2871: B1 24
sub_c2873:
l2874 = sub_c2873+1
    AND #&FF                               ; &2873: 29 FF
; &2874 referenced 1 time by &284E
    STA (l0024),Y                          ; &2875: 91 24
    DEX                                    ; &2877: CA
    BEQ c2894                              ; &2878: F0 1A
    INC l0024                              ; &287A: E6 24
    LDA l0024                              ; &287C: A5 24
    AND #7                                 ; &287E: 29 07
    BNE c285e                              ; &2880: D0 DC
    LDA l0024                              ; &2882: A5 24
    BNE c2888                              ; &2884: D0 02
    INC l0025                              ; &2886: E6 25
; &2888 referenced 1 time by &2884
c2888:
    ADC #&78                               ; &2888: 69 78
    STA l0024                              ; &288A: 85 24
    LDA l0025                              ; &288C: A5 25
    ADC #2                                 ; &288E: 69 02
    STA l0025                              ; &2890: 85 25
    BCC c285e                              ; &2892: 90 CA
; &2894 referenced 1 time by &2878
c2894:
    LDX l0034                              ; &2894: A6 34
    RTS                                    ; &2896: 60

; &2897 referenced 1 time by &25AA
CalcScreenAddress:
    LDA #0                                 ; &2897: A9 00
    STA l0025                              ; &2899: 85 25
    LDA l05ee,X                            ; &289B: BD EE 05
    ASL A                                  ; &289E: 0A
    LDA l0607,X                            ; &289F: BD 07 06
    ROL A                                  ; &28A2: 2A
    AND #3                                 ; &28A3: 29 03
    ASL A                                  ; &28A5: 0A
    STA l0620,X                            ; &28A6: 9D 20 06
    LDA l0607,X                            ; &28A9: BD 07 06
    AND #&FE                               ; &28AC: 29 FE
    STA l0084                              ; &28AE: 85 84
    LDA l0639,X                            ; &28B0: BD 39 06
    ASL A                                  ; &28B3: 0A
    LDA l0652,X                            ; &28B4: BD 52 06
    ROL A                                  ; &28B7: 2A
    AND #7                                 ; &28B8: 29 07
    STA l0085                              ; &28BA: 85 85
    LDA l0652,X                            ; &28BC: BD 52 06
    AND #&FC                               ; &28BF: 29 FC
    STA l0024                              ; &28C1: 85 24
    ASL A                                  ; &28C3: 0A
    ROL l0025                              ; &28C4: 26 25
    ASL A                                  ; &28C6: 0A
    ROL l0025                              ; &28C7: 26 25
    ADC l0024                              ; &28C9: 65 24
    BCC c28cf                              ; &28CB: 90 02
    INC l0025                              ; &28CD: E6 25
; &28CF referenced 1 time by &28CB
c28cf:
    ASL A                                  ; &28CF: 0A
    ROL l0025                              ; &28D0: 26 25
    ASL A                                  ; &28D2: 0A
    ROL l0025                              ; &28D3: 26 25
    ASL A                                  ; &28D5: 0A
    ROL l0025                              ; &28D6: 26 25
    ADC l0084                              ; &28D8: 65 84
    BCC c28de                              ; &28DA: 90 02
    INC l0025                              ; &28DC: E6 25
; &28DE referenced 1 time by &28DA
c28de:
    ASL A                                  ; &28DE: 0A
    ROL l0025                              ; &28DF: 26 25
    ASL A                                  ; &28E1: 0A
    ROL l0025                              ; &28E2: 26 25
    ADC l0085                              ; &28E4: 65 85
    BCC c28eb                              ; &28E6: 90 03
    INC l0025                              ; &28E8: E6 25
    CLC                                    ; &28EA: 18
; &28EB referenced 1 time by &28E6
c28eb:
    ADC #&10                               ; &28EB: 69 10
    STA l0024                              ; &28ED: 85 24
    STA l058a,X                            ; &28EF: 9D 8A 05
    LDA l0025                              ; &28F2: A5 25
    ADC #&35                               ; &28F4: 69 35
    STA l0025                              ; &28F6: 85 25
    STA l05a3,X                            ; &28F8: 9D A3 05
    RTS                                    ; &28FB: 60

; &28FC referenced 1 time by &2C3F
c28fc:
    LDY l047d,X                            ; &28FC: BC 7D 04
    LDA l06e0,Y                            ; &28FF: B9 E0 06
    STA l0084                              ; &2902: 85 84
    LDA l06b8,Y                            ; &2904: B9 B8 06
    ASL A                                  ; &2907: 0A
    ROL l0084                              ; &2908: 26 84
    CLC                                    ; &290A: 18
    ADC l05ee,X                            ; &290B: 7D EE 05
    STA l0013                              ; &290E: 85 13
    LDA l0084                              ; &2910: A5 84
    ADC l0607,X                            ; &2912: 7D 07 06
    CMP #&99                               ; &2915: C9 99
    BCS c294a                              ; &2917: B0 31
    STA l0014                              ; &2919: 85 14
    LDA l06d8,Y                            ; &291B: B9 D8 06
    STA l0084                              ; &291E: 85 84
    LDA l06b0,Y                            ; &2920: B9 B0 06
    ASL A                                  ; &2923: 0A
    ROL l0084                              ; &2924: 26 84
    CLC                                    ; &2926: 18
    ADC l0639,X                            ; &2927: 7D 39 06
    STA l0015                              ; &292A: 85 15
    LDA l0084                              ; &292C: A5 84
    ADC l0652,X                            ; &292E: 7D 52 06
    CMP #&75                               ; &2931: C9 75
    BCC c2988                              ; &2933: 90 53
; &2935 referenced 1 time by &2986
c2935:
    LDA #&20                               ; &2935: A9 20
    SEC                                    ; &2937: 38
    SBC l047d,X                            ; &2938: FD 7D 04
    AND #&1F                               ; &293B: 29 1F
    STA l047d,X                            ; &293D: 9D 7D 04
    LDA #2                                 ; &2940: A9 02
    STA l0002                              ; &2942: 85 02
    LDA #&0A                               ; &2944: A9 0A
    STA l04af,X                            ; &2946: 9D AF 04
    RTS                                    ; &2949: 60

; &294A referenced 2 times by &2917, &2971
c294a:
    LDA #&30                               ; &294A: A9 30
    SEC                                    ; &294C: 38
    SBC l047d,X                            ; &294D: FD 7D 04
    AND #&1F                               ; &2950: 29 1F
    STA l047d,X                            ; &2952: 9D 7D 04
    INC l0002                              ; &2955: E6 02
    LDA #&0A                               ; &2957: A9 0A
    STA l04af,X                            ; &2959: 9D AF 04
    RTS                                    ; &295C: 60

; &295D referenced 10 times by &2C4E, &2C84, &2CBB, &2D49, &2D93, &2DDD, &2E15, &2E24, &2E69, &2EAF
c295d:
    LDY l047d,X                            ; &295D: BC 7D 04
    LDA l05ee,X                            ; &2960: BD EE 05
    CLC                                    ; &2963: 18
    ADC l06b8,Y                            ; &2964: 79 B8 06
    STA l0013                              ; &2967: 85 13
    LDA l0607,X                            ; &2969: BD 07 06
    ADC l06e0,Y                            ; &296C: 79 E0 06
    CMP #&94                               ; &296F: C9 94
    BCS c294a                              ; &2971: B0 D7
    STA l0014                              ; &2973: 85 14
    LDA l0639,X                            ; &2975: BD 39 06
    CLC                                    ; &2978: 18
    ADC l06b0,Y                            ; &2979: 79 B0 06
    STA l0015                              ; &297C: 85 15
    LDA l0652,X                            ; &297E: BD 52 06
    ADC l06d8,Y                            ; &2981: 79 D8 06
    CMP #&70                               ; &2984: C9 70
    BCS c2935                              ; &2986: B0 AD
; &2988 referenced 1 time by &2933
c2988:
    STA l0016                              ; &2988: 85 16
; &298A referenced 1 time by &2B00
sub_c298a:
    STX l0017                              ; &298A: 86 17
    TXA                                    ; &298C: 8A
    TAY                                    ; &298D: A8
; &298E referenced 7 times by &29AC, &29B6, &29BA, &29CD, &29D4, &29DC, &29E0
c298e:
    LDA l003c,Y                            ; &298E: B9 3C 00
    TAY                                    ; &2991: A8
    BEQ c29e6                              ; &2992: F0 52
    SEC                                    ; &2994: 38
    LDA l0015                              ; &2995: A5 15
    SBC l0639,Y                            ; &2997: F9 39 06
    LDA l0016                              ; &299A: A5 16
    SBC l0652,Y                            ; &299C: F9 52 06
    BCC c29ae                              ; &299F: 90 0D
    BEQ c29bc                              ; &29A1: F0 19
    CMP #6                                 ; &29A3: C9 06
    BCS c29e6                              ; &29A5: B0 3F
    LDA l006c,Y                            ; &29A7: B9 6C 00
    BNE c29bc                              ; &29AA: D0 10
    BEQ c298e                              ; &29AC: F0 E0  - ALWAYS branch

; &29AE referenced 1 time by &299F
c29ae:
    STY l0017                              ; &29AE: 84 17
    EOR #&FF                               ; &29B0: 49 FF
    BEQ c29bc                              ; &29B2: F0 08
    CMP #6                                 ; &29B4: C9 06
    BCS c298e                              ; &29B6: B0 D6
    LDA l006c,X                            ; &29B8: B5 6C
    BEQ c298e                              ; &29BA: F0 D2
; &29BC referenced 3 times by &29A1, &29AA, &29B2
c29bc:
    SEC                                    ; &29BC: 38
    LDA l0013                              ; &29BD: A5 13
    SBC l05ee,Y                            ; &29BF: F9 EE 05
    LDA l0014                              ; &29C2: A5 14
    SBC l0607,Y                            ; &29C4: F9 07 06
    BCC c29d6                              ; &29C7: 90 0D
    BEQ c29e2                              ; &29C9: F0 17
    CMP #6                                 ; &29CB: C9 06
    BCS c298e                              ; &29CD: B0 BF
    LDA l006c,Y                            ; &29CF: B9 6C 00
    BNE c29e2                              ; &29D2: D0 0E
    BEQ c298e                              ; &29D4: F0 B8  - ALWAYS branch

; &29D6 referenced 1 time by &29C7
c29d6:
    EOR #&FF                               ; &29D6: 49 FF
    BEQ c29e2                              ; &29D8: F0 08
    CMP #6                                 ; &29DA: C9 06
    BCS c298e                              ; &29DC: B0 B0
    LDA l006c,X                            ; &29DE: B5 6C
    BEQ c298e                              ; &29E0: F0 AC
; &29E2 referenced 3 times by &29C9, &29D2, &29D8
c29e2:
    JSR DispatchCollision                  ; &29E2: 20 1F 22
    RTS                                    ; &29E5: 60

; &29E6 referenced 2 times by &2992, &29A5
c29e6:
    TXA                                    ; &29E6: 8A
    TAY                                    ; &29E7: A8
; &29E8 referenced 7 times by &29FF, &2A05, &2A19, &2A2C, &2A32, &2A3A, &2A3F
c29e8:
    LDA l0054,Y                            ; &29E8: B9 54 00
    TAY                                    ; &29EB: A8
    BEQ c2a45                              ; &29EC: F0 57
    SEC                                    ; &29EE: 38
    LDA l0639,Y                            ; &29EF: B9 39 06
    SBC l0015                              ; &29F2: E5 15
    LDA l0652,Y                            ; &29F4: B9 52 06
    SBC l0016                              ; &29F7: E5 16
    BCC c2a07                              ; &29F9: 90 0C
    BEQ c2a1b                              ; &29FB: F0 1E
    CMP #6                                 ; &29FD: C9 06
    BCS c2a45                              ; FIX: &29FF was BCS c29e8 (stop once Y[other] >= newY + 6)
    LDA l006c,X                            ; &2A01: B5 6C
    BNE c2a1b                              ; &2A03: D0 16
    BEQ c29e8                              ; &2A05: F0 E1  - ALWAYS branch

; &2A07 referenced 1 time by &29F9
c2a07:
    PHA                                    ; &2A07: 48
    LDA l0054,Y                            ; &2A08: B9 54 00
    STA l0017                              ; &2A0B: 85 17
    PLA                                    ; &2A0D: 68
    EOR #&FF                               ; &2A0E: 49 FF
    BEQ c2a1b                              ; &2A10: F0 09
    CMP #6                                 ; &2A12: C9 06
    BCS c29e8                              ; FIX: &2A14 was BCS c2a45 (keep walking down when still >6 above newY)
    LDA l006c,Y                            ; &2A16: B9 6C 00
    BEQ c29e8                              ; &2A19: F0 CD
; &2A1B referenced 3 times by &29FB, &2A03, &2A10
c2a1b:
    SEC                                    ; &2A1B: 38
    LDA l05ee,Y                            ; &2A1C: B9 EE 05
    SBC l0013                              ; &2A1F: E5 13
    LDA l0607,Y                            ; &2A21: B9 07 06
    SBC l0014                              ; &2A24: E5 14
    BCC c2a34                              ; &2A26: 90 0C
    BEQ c2a41                              ; &2A28: F0 17
    CMP #6                                 ; &2A2A: C9 06
    BCS c29e8                              ; &2A2C: B0 BA
    LDA l006c,X                            ; &2A2E: B5 6C
    BNE c2a41                              ; &2A30: D0 0F
    BEQ c29e8                              ; &2A32: F0 B4  - ALWAYS branch

; &2A34 referenced 1 time by &2A26
c2a34:
    EOR #&FF                               ; &2A34: 49 FF
    BEQ c2a41                              ; &2A36: F0 09
    CMP #6                                 ; &2A38: C9 06
    BCS c29e8                              ; &2A3A: B0 AC
    LDA l006c,Y                            ; &2A3C: B9 6C 00
    BEQ c29e8                              ; &2A3F: F0 A7
; &2A41 referenced 3 times by &2A28, &2A30, &2A36
c2a41:
    JSR DispatchCollision                  ; &2A41: 20 1F 22
    RTS                                    ; &2A44: 60

; &2A45 referenced 2 times by &29EC, &2A14
c2a45:
    CPX l0017                              ; &2A45: E4 17
    BEQ c2a69                              ; &2A47: F0 20
    STX l0034                              ; &2A49: 86 34
    LDY l003c,X                            ; &2A4B: B4 3C
    LDA l0054,X                            ; &2A4D: B5 54
    STA l0054,Y                            ; &2A4F: 99 54 00
    TAX                                    ; &2A52: AA
    TYA                                    ; &2A53: 98
    STA l003c,X                            ; &2A54: 95 3C
    LDY l0017                              ; &2A56: A4 17
    LDX l003c,Y                            ; &2A58: B6 3C
    LDA l0034                              ; &2A5A: A5 34
    STA l0054,X                            ; &2A5C: 95 54
    STA l003c,Y                            ; &2A5E: 99 3C 00
    TXA                                    ; &2A61: 8A
    LDX l0034                              ; &2A62: A6 34
    STA l003c,X                            ; &2A64: 95 3C
    TYA                                    ; &2A66: 98
    STA l0054,X                            ; &2A67: 95 54
; &2A69 referenced 1 time by &2A47
c2a69:
    LDA l0013                              ; &2A69: A5 13
    STA l05ee,X                            ; &2A6B: 9D EE 05
    LDA l0014                              ; &2A6E: A5 14
    STA l0607,X                            ; &2A70: 9D 07 06
    LDA l0015                              ; &2A73: A5 15
    STA l0639,X                            ; &2A75: 9D 39 06
    LDA l0016                              ; &2A78: A5 16
    STA l0652,X                            ; &2A7A: 9D 52 06
    RTS                                    ; &2A7D: 60

; &2A7E referenced 2 times by &2A9B, &2AB0
c2a7e:
    PLA                                    ; &2A7E: 68
    PLA                                    ; &2A7F: 68
; &2A80 referenced 1 time by &2A83
return_3:
    RTS                                    ; &2A80: 60

; &2A81 referenced 3 times by &2D3E, &2E58, &2EAC
sub_c2a81:
    LDY l0008                              ; &2A81: A4 08
    BEQ return_3                           ; &2A83: F0 FB
    LDY #0                                 ; &2A85: A0 00
; &2A87 referenced 1 time by &2CB0
sub_c2a87:
    PHP                                    ; &2A87: 08
    PHA                                    ; &2A88: 48
    TAY                                    ; &2A89: A8
    LDA l05ee,X                            ; &2A8A: BD EE 05
    CLC                                    ; &2A8D: 18
    ADC l07b8,Y                            ; &2A8E: 79 B8 07
    STA l0013                              ; &2A91: 85 13
    LDA l0607,X                            ; &2A93: BD 07 06
    ADC l07e0,Y                            ; &2A96: 79 E0 07
    CMP #&99                               ; &2A99: C9 99
    BCS c2a7e                              ; &2A9B: B0 E1
    STA l0014                              ; &2A9D: 85 14
    LDA l0639,X                            ; &2A9F: BD 39 06
    CLC                                    ; &2AA2: 18
    ADC l07b0,Y                            ; &2AA3: 79 B0 07
    STA l0015                              ; &2AA6: 85 15
    LDA l0652,X                            ; &2AA8: BD 52 06
    ADC l07d8,Y                            ; &2AAB: 79 D8 07
    CMP #&75                               ; &2AAE: C9 75
    BCS c2a7e                              ; &2AB0: B0 CC
    STA l0016                              ; &2AB2: 85 16
    STX l0037                              ; &2AB4: 86 37
    LDX #7                                 ; &2AB6: A2 07
    JSR PlaySoundPreset                    ; &2AB8: 20 E0 1F
    CPY #&11                               ; &2ABB: C0 11
    BCC c2ac2                              ; &2ABD: 90 03
    LDA l003c,X                            ; &2ABF: B5 3C
    TAX                                    ; &2AC1: AA
; &2AC2 referenced 1 time by &2ABD
c2ac2:
    LDY l044b                              ; &2AC2: AC 4B 04
    LDA l044b,Y                            ; &2AC5: B9 4B 04
    STA l044b                              ; &2AC8: 8D 4B 04
    LDA l000e                              ; &2ACB: A5 0E
    STA l05d5,Y                            ; &2ACD: 99 D5 05
    PLA                                    ; &2AD0: 68
    STA l047d,Y                            ; &2AD1: 99 7D 04
    PLP                                    ; &2AD4: 28
    BEQ c2ae0                              ; &2AD5: F0 09
    LDA #3                                 ; &2AD7: A9 03
    STA l0496,Y                            ; &2AD9: 99 96 04
    DEC l001d                              ; &2ADC: C6 1D
    BPL c2ae7                              ; &2ADE: 10 07
; &2AE0 referenced 1 time by &2AD5
c2ae0:
    LDA #2                                 ; &2AE0: A9 02
    STA l0496,Y                            ; &2AE2: 99 96 04
    DEC l0008                              ; &2AE5: C6 08
; &2AE7 referenced 1 time by &2ADE
c2ae7:
    TXA                                    ; &2AE7: 8A
    STA l003c,Y                            ; &2AE8: 99 3C 00
    LDA l0054,X                            ; &2AEB: B5 54
    STA l0054,Y                            ; &2AED: 99 54 00
    TYA                                    ; &2AF0: 98
    STA l0054,X                            ; &2AF1: 95 54
    LDX l0054,Y                            ; &2AF3: B6 54
    TYA                                    ; &2AF5: 98
    STA l003c,X                            ; &2AF6: 95 3C
    TAX                                    ; &2AF8: AA
    LDA l0002                              ; &2AF9: A5 02
    PHA                                    ; &2AFB: 48
    LDA #0                                 ; &2AFC: A9 00
    STA l0002                              ; &2AFE: 85 02
    JSR sub_c298a                          ; &2B00: 20 8A 29
    LDA l0002                              ; &2B03: A5 02
    BEQ c2b0f                              ; &2B05: F0 08
    BMI c2b1a                              ; &2B07: 30 11
    JSR sub_c2b24                          ; &2B09: 20 24 2B
    JMP c2b1a                              ; &2B0C: 4C 1A 2B

; &2B0F referenced 1 time by &2B05
c2b0f:
    JSR DrawEntitySprite                   ; &2B0F: 20 AA 25
    LDA l0496,X                            ; &2B12: BD 96 04
    AND #1                                 ; &2B15: 29 01
    STA l0496,X                            ; &2B17: 9D 96 04
; &2B1A referenced 2 times by &2B07, &2B0C
c2b1a:
    PLA                                    ; &2B1A: 68
    STA l0002                              ; &2B1B: 85 02
    LDX l0003                              ; &2B1D: A6 03
    RTS                                    ; &2B1F: 60

; &2B20 referenced 8 times by &2EB2, &2EB7, &2F3F, &2F50, &2F53, &2F5D, &2F6B, &2FAB
c2b20:
    CPX l0035                              ; &2B20: E4 35
    BNE c2b2a                              ; &2B22: D0 06
; &2B24 referenced 1 time by &2B09
sub_c2b24:
    LDA l0002                              ; &2B24: A5 02
    ORA #&80                               ; &2B26: 09 80
    STA l0002                              ; &2B28: 85 02
; &2B2A referenced 1 time by &2B22
c2b2a:
    CPX l0012                              ; &2B2A: E4 12
    BNE c2b32                              ; &2B2C: D0 04
    LDA l0054,X                            ; &2B2E: B5 54
    STA l0012                              ; &2B30: 85 12
; &2B32 referenced 1 time by &2B2C
c2b32:
    LDY l006c,X                            ; &2B32: B4 6C
    BNE c2b64                              ; &2B34: D0 2E
    LDA l044b                              ; &2B36: AD 4B 04
    STX l044b                              ; &2B39: 8E 4B 04
    STA l044b,X                            ; &2B3C: 9D 4B 04
    LDA l0496,X                            ; &2B3F: BD 96 04
    AND #1                                 ; &2B42: 29 01
    BEQ c2b4a                              ; &2B44: F0 04
    INC l001d                              ; &2B46: E6 1D
    BNE c2b4c                              ; &2B48: D0 02
; &2B4A referenced 1 time by &2B44
c2b4a:
    INC l0008                              ; &2B4A: E6 08
; &2B4C referenced 1 time by &2B48
c2b4c:
    LDA l0496,X                            ; &2B4C: BD 96 04
    AND #2                                 ; &2B4F: 29 02
    BNE c2b56                              ; &2B51: D0 03
    JSR EraseEntitySprite                  ; &2B53: 20 3C 28
; &2B56 referenced 1 time by &2B51
c2b56:
    LDY l003c,X                            ; &2B56: B4 3C
    LDA l0054,X                            ; &2B58: B5 54
    STA l0054,Y                            ; &2B5A: 99 54 00
    TYA                                    ; &2B5D: 98
    LDY l0054,X                            ; &2B5E: B4 54
    STA l003c,Y                            ; &2B60: 99 3C 00
    RTS                                    ; &2B63: 60

; &2B64 referenced 1 time by &2B34
c2b64:
    STX l0037                              ; &2B64: 86 37
    LDX #3                                 ; &2B66: A2 03
    JSR PlaySoundPreset                    ; &2B68: 20 E0 1F
    CPY #6                                 ; &2B6B: C0 06
    BCC c2b72                              ; &2B6D: 90 03
    JSR ActiveListRemove                   ; &2B6F: 20 99 22
; &2B72 referenced 1 time by &2B6D
c2b72:
    TYA                                    ; &2B72: 98
    STA l0464,X                            ; &2B73: 9D 64 04
    LDA #5                                 ; &2B76: A9 05
    STA l006c,X                            ; &2B78: 95 6C
    INC l000a                              ; &2B7A: E6 0A
    LDA #&84                               ; &2B7C: A9 84
    STA l05bc,X                            ; &2B7E: 9D BC 05
    LDA l0496,X                            ; &2B81: BD 96 04
    ORA #&40                               ; &2B84: 09 40
    STA l0496,X                            ; &2B86: 9D 96 04
    RTS                                    ; &2B89: 60

; &2B8A referenced 2 times by &2F45, &2F63
c2b8a:
    LDA l006c,Y                            ; &2B8A: B9 6C 00
    CMP #1                                 ; &2B8D: C9 01
    BNE c2ba7                              ; &2B8F: D0 16
    LDA l001e                              ; &2B91: A5 1E
    SEC                                    ; &2B93: 38
    SBC l047d,X                            ; &2B94: FD 7D 04
    CLC                                    ; &2B97: 18
    ADC #1                                 ; &2B98: 69 01
    AND #&1F                               ; &2B9A: 29 1F
    CMP #&10                               ; &2B9C: C9 10
    BCC c2ba2                              ; &2B9E: 90 02
    ORA #&60                               ; &2BA0: 09 60
; &2BA2 referenced 1 time by &2B9E
c2ba2:
    LSR A                                  ; &2BA2: 4A
    LSR A                                  ; &2BA3: 4A
    STA l0464,Y                            ; &2BA4: 99 64 04
; &2BA7 referenced 1 time by &2B8F
c2ba7:
    LDX l0496,Y                            ; &2BA7: BE 96 04
    BMI c2bcc                              ; &2BAA: 30 20
    LDA l001e                              ; &2BAC: A5 1E
    CLC                                    ; &2BAE: 18
    ADC #&10                               ; &2BAF: 69 10
    PHA                                    ; &2BB1: 48
    SEC                                    ; &2BB2: 38
    SBC l047d,Y                            ; &2BB3: F9 7D 04
    AND #&1F                               ; &2BB6: 29 1F
    TAX                                    ; &2BB8: AA
    PLA                                    ; &2BB9: 68
    SEC                                    ; &2BBA: 38
    SBC Table1BC4,X                        ; &2BBB: FD C4 1B
    AND #&1F                               ; &2BBE: 29 1F
    LDX l006c,Y                            ; &2BC0: B6 6C
    CPX #2                                 ; &2BC2: E0 02
    BNE c2be3                              ; &2BC4: D0 1D
    AND #&18                               ; &2BC6: 29 18
    ORA #4                                 ; &2BC8: 09 04
    BPL c2be3                              ; &2BCA: 10 17  - ALWAYS branch

; &2BCC referenced 1 time by &2BAA
c2bcc:
    LDA l0010                              ; &2BCC: A5 10
    CMP l0000                              ; &2BCE: C5 00
    BEQ c2beb                              ; &2BD0: F0 19
    CMP l0018                              ; &2BD2: C5 18
    BNE c2bdc                              ; &2BD4: D0 06
    LDX l0419                              ; &2BD6: AE 19 04
    JSR SecondaryListRemove                ; &2BD9: 20 D6 22
; &2BDC referenced 1 time by &2BD4
c2bdc:
    LDX l0039                              ; &2BDC: A6 39
    JSR SecondaryListInsert                ; &2BDE: 20 B7 22
    LDA l001e                              ; &2BE1: A5 1E
; &2BE3 referenced 2 times by &2BC4, &2BCA
c2be3:
    STA l047d,Y                            ; &2BE3: 99 7D 04
    LDA #&0A                               ; &2BE6: A9 0A
    STA l04af,Y                            ; &2BE8: 99 AF 04
; &2BEB referenced 1 time by &2BD0
c2beb:
    LDX l0036                              ; &2BEB: A6 36
    RTS                                    ; &2BED: 60

; &2BEE referenced 2 times by &2F48, &2FA6
c2bee:
    LDA l001e                              ; &2BEE: A5 1E
    SEC                                    ; &2BF0: 38
    SBC l047d,X                            ; &2BF1: FD 7D 04
    AND #&1F                               ; &2BF4: 29 1F
    TAY                                    ; &2BF6: A8
    LDA l001e                              ; &2BF7: A5 1E
    SEC                                    ; &2BF9: 38
    SBC Table1BC4,Y                        ; &2BFA: F9 C4 1B
    AND #&1F                               ; &2BFD: 29 1F
    LDY l006c,X                            ; &2BFF: B4 6C
    CPY #2                                 ; &2C01: C0 02
    BNE c2c09                              ; &2C03: D0 04
    AND #&18                               ; &2C05: 29 18
    ORA #4                                 ; &2C07: 09 04
; &2C09 referenced 1 time by &2C03
c2c09:
    STA l047d,X                            ; &2C09: 9D 7D 04
    LDA #&0A                               ; &2C0C: A9 0A
    STA l04af,X                            ; &2C0E: 9D AF 04
    LDY l0039                              ; &2C11: A4 39
    RTS                                    ; &2C13: 60

; &2C14 referenced 2 times by &2F0B, &2F1F
sub_c2c14:
    LDA l0607,X                            ; &2C14: BD 07 06
    SEC                                    ; &2C17: 38
    SBC l0607,Y                            ; &2C18: F9 07 06
    BCS c2c21                              ; &2C1B: B0 04
    EOR #&FF                               ; &2C1D: 49 FF
    ADC #1                                 ; &2C1F: 69 01
; &2C21 referenced 1 time by &2C1B
c2c21:
    STA l0085                              ; &2C21: 85 85
    LDA l0652,X                            ; &2C23: BD 52 06
    SEC                                    ; &2C26: 38
    SBC l0652,Y                            ; &2C27: F9 52 06
    BCS c2c30                              ; &2C2A: B0 04
    EOR #&FF                               ; &2C2C: 49 FF
    ADC #1                                 ; &2C2E: 69 01
; &2C30 referenced 1 time by &2C2A
c2c30:
    CMP l0085                              ; &2C30: C5 85
    BCC c2c3a                              ; &2C32: 90 06
    LSR l0085                              ; &2C34: 46 85
    CLC                                    ; &2C36: 18
    ADC l0085                              ; &2C37: 65 85
    RTS                                    ; &2C39: 60

; &2C3A referenced 1 time by &2C32
c2c3a:
    LSR A                                  ; &2C3A: 4A
    CLC                                    ; &2C3B: 18
    ADC l0085                              ; &2C3C: 65 85
    RTS                                    ; &2C3E: 60

UpdateEntityType0_Bullet:
    JMP c28fc                              ; &2C3F: 4C FC 28

UpdateEntityType1:
    LDA l05bc,X                            ; &2C42: BD BC 05
    CLC                                    ; &2C45: 18
    ADC l0464,X                            ; &2C46: 7D 64 04
    AND #&1F                               ; &2C49: 29 1F
    STA l05bc,X                            ; &2C4B: 9D BC 05
    JMP c295d                              ; &2C4E: 4C 5D 29

UpdateEntityType2:
    LDY l044b,X                            ; &2C51: BC 4B 04
    LDA l0496,Y                            ; &2C54: B9 96 04
    AND #&40                               ; &2C57: 29 40
    BEQ c2c5e                              ; &2C59: F0 03
    JMP c2fae                              ; &2C5B: 4C AE 2F

; &2C5E referenced 1 time by &2C59
c2c5e:
    DEC l05bc,X                            ; &2C5E: DE BC 05
    BPL c2c68                              ; &2C61: 10 05
    LDA #3                                 ; &2C63: A9 03
    STA l05bc,X                            ; &2C65: 9D BC 05
; &2C68 referenced 1 time by &2C61
c2c68:
    DEC l04af,X                            ; &2C68: DE AF 04
    BPL c2c84                              ; &2C6B: 10 17
    INC l04af,X                            ; &2C6D: FE AF 04
    LDA l0558,X                            ; &2C70: BD 58 05
    AND #&18                               ; &2C73: 29 18
    ORA #4                                 ; &2C75: 09 04
    CMP l047d,X                            ; &2C77: DD 7D 04
    BEQ c2c84                              ; &2C7A: F0 08
    STA l047d,X                            ; &2C7C: 9D 7D 04
    LDA #&19                               ; &2C7F: A9 19
    STA l04af,X                            ; &2C81: 9D AF 04
; &2C84 referenced 2 times by &2C6B, &2C7A
c2c84:
    JMP c295d                              ; &2C84: 4C 5D 29

UpdateEntityType4_Player:
    BIT l0032                              ; &2C87: 24 32
    BPL c2c98                              ; &2C89: 10 0D
    LDA l047e                              ; &2C8B: AD 7E 04
    SEC                                    ; &2C8E: 38
    SBC #1                                 ; &2C8F: E9 01
    AND #&1F                               ; &2C91: 29 1F
    STA l047e                              ; &2C93: 8D 7E 04
    STA l0032                              ; &2C96: 85 32
; &2C98 referenced 1 time by &2C89
c2c98:
    BVC c2ca7                              ; &2C98: 50 0D
    LDA l047e                              ; &2C9A: AD 7E 04
    CLC                                    ; &2C9D: 18
    ADC #1                                 ; &2C9E: 69 01
    AND #&1F                               ; &2CA0: 29 1F
    STA l047e                              ; &2CA2: 8D 7E 04
    STA l0032                              ; &2CA5: 85 32
; &2CA7 referenced 1 time by &2C98
c2ca7:
    LDA l0022                              ; &2CA7: A5 22
    BEQ c2cb5                              ; &2CA9: F0 0A
    LDA l047e                              ; &2CAB: AD 7E 04
    LDY #1                                 ; &2CAE: A0 01
    JSR sub_c2a87                          ; &2CB0: 20 87 2A
    LSR l0022                              ; &2CB3: 46 22
; &2CB5 referenced 1 time by &2CA9
c2cb5:
    LDA l0497                              ; &2CB5: AD 97 04
    LSR A                                  ; &2CB8: 4A
    BCC c2cbe                              ; &2CB9: 90 03
    JSR c295d                              ; &2CBB: 20 5D 29
; &2CBE referenced 1 time by &2CB9
c2cbe:
    LDA l0497                              ; &2CBE: AD 97 04
    AND #&FE                               ; &2CC1: 29 FE
    STA l0497                              ; &2CC3: 8D 97 04
    RTS                                    ; &2CC6: 60

UpdateEntityType5:
    DEC l05bc,X                            ; &2CC7: DE BC 05
    BMI return_4                           ; &2CCA: 30 57
    DEC l000a                              ; &2CCC: C6 0A
    LDY l0464,X                            ; &2CCE: BC 64 04
    CPY #6                                 ; &2CD1: C0 06
    BCC c2d05                              ; &2CD3: 90 30
    SED                                    ; &2CD5: F8
    LDA l002d                              ; &2CD6: A5 2D
    CLC                                    ; &2CD8: 18
    ADC l1cfe,Y                            ; &2CD9: 79 FE 1C
    STA l002d                              ; &2CDC: 85 2D
    LDA l002e                              ; &2CDE: A5 2E
    ADC #0                                 ; &2CE0: 69 00
    STA l002e                              ; &2CE2: 85 2E
    CLD                                    ; &2CE4: D8
    DEC l0009                              ; &2CE5: C6 09
    INC l001c                              ; &2CE7: E6 1C
    LDA #&13                               ; &2CE9: A9 13
    STA SoundBlock                         ; &2CEB: 8D E8 1C
    LDA l001c                              ; &2CEE: A5 1C
    STA SoundBlockAmp                      ; &2CF0: 8D EA 1C
    ASL A                                  ; &2CF3: 0A
    STA SoundBlockPitch                    ; &2CF4: 8D EC 1C
    LDA #&FF                               ; &2CF7: A9 FF
    STA SoundBlockDur                      ; &2CF9: 8D EE 1C
    STX l0037                              ; &2CFC: 86 37
    JSR CallOswordSound                    ; &2CFE: 20 EF 1F
    INC l0010                              ; &2D01: E6 10
    BNE c2d0d                              ; &2D03: D0 08
; &2D05 referenced 1 time by &2CD3
c2d05:
    CPY #4                                 ; &2D05: C0 04
    BNE c2d0d                              ; &2D07: D0 04
    LDA #0                                 ; &2D09: A9 00
    STA l0001                              ; &2D0B: 85 01
; &2D0D referenced 2 times by &2D03, &2D07
c2d0d:
    LDA l0002                              ; &2D0D: A5 02
    ORA #&80                               ; &2D0F: 09 80
    STA l0002                              ; &2D11: 85 02
    JSR EraseEntitySprite                  ; &2D13: 20 3C 28
    LDY l003c,X                            ; &2D16: B4 3C
    LDA l0054,X                            ; &2D18: B5 54
    STA l0054,Y                            ; &2D1A: 99 54 00
    TYA                                    ; &2D1D: 98
    LDY l0054,X                            ; &2D1E: B4 54
    STA l003c,Y                            ; &2D20: 99 3C 00
; &2D23 referenced 1 time by &2CCA
return_4:
    RTS                                    ; &2D23: 60

UpdateEntityType6:
    DEC l04af,X                            ; &2D24: DE AF 04
    BPL c2d49                              ; &2D27: 10 20
    INC l04af,X                            ; &2D29: FE AF 04
    LDA l0496,X                            ; &2D2C: BD 96 04
    AND #2                                 ; &2D2F: 29 02
    BEQ c2d4c                              ; &2D31: F0 19
    LDA l0558,X                            ; &2D33: BD 58 05
    JSR sub_c2fd8                          ; &2D36: 20 D8 2F
    BCC c2d49                              ; &2D39: 90 0E
    LDA l047d,X                            ; &2D3B: BD 7D 04
    JSR sub_c2a81                          ; &2D3E: 20 81 2A
    LDA l0496,X                            ; &2D41: BD 96 04
    AND #&FD                               ; &2D44: 29 FD
    STA l0496,X                            ; &2D46: 9D 96 04
; &2D49 referenced 2 times by &2D27, &2D39
c2d49:
    JMP c295d                              ; &2D49: 4C 5D 29

; &2D4C referenced 1 time by &2D31
c2d4c:
    LDY l044b,X                            ; &2D4C: BC 4B 04
    LDA l047d,Y                            ; &2D4F: B9 7D 04
    SEC                                    ; &2D52: 38
    SBC l0558,X                            ; &2D53: FD 58 05
    AND #&1F                               ; &2D56: 29 1F
    CMP #&10                               ; &2D58: C9 10
    BCC c2d60                              ; &2D5A: 90 04
    EOR #&1F                               ; &2D5C: 49 1F
    ADC #0                                 ; &2D5E: 69 00
; &2D60 referenced 1 time by &2D5A
c2d60:
    CMP #&0D                               ; &2D60: C9 0D
    BCS c2d96                              ; &2D62: B0 32
    LDA l0464,X                            ; &2D64: BD 64 04
    JSR sub_c2fd8                          ; &2D67: 20 D8 2F
    JSR StepPRNG                           ; &2D6A: 20 01 23
    LDA l0026                              ; &2D6D: A5 26
    EOR user_via_t1c_h                     ; &2D6F: 4D 65 FE
    BNE c2d85                              ; &2D72: D0 11
    LDA l0029                              ; &2D74: A5 29
    EOR user_via_t1c_h                     ; &2D76: 4D 65 FE
    CMP #&AA                               ; &2D79: C9 AA
    BCC c2d85                              ; &2D7B: 90 08
    LDA l0496,X                            ; &2D7D: BD 96 04
    ORA #2                                 ; &2D80: 09 02
    STA l0496,X                            ; &2D82: 9D 96 04
; &2D85 referenced 2 times by &2D72, &2D7B
c2d85:
    LDA l0027                              ; &2D85: A5 27
    EOR user_via_t1c_h                     ; &2D87: 4D 65 FE
    BNE c2d93                              ; &2D8A: D0 07
    LDA l0028                              ; &2D8C: A5 28
    AND #&1F                               ; &2D8E: 29 1F
    STA l0464,X                            ; &2D90: 9D 64 04
; &2D93 referenced 1 time by &2D8A
c2d93:
    JMP c295d                              ; &2D93: 4C 5D 29

; &2D96 referenced 1 time by &2D62
c2d96:
    LDA l0496,X                            ; &2D96: BD 96 04
    AND #1                                 ; &2D99: 29 01
    BNE c2da5                              ; &2D9B: D0 08
    LDA l0558,X                            ; &2D9D: BD 58 05
    CLC                                    ; &2DA0: 18
    ADC #&0A                               ; &2DA1: 69 0A
    BPL c2dab                              ; &2DA3: 10 06
; &2DA5 referenced 1 time by &2D9B
c2da5:
    LDA l0558,X                            ; &2DA5: BD 58 05
    SEC                                    ; &2DA8: 38
    SBC #&0A                               ; &2DA9: E9 0A
; &2DAB referenced 1 time by &2DA3
c2dab:
    AND #&1F                               ; &2DAB: 29 1F
    STA l0464,X                            ; &2DAD: 9D 64 04
    JSR sub_c2fd8                          ; &2DB0: 20 D8 2F
    JSR StepPRNG                           ; &2DB3: 20 01 23
    LDA l0026                              ; &2DB6: A5 26
    EOR user_via_t1c_h                     ; &2DB8: 4D 65 FE
    BNE c2dc5                              ; &2DBB: D0 08
    LDA l0496,X                            ; &2DBD: BD 96 04
    EOR #1                                 ; &2DC0: 49 01
    STA l0496,X                            ; &2DC2: 9D 96 04
; &2DC5 referenced 1 time by &2DBB
c2dc5:
    LDA l0027                              ; &2DC5: A5 27
    EOR user_via_t1c_h                     ; &2DC7: 4D 65 FE
    BNE c2ddd                              ; &2DCA: D0 11
    LDA l0029                              ; &2DCC: A5 29
    EOR user_via_t1c_h                     ; &2DCE: 4D 65 FE
    CMP #&AA                               ; &2DD1: C9 AA
    BCC c2ddd                              ; &2DD3: 90 08
    LDA l0496,X                            ; &2DD5: BD 96 04
    ORA #2                                 ; &2DD8: 09 02
    STA l0496,X                            ; &2DDA: 9D 96 04
; &2DDD referenced 2 times by &2DCA, &2DD3
c2ddd:
    JMP c295d                              ; &2DDD: 4C 5D 29

UpdateEntityType7And8:
    LDY l006c,X                            ; &2DE0: B4 6C
    LDA l000e                              ; &2DE2: A5 0E
    AND #1                                 ; &2DE4: 29 01
    BNE c2df3                              ; &2DE6: D0 0B
    DEC l05bc,X                            ; &2DE8: DE BC 05
    BMI c2df3                              ; &2DEB: 30 06
    LDA l1cc3,Y                            ; &2DED: B9 C3 1C
    STA l05bc,X                            ; &2DF0: 9D BC 05
; &2DF3 referenced 2 times by &2DE6, &2DEB
c2df3:
    DEC l04af,X                            ; &2DF3: DE AF 04
    BPL c2e15                              ; &2DF6: 10 1D
    INC l04af,X                            ; &2DF8: FE AF 04
    LDA l0496,X                            ; &2DFB: BD 96 04
    AND #2                                 ; &2DFE: 29 02
    BEQ c2e27                              ; &2E00: F0 25
    LDA l0496,X                            ; &2E02: BD 96 04
    AND #1                                 ; &2E05: 29 01
    BEQ c2e18                              ; &2E07: F0 0F
    LDA l0558,X                            ; &2E09: BD 58 05
    SEC                                    ; &2E0C: 38
    SBC l0024,Y                            ; &2E0D: F9 24 00
    AND #&1F                               ; &2E10: 29 1F
    STA l047d,X                            ; &2E12: 9D 7D 04
; &2E15 referenced 1 time by &2DF6
c2e15:
    JMP c295d                              ; &2E15: 4C 5D 29

; &2E18 referenced 1 time by &2E07
c2e18:
    LDA l0558,X                            ; &2E18: BD 58 05
    CLC                                    ; &2E1B: 18
    ADC l0024,Y                            ; &2E1C: 79 24 00
    AND #&1F                               ; &2E1F: 29 1F
    STA l047d,X                            ; &2E21: 9D 7D 04
    JMP c295d                              ; &2E24: 4C 5D 29

; &2E27 referenced 1 time by &2E00
c2e27:
    LDY l044b,X                            ; &2E27: BC 4B 04
    LDA l047d,Y                            ; &2E2A: B9 7D 04
    SEC                                    ; &2E2D: 38
    SBC l0558,X                            ; &2E2E: FD 58 05
    AND #&1F                               ; &2E31: 29 1F
    CMP #&10                               ; &2E33: C9 10
    BCC c2e3b                              ; &2E35: 90 04
    EOR #&1F                               ; &2E37: 49 1F
    ADC #0                                 ; &2E39: 69 00
; &2E3B referenced 1 time by &2E35
c2e3b:
    LDY l006c,X                            ; &2E3B: B4 6C
    CMP #&0D                               ; &2E3D: C9 0D
    BCS c2e6c                              ; &2E3F: B0 2B
    JSR StepPRNG                           ; &2E41: 20 01 23
    LDA l0026                              ; &2E44: A5 26
    EOR user_via_t1c_h                     ; &2E46: 4D 65 FE
    BNE c2e5b                              ; &2E49: D0 10
    LDA l0029                              ; &2E4B: A5 29
    EOR user_via_t1c_h                     ; &2E4D: 4D 65 FE
    CMP l1cdf,Y                            ; &2E50: D9 DF 1C
    BCC c2e5b                              ; &2E53: 90 06
    LDA l0558,X                            ; &2E55: BD 58 05
    JSR sub_c2a81                          ; &2E58: 20 81 2A
; &2E5B referenced 2 times by &2E49, &2E53
c2e5b:
    LDA l0027                              ; &2E5B: A5 27
    EOR user_via_t1c_h                     ; &2E5D: 4D 65 FE
    BNE c2e69                              ; &2E60: D0 07
    LDA l0028                              ; &2E62: A5 28
    AND #&1F                               ; &2E64: 29 1F
    STA l047d,X                            ; &2E66: 9D 7D 04
; &2E69 referenced 1 time by &2E60
c2e69:
    JMP c295d                              ; &2E69: 4C 5D 29

; &2E6C referenced 1 time by &2E3F
c2e6c:
    LDA l0496,X                            ; &2E6C: BD 96 04
    AND #1                                 ; &2E6F: 29 01
    BNE c2e7c                              ; &2E71: D0 09
    LDA l0558,X                            ; &2E73: BD 58 05
    CLC                                    ; &2E76: 18
    ADC l1c31,Y                            ; &2E77: 79 31 1C
    BPL c2e83                              ; &2E7A: 10 07
; &2E7C referenced 1 time by &2E71
c2e7c:
    LDA l0558,X                            ; &2E7C: BD 58 05
    SEC                                    ; &2E7F: 38
    SBC l1c31,Y                            ; &2E80: F9 31 1C
; &2E83 referenced 1 time by &2E7A
c2e83:
    AND #&1F                               ; &2E83: 29 1F
    STA l047d,X                            ; &2E85: 9D 7D 04
    JSR StepPRNG                           ; &2E88: 20 01 23
    LDA l0026                              ; FIX: load PRNG byte before EOR (was missing; A was &00/&08)
    EOR user_via_t1c_h                     ; &2E8B: 4D 65 FE
    BNE c2e98                              ; &2E8E: D0 08
    LDA l0496,X                            ; &2E90: BD 96 04
    EOR #1                                 ; &2E93: 49 01
    STA l0496,X                            ; &2E95: 9D 96 04
; &2E98 referenced 1 time by &2E8E
c2e98:
    LDA l0027                              ; &2E98: A5 27
    EOR user_via_t1c_h                     ; &2E9A: 4D 65 FE
    BNE c2eaf                              ; &2E9D: D0 10
    LDA l0029                              ; &2E9F: A5 29
    EOR user_via_t1c_h                     ; &2EA1: 4D 65 FE
    CMP l1cdf,Y                            ; &2EA4: D9 DF 1C
    BCC c2eaf                              ; &2EA7: 90 06
    LDA l0558,X                            ; &2EA9: BD 58 05
    JSR sub_c2a81                          ; &2EAC: 20 81 2A
; &2EAF referenced 2 times by &2E9D, &2EA7
c2eaf:
    JMP c295d                              ; &2EAF: 4C 5D 29

sub_c2eb2:
    JSR c2b20                              ; &2EB2: 20 20 2B
    LDX l0039                              ; &2EB5: A6 39
    JMP c2b20                              ; &2EB7: 4C 20 2B

sub_c2eba:
    LDA l0496,Y                            ; &2EBA: B9 96 04
    AND #1                                 ; &2EBD: 29 01
    BEQ c2f3d                              ; &2EBF: F0 7C
    LDA l0496,X                            ; &2EC1: BD 96 04
    BMI c2ecc                              ; &2EC4: 30 06
    JSR SecondaryListRemove                ; &2EC6: 20 D6 22
    JMP c2ede                              ; &2EC9: 4C DE 2E

; &2ECC referenced 1 time by &2EC4
c2ecc:
    LDA l0010                              ; &2ECC: A5 10
    CMP l0000                              ; &2ECE: C5 00
    BEQ c2f3d                              ; &2ED0: F0 6B
    CMP l0018                              ; &2ED2: C5 18
    BNE c2ede                              ; &2ED4: D0 08
    LDX l0419                              ; &2ED6: AE 19 04
    JSR SecondaryListRemove                ; &2ED9: 20 D6 22
    LDX l0036                              ; &2EDC: A6 36
; &2EDE referenced 2 times by &2EC9, &2ED4
c2ede:
    LDA #2                                 ; &2EDE: A9 02
    STA l006c,X                            ; &2EE0: 95 6C
    LDA l047d,X                            ; &2EE2: BD 7D 04
    AND #&18                               ; &2EE5: 29 18
    ORA #4                                 ; &2EE7: 09 04
    STA l047d,X                            ; &2EE9: 9D 7D 04
    STA l0558,X                            ; &2EEC: 9D 58 05
    LDA #0                                 ; &2EEF: A9 00
    STA l0496,X                            ; &2EF1: 9D 96 04
    STA l04af,X                            ; &2EF4: 9D AF 04
    LDA #3                                 ; &2EF7: A9 03
    STA l05bc,X                            ; &2EF9: 9D BC 05
    LDA l000e                              ; &2EFC: A5 0E
    STA l05d5,X                            ; &2EFE: 9D D5 05
    INC l0000                              ; &2F01: E6 00
    INC l0018                              ; &2F03: E6 18
    LDY #1                                 ; &2F05: A0 01
    TYA                                    ; &2F07: 98  - A=1
    STA l044b,X                            ; &2F08: 9D 4B 04
    JSR sub_c2c14                          ; &2F0B: 20 14 2C
    STA l0084                              ; &2F0E: 85 84
    LDY #0                                 ; &2F10: A0 00
; &2F12 referenced 3 times by &2F1D, &2F24, &2F2C
c2f12:
    LDA l0400,Y                            ; &2F12: B9 00 04
    TAY                                    ; &2F15: A8
    BEQ c2f2e                              ; &2F16: F0 16
    LDA l006c,Y                            ; &2F18: B9 6C 00
    CMP #6                                 ; &2F1B: C9 06
    BCC c2f12                              ; &2F1D: 90 F3
    JSR sub_c2c14                          ; &2F1F: 20 14 2C
    CMP l0084                              ; &2F22: C5 84
    BCS c2f12                              ; &2F24: B0 EC
    STA l0084                              ; &2F26: 85 84
    TYA                                    ; &2F28: 98
    STA l044b,X                            ; &2F29: 9D 4B 04
    BCC c2f12                              ; &2F2C: 90 E4  - ALWAYS branch

; &2F2E referenced 1 time by &2F16
c2f2e:
    LDY l044b,X                            ; &2F2E: BC 4B 04
    TXA                                    ; &2F31: 8A
    STA l044b,Y                            ; &2F32: 99 4B 04
    JSR ActiveListInsert                   ; &2F35: 20 81 22
    LDX #&0B                               ; &2F38: A2 0B
    JSR PlaySoundPreset                    ; &2F3A: 20 E0 1F
; &2F3D referenced 2 times by &2EBF, &2ED0
c2f3d:
    LDX l0039                              ; &2F3D: A6 39
    JMP c2b20                              ; &2F3F: 4C 20 2B

; &2F42 referenced 4 times by &2F73, &2F7F, &2F83, &2F8D
c2f42:
    JSR CalcAngleBetweenEntities           ; &2F42: 20 71 1F
    JSR c2b8a                              ; &2F45: 20 8A 2B
    JMP c2bee                              ; &2F48: 4C EE 2B

sub_c2f4b:
    JSR c2fae                              ; &2F4B: 20 AE 2F
    LDX l0039                              ; &2F4E: A6 39
    JMP c2b20                              ; &2F50: 4C 20 2B

sub_c2f53:
    JSR c2b20                              ; &2F53: 20 20 2B
    LDX l0039                              ; &2F56: A6 39
    JMP c2fae                              ; &2F58: 4C AE 2F

sub_c2f5b:
    LDX l0039                              ; &2F5B: A6 39
    JMP c2b20                              ; &2F5D: 4C 20 2B

sub_c2f60:
    JSR CalcAngleBetweenEntities           ; &2F60: 20 71 1F
    JMP c2b8a                              ; &2F63: 4C 8A 2B

; (Removed unreachable 5-byte dead stub originally at &2F66: LDX l0039 : JMP c2fae)

sub_c2f6b:
    JMP c2b20                              ; &2F6B: 4C 20 2B

sub_c2f6e:
    LDA l0496,Y                            ; &2F6E: B9 96 04
    AND #1                                 ; &2F71: 29 01
    BEQ c2f42                              ; &2F73: F0 CD
    LDA l0496,X                            ; &2F75: BD 96 04
    ORA #2                                 ; &2F78: 09 02
    STA l0496,X                            ; &2F7A: 9D 96 04
    LDA l002b                              ; &2F7D: A5 2B
    BEQ c2f42                              ; &2F7F: F0 C1
    DEC l002b                              ; &2F81: C6 2B
    BPL c2f42                              ; &2F83: 10 BD
sub_c2f85:
    LDA l0496,X                            ; &2F85: BD 96 04
    AND #&FD                               ; &2F88: 29 FD
    STA l0496,X                            ; &2F8A: 9D 96 04
    JMP c2f42                              ; &2F8D: 4C 42 2F

sub_c2f90:
    LDA l0496,Y                            ; &2F90: B9 96 04
    AND #1                                 ; FIX: test bit 0 (player bullet), ignoring bit 1 (undrawn)
    BEQ c2fa3                              ; &2F93: F0 0E
    LDA l0496,X                            ; &2F95: BD 96 04
    ORA #2                                 ; &2F98: 09 02
    STA l0496,X                            ; &2F9A: 9D 96 04
    LDA l002c                              ; &2F9D: A5 2C
    BEQ c2fa3                              ; &2F9F: F0 02
    DEC l002c                              ; &2FA1: C6 2C
; &2FA3 referenced 2 times by &2F93, &2F9F
c2fa3:
    JSR CalcAngleBetweenEntities           ; &2FA3: 20 71 1F
    JSR c2bee                              ; &2FA6: 20 EE 2B
    LDX l0039                              ; &2FA9: A6 39
    JMP c2b20                              ; &2FAB: 4C 20 2B

; &2FAE referenced 3 times by &2C5B, &2F4B, &2F58
c2fae:
    JSR ActiveListRemove                   ; &2FAE: 20 99 22
    LDA #1                                 ; &2FB1: A9 01
    STA l006c,X                            ; &2FB3: 95 6C
    DEC l0000                              ; &2FB5: C6 00
    DEC l0018                              ; &2FB7: C6 18
    LDA #&80                               ; &2FB9: A9 80
    STA l0496,X                            ; &2FBB: 9D 96 04
    LDA #0                                 ; &2FBE: A9 00
    STA l05bc,X                            ; &2FC0: 9D BC 05
    ; FIX: Only update target's chaser if this lizard owned l044b[target];
    ; if another active lizard still chases the same target, hand it over.
    LDY l044b,X                            ; &2FC3: BC 4B 04
    TXA
    CMP l044b,Y
    BNE c2fc9_done
    STX l0037
    LDX #0
c2fc9_scan:
    LDA l0400,X
    TAX
    BEQ c2fc9_none
    LDA l006c,X
    CMP #2
    BNE c2fc9_scan
    TYA
    CMP l044b,X
    BNE c2fc9_scan
    TXA
    BNE c2fc9_set
c2fc9_none:
    LDA #1
c2fc9_set:
    STA l044b,Y
    LDX l0037
c2fc9_done:
    JSR EraseEntitySprite                  ; &2FCB: 20 3C 28
    JSR DrawEntitySprite                   ; &2FCE: 20 AA 25
    STX l0037                              ; &2FD1: 86 37
    LDX #&0F                               ; &2FD3: A2 0F
    JMP PlaySoundPreset                    ; &2FD5: 4C E0 1F

; &2FD8 referenced 3 times by &2D36, &2D67, &2DB0
sub_c2fd8:
    SEC                                    ; &2FD8: 38
    SBC l047d,X                            ; &2FD9: FD 7D 04
    BEQ return_5                           ; &2FDC: F0 10
    AND #&1F                               ; &2FDE: 29 1F
    CMP #&10                               ; &2FE0: C9 10
    BCC c2fef                              ; &2FE2: 90 0B
    LDA l047d,X                            ; &2FE4: BD 7D 04
    SBC #&21                               ; &2FE7: E9 21
    AND #&1F                               ; &2FE9: 29 1F
    STA l047d,X                            ; &2FEB: 9D 7D 04
; &2FEE referenced 1 time by &2FDC
return_5:
    RTS                                    ; &2FEE: 60

; &2FEF referenced 1 time by &2FE2
c2fef:
    LDA l047d,X                            ; &2FEF: BD 7D 04
    ADC #1                                 ; &2FF2: 69 01
    AND #&1F                               ; &2FF4: 29 1F
    STA l047d,X                            ; &2FF6: 9D 7D 04
    RTS                                    ; &2FF9: 60

; -----------------------------------------------------------------------------
; MODE 1 screen RAM boundary guard (&3000)
; Resident code/data above MUST fit strictly below &3000; FILL errors if > &3000.
; Everything from InitPage7Data onwards is one-shot startup data/code run in
; MODE 7 before gameplay switches to MODE 1 (&3000-&7FFF).
; -----------------------------------------------------------------------------
    FILL &3000 - *, 0

; &3000 referenced 1 time by &31FB
InitPage7Data:
    EQUB &33, &66, &66, &77, &77, &66, &33,   0, &CC, &66, &EE, &EE, &66, &66, &CC,   0  ; &3000: 33 66 66...
    EQUB &11, &33, &11, &11, &11, &11, &77,   0, &88, &88, &88, &88, &88, &88, &EE,   0  ; &3010: 11 33 11...
    EQUB &33, &66,   0,   0, &11, &33, &77,   0, &CC, &66, &66, &CC, &88,   0, &EE,   0  ; &3020: 33 66 00...
    EQUB &33, &66,   0, &11,   0, &66, &33,   0, &CC, &66, &66, &CC, &66, &66, &CC,   0  ; &3030: 33 66 00...
    EQUB   0, &11, &33, &66, &77,   0,   0,   0, &CC, &CC, &CC, &CC, &EE, &CC, &CC,   0  ; &3040: 00 11 33...
    EQUB &77, &66, &77,   0,   0, &66, &33,   0, &EE,   0, &CC, &66, &66, &66, &CC,   0  ; &3050: 77 66 77...
    EQUB &11, &33, &66, &77, &66, &66, &33,   0, &CC,   0,   0, &CC, &66, &66, &CC,   0  ; &3060: 11 33 66...
    EQUB &77,   0,   0, &11, &33, &33, &33,   0, &EE, &66, &CC, &88,   0,   0,   0,   0  ; &3070: 77 00 00...
    EQUB &33, &66, &66, &33, &66, &66, &33,   0, &CC, &66, &66, &CC, &66, &66, &CC,   0  ; &3080: 33 66 66...
    EQUB &33, &66, &66, &33,   0,   0, &33,   0, &CC, &66, &66, &EE, &66, &CC, &88,   0  ; &3090: 33 66 66...
    EQUB   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0,   0  ; &30A0: 00 00 00...
    EQUB &80, &C4, &FC, &1C, &18, &E7, &81, &E0,   0, &E0, &81, &E7, &18, &1C, &FC, &C4  ; &30B0: 80 C4 FC...
    EQUB &80, &3B,   3, &E4, &E8, &19, &7F, &20,   0, &20, &7F, &19, &E8, &E4,   3, &3B  ; &30C0: 80 3B 03...
    EQUB &7F, &C4, &FC, &1C, &18, &E7, &81, &E0,   2,   3,   4,   6,   7,   7,   8,   8  ; &30D0: 7F C4 FC...
    EQUB   9,   8,   8,   7,   7,   6,   4,   3,   2,   1,   0, &FE, &FD, &FD, &FC, &FC  ; &30E0: 09 08 08...
    EQUB &FC, &FC, &FC, &FD, &FD, &FE,   0,   1,   2,   3,   4,   6,   7,   7,   8,   8  ; &30F0: FC FC FC...
; &3100 referenced 1 time by &3205
InitPage6Data:
TitleVduDataBase = InitPage6Data+79
    EQUB   0, &23, &45, &64, &80, &96, &A7, &B1, &B5, &B1, &A7, &96, &80, &64, &45, &23  ; &3100: 00 23 45...
    EQUB   0, &DD, &BB, &9C, &80, &6A, &59, &4F, &4B, &4F, &59, &6A, &81, &9C, &BB, &DD  ; &3110: 00 DD BB...
    EQUB   0, &23, &45, &64, &7F, &96, &A7, &B1,   0,   0,   0,   0,   0,   0,   0,   0  ; &3120: 00 23 45...
    EQUB   0,   0,   0,   0,   0,   0,   0,   0,   0, &FF, &FF, &FF, &FF, &FF, &FF, &FF  ; &3130: 00 00 00...
    EQUB &FF, &FF, &FF, &FF, &FF, &FF, &FF, &FF,   0,   0,   0,   0,   0,   0,   0,   0  ; &3140: FF FF FF...
; &314F referenced 1 time by &3210
TitleVduData:
    EQUS "TRATSER - EPACSE"                ; &3150: 54 52 41...
    EQUB &14, &0B, &1F                     ; &3160: 14 0B 1F
    EQUS "TEIUQ - Q"                       ; &3163: 54 45 49...
    EQUB &12, &10, &1F                     ; &316C: 12 10 1F
    EQUS "DNUOS - S"                       ; &316F: 44 4E 55...
    EQUB &10, &10, &1F                     ; &3178: 10 10 1F
    EQUS "ERIF - NRUTER"                   ; &317B: 45 52 49...
    EQUB &0E, &0B, &1F                     ; &3188: 0E 0B 1F
    EQUS "TSURHT - TFIHS"                  ; &318B: 54 53 55...
    EQUB &0C, &0C, &1F                     ; &3199: 0C 0C 1F
    EQUS "THGIR - X"                       ; &319C: 54 48 47...
    EQUB &0A, &10, &1F                     ; &31A5: 0A 10 1F
    EQUS "TFEL - Z"                        ; &31A8: 54 46 45...
    EQUB 8, &10, &1F                       ; &31B0: 08 10 1F
    EQUS ":SYEK"                           ; &31B3: 3A 53 59...
    EQUB 6, 6, &1F                         ; &31B8: 06 06 1F
    EQUS "DOPARTET   TFOSNROCA"            ; &31BB: 44 4F 50...
    EQUB 2, &0B, &1F, &93, &9D, &8D, &91, 2, 0, &1F  ; &31CF: 02 0B 1F...
    EQUS "DOPARTET   TFOSNROCA"            ; &31D9: 44 4F 50...
    EQUB 1, &0B, &1F, &93, &9D, &8D, &91, 1, 0, &1F, 7, &16  ; &31ED: 01 0B 1F...

; &31F9 referenced 1 time by InitSystemAndTitle
CopyInitTablesAndShowTitle:
    LDX #0                                 ; &31F9: A2 00
; &31FB referenced 1 time by &320C
loop_c31fb:
    LDA InitPage7Data,X                    ; &31FB: BD 00 30
    STA l0700,X                            ; &31FE: 9D 00 07
    CPX #&50                               ; &3201: E0 50
    BCS c320b                              ; &3203: B0 06
    LDA InitPage6Data,X                    ; &3205: BD 00 31
    STA l06b0,X                            ; &3208: 9D B0 06
; &320B referenced 1 time by &3203
c320b:
    INX                                    ; &320B: E8
    BNE loop_c31fb                         ; &320C: D0 ED
    ; print message
    LDX #&A9                               ; &320E: A2 A9
; &3210 referenced 1 time by &3217
loop_c3210:
    LDA TitleVduDataBase,X                 ; &3210: BD 4F 31
    JSR oswrch                             ; &3213: 20 EE FF  - Write character
    DEX                                    ; &3216: CA
    BNE loop_c3210                         ; &3217: D0 F7
    RTS                                    ; &3219: 60

; One-shot startup routine relocated here (originally &1F08-&1F70) to free
; 105 bytes of resident RAM below MODE 1 screen memory (&3000).
InitSystemAndTitle:
    JSR CopyInitTablesAndShowTitle         ; &1F08: 20 F9 31
    LDX #0                                 ; &1F0B: A2 00
    STX l0030                              ; &1F0D: 86 30
    STX l001f                              ; &1F0F: 86 1F
    LDA l0026                              ; &1F11: A5 26
    ORA #2                                 ; &1F13: 09 02
    STA l0026                              ; &1F15: 85 26
loop_c1f17:
    JSR NextRandomByte                     ; &1F17: 20 F4 22
    DEX                                    ; &1F1A: CA
    BNE loop_c1f17                         ; &1F1B: D0 FA
    JSR WaitStartPrompt                    ; &1F1D: 20 D1 1E
    LDA irq1v                              ; &1F20: AD 04 02
    STA l1ec8                              ; &1F23: 8D C8 1E
    LDA irq1v+1                            ; &1F26: AD 05 02
    STA l1ec9                              ; &1F29: 8D C9 1E
    SEI                                    ; &1F2C: 78
    ; Set IRQ 1 vector to 'HandleIRQ1V'
    LDA #<HandleIRQ1V                      ; &1F2D: A9 B1
    STA irq1v                              ; &1F2F: 8D 04 02
    LDA #>HandleIRQ1V                      ; &1F32: A9 1E
    STA irq1v+1                            ; &1F34: 8D 05 02
    CLI                                    ; &1F37: 58
    LDA #&3F                               ; &1F38: A9 3F
    STA user_via_ier                       ; &1F3A: 8D 6E FE
    LDA #&C0                               ; &1F3D: A9 C0
    STA user_via_ier                       ; &1F3F: 8D 6E FE
    LDA #&40                               ; &1F42: A9 40
    STA user_via_acr                       ; &1F44: 8D 6B FE
    LDA #0                                 ; &1F47: A9 00
    STA user_via_t1l_l                     ; &1F49: 8D 66 FE
    LDA #&58                               ; &1F4C: A9 58
    STA user_via_t1c_h                     ; &1F4E: 8D 65 FE
    LDX #&7F                               ; &1F51: A2 7F
loop_c1f53:
    TXA                                    ; &1F53: 8A
    AND #&0F                               ; &1F54: 29 0F
    TAY                                    ; &1F56: A8
    LDA DefaultHiScoreName,Y               ; &1F57: B9 2E 1C
    STA l04d8,X                            ; &1F5A: 9D D8 04
    DEX                                    ; &1F5D: CA
    BPL loop_c1f53                         ; &1F5E: 10 F3
    LDA #0                                 ; &1F60: A9 00
    LDX #7                                 ; &1F62: A2 07
loop_c1f64:
    STA l04c8,X                            ; &1F64: 9D C8 04
    STA l04d0,X                            ; &1F67: 9D D0 04
    INC l04d0,X                            ; &1F6A: FE D0 04
    DEX                                    ; &1F6D: CA
    BPL loop_c1f64                         ; &1F6E: 10 F4
    RTS                                    ; &1F70: 60

