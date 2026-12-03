# Acornsoft Tetrapod (BBC Micro, 1984) — Disassembly, Bug Fixes & Optimisations

Annotated, modification-friendly 6502 assembly source for **Tetrapod** (Acornsoft, 1984, written by Nick Reeves), formatted for the [BBC 6502 Web Assembler](https://github.com/tobybuk/BBCMicro_6502WebCompiler) and enhanced with bug fixes and gameplay-preserving performance/flicker optimisations.

---

## Quickstart — Build & Play in Your Browser

1. Download [`AcornsoftTetrapod.asm`](./AcornsoftTetrapod.asm) from this repository.
2. Open the **BBC 6502 Web Assembler**:
   <https://tobybuk.github.io/BBCMicro_6502WebCompiler/BBC_6502_Web_Assembler.html>
3. Click **Open file(s)** and select `AcornsoftTetrapod.asm`.
4. Click **Assemble** (verifies 0 errors / 0 warnings).
5. Click **Feeling Lucky** — this packages the assembled binary and its `; @basic` setup (`*TAPE`, `*FX200,3`, and `ENVELOPE 1..10`) into an in-memory bootable `.ssd` disc and launches it straight into **jsbeeb** (`https://bbc.xania.org/#disc1=data:...`) with an automatic Shift-Break.
6. Press **Space Bar** on the title screen to play with the keyboard (or press the joystick fire button for analogue joystick control).

*(You can also click **Save boot disk...** → **Create SSD** in the web assembler to download a standalone `.ssd` image for BeebEm, b-em, or real BBC Micro hardware.)*

---

## History of the Game

**Tetrapod** was written by **Nick Reeves** and published by **Acornsoft** in **1984** for the BBC Micro (Model B) and Acorn Electron. Originally distributed on cassette and 5.25" DFS disc (where a small loader relocates the 9 KB runtime image down into `&0E00–&3219` after switching to `*TAPE` to reclaim DFS workspace), it is a fast-paced single-screen arena shooter running in 4-colour **MODE 1** (`320×256`) with custom 12×12 pre-shifted sprites, 32-direction movement, 10 custom sound `ENVELOPE`s, and beam-racing CRT flicker avoidance via User VIA Timer 2.

Its signature twist sets it apart from standard Asteroids/Robotron-style shooters: most tougher enemies **cannot be killed directly with your laser**. Instead, the arena is scattered with dormant striped pods ("boulders"). Shooting a pod hatches a **Lizard (Tetrapod)** that hunts down the nearest creature — friend or foe! You have to hatch lizards close to enemies (or lure enemies toward lizards) while dodging bouncing bullets, including your own.

---

## How to Play

### Objective
Clear every hostile creature (**Killer Bees**, **Red Devils**, and **Poison Orbs**) from the arena to advance to the next wave.

### Controls
| Key | Action |
|---|---|
| `Z` | Rotate Left |
| `X` | Rotate Right |
| `SHIFT` | Thrust |
| `RETURN` | Fire Laser |
| `S` | Sound On |
| `Q` | Sound Off (Quiet) |
| `ESCAPE` | Restart |
| `SPACE` / Joystick Fire | Start game (selects Keyboard or Analogue Joystick) |

### Creatures & Mechanics
- **Pods / Boulders (green-and-white striped spheres):** Dormant lizard eggs. Shoot a pod with your **green laser** to hatch a **Lizard** (up to the wave's active lizard cap). Stationary pods can also be knocked around when fewer than the maximum number of lizards are active.
- **Lizards / Tetrapods (four-legged creatures):** Immediately pursue the **nearest creature** — including **you** if you're closest! A Lizard destroys any Killer Bee, Red Devil, or Poison Orb it touches (or kills you on contact) and then reverts back into a Pod. Any bullet — yours or an enemy's — also turns a Lizard back into a Pod.
- **Killer Bees — 50 pts:** Can be destroyed directly by your laser **or** by a Lizard. Fire white bullets back at you.
- **Red Devils — 100 pts:** **Immune to laser fire** — your bullets bounce right off them and enrage them so they hunt you more aggressively. Must be killed by a Lizard.
- **Poison Orbs — 150 pts:** **Immune to laser fire** — shooting them consumes your bullet and enrages them. Must be killed by a Lizard.
- **Ricocheting Bullets:** Up to **4 player bullets** (green) and **3 enemy bullets** (white) can be on screen simultaneously. Bullets bounce off the arena walls indefinitely until they hit something — and **your own bullets are lethal to you**.
- **Lives:** You start with **3 lasers (lives)** and earn **+1 extra laser** upon completing each wave through the first full 21-level cycle. Once the cycle repeats (Level 22 onward), no further extra lives are awarded.

---

## Summary of Each Level

Tetrapod has a **21-level progression** generated procedurally in `InitWave` (`&0E00` runtime) across enemy counts from 2 up to 7, with 16 total non-player arena objects (`Enemies + Pods = 16`). At the start of each wave, the initial active Lizard cap is `min(8 − Enemies, 2)` (increasing by `+1` for each enemy destroyed during the wave).

| Level | Total Enemies | Killer Bees (50) | Red Devils (100) | Poison Orbs (150) | Pods | Initial Max Lizards | Extra Life on Clear |
|---:|---:|---:|---:|---:|---:|---:|:---:|
| **1** | 2 | 2 | 0 | 0 | 14 | 2 | +1 |
| **2** | 3 | 3 | 0 | 0 | 13 | 2 | +1 |
| **3** | 3 | 2 | 1 | 0 | 13 | 2 | +1 |
| **4** | 4 | 4 | 0 | 0 | 12 | 2 | +1 |
| **5** | 4 | 2 | 2 | 0 | 12 | 2 | +1 |
| **6** | 4 | 1 | 2 | 1 | 12 | 2 | +1 |
| **7** | 5 | 5 | 0 | 0 | 11 | 2 | +1 |
| **8** | 5 | 3 | 2 | 0 | 11 | 2 | +1 |
| **9** | 5 | 2 | 2 | 1 | 11 | 2 | +1 |
| **10** | 5 | 1 | 2 | 2 | 11 | 2 | +1 |
| **11** | 6 | 6 | 0 | 0 | 10 | 2 | +1 |
| **12** | 6 | 3 | 3 | 0 | 10 | 2 | +1 |
| **13** | 6 | 2 | 3 | 1 | 10 | 2 | +1 |
| **14** | 6 | 1 | 3 | 2 | 10 | 2 | +1 |
| **15** | 6 | 1 | 2 | 3 | 10 | 2 | +1 |
| **16** | 7 | 7 | 0 | 0 | 9 | 1 | +1 |
| **17** | 7 | 4 | 3 | 0 | 9 | 1 | +1 |
| **18** | 7 | 2 | 4 | 1 | 9 | 1 | +1 |
| **19** | 7 | 1 | 3 | 3 | 9 | 1 | +1 |
| **20** | 7 | 1 | 2 | 4 | 9 | 1 | +1 |
| **21** | 7 | 1 | 1 | 5 | 9 | 1 | +1 |
| **22+** | *Repeats Levels 1–21* | — | — | — | — | — | None |

---

## Fixes & Improvements Over the 1984 Original

All resident game code and data remain strictly below the MODE 1 screen RAM boundary (`&3000`, enforced at assembly time via `FILL &3000 - *, 0`, with 9 free bytes in `&2FF7–&2FFF`). Core gameplay, enemy AI probabilities, movement speeds, frame timing (`&5800` µs), controls, and sound envelopes are preserved.

### Bug Fixes
1. **Zero-page memory corruption on max-bullet waves (7th simultaneous bullet, slot `&18`):**
   In the original game, the three zero-page entity arrays (`l003c`, `l0054`, `l006c`) were allocated 24 bytes each (`&003C`, `&0054`, `&006C`), while valid entity slots run `0..24` (`&00..&18`, 25 slots!). Whenever all 7 bullets (4 player + 3 enemy) were active simultaneously, slot `&18` overflowed out of each array into the next array and into scratch byte `l0084` (`&0084`), causing sprite/screen corruption and erratic behaviour on busy later levels. All three arrays are now 25 bytes (`&003C`, `&0055`, `&006E`), shifting scratch bytes cleanly to `&0087–&008D` (still inside safe user zero page `&00–&8F`).
2. **Swapped branch targets in downward Y-sorted collision scan (`c29e8` / `c2a07`):**
   Original `&29FF` (`BCS c29e8`) and `&2A14` (`BCS c2a45`) had their targets swapped, causing downward searches to exit early when still above `newY` (risking Y-list desync and missed collisions) and to scan all the way to the end of the list instead of stopping once `Y[other] >= newY + 6`. Fixed both branches — preventing desyncs and cutting per-frame collision overhead dramatically.
3. **Poison Orb false-enrage on enemy bullet spawn (`sub_c2f90`):**
   The original code tested the entire flags byte (`l0496,Y`) instead of bit 0 (`AND #1`), so an enemy bullet spawning on a Poison Orb (with bit 1 "undrawn" set) falsely triggered player-bullet rage and decremented `l002c`. Added `AND #1`.
4. **Uninitialized player fire cooldown (`InitWave`):**
   Zeroed `l0021` on wave start so leftover cooldown / startup RAM cannot delay the player's first shot.
5. **Broken PRNG byte in Red Devil & Poison Orb AI (`UpdateEntityType7And8`):**
   Added the missing `LDA l0026` after `JSR StepPRNG` (matching `UpdateEntityType6`) so Red Devils and Poison Orbs use a full random byte instead of `&00`/`&08` from `StepPRNG`'s `CMP #8`.
6. **Zero-distance division guard in `CalcAngleBetweenEntities`:**
   Guarded `l0084 == 0` before the 6-bit division loop so `(dx=0, dy=0)` no longer reads out of bounds past the 33-byte `AtanLookupTable` into `CollisionDispatchTable`.
7. **100,000-point HUD score rollover (`c257d`):**
   Draws the blank glyph (`&A0`) instead of leaving stale `9999` digits on the HUD after wrapping past `99990`.
8. **Multiple Lizards targeting the same enemy (`c2fae`):**
   When a Lizard reverts to a Pod, it now only updates `l044b[target]` if it owned that slot, handing ownership to any other active Lizard still chasing the same target before falling back to `1` (player).
9. **Lizards getting stuck on immovable boulders or against each other at screen edges (`LizardDeflect`):**
   When a Lizard's collision bounce in `c2b8a` or `c2bee` snaps to 0° (pushing into the obstacle) or 180° (ping-ponging straight back), `LizardDeflect` deflects it **90° sideways** with a 20-frame turn-lock (`&14`) so it walks cleanly around immovable boulders. When two Lizards collide, `C=0` vs `C=1` splits them in **opposite** 90° directions so they cannot trap each other at the screen edge.

### Performance & Flicker Optimisations
- **Table-driven `CalcScreenAddress`:** Precomputes the 30 MODE 1 character-row addresses (`&3510 + row * 640`) into unused page-6 RAM (`&066B–&06A6`) at startup, cutting address calculation from ~159c to ~109c (−31%).
- **Faster `DrawEntitySprite` & removal of `ShiftTable0`:** Self-modified page-aligned `ShiftTable1..7,Y` (`abs,Y` 4c vs `(zp),Y` 5c), zero-page scratch instead of `PHA`/`PLA`, and dedicated shift-0 fast paths (`DrawSpriteShift0` and `DrawSpriteShift0FlipV`, **~44% faster**, saving ~875 cycles per shift-0 sprite). Because both shift-0 paths bypass table lookup, the 256-byte identity `ShiftTable0` was removed completely, reclaiming 256 bytes of resident RAM.
- **Faster `EraseEntitySprite`:** Added `EraseSpriteShift0` (**~30% faster**, clearing columns 0–2 directly and skipping column 3) and removed a redundant `LDX l0003`.
- **Faster bullet blitter (`c27fa`):** Skips the column-1 read-modify-write whenever `EntityColourMaskTable,X == 0` (75% of all bullet draws/erases, saving ~21% on draw and ~9% on erase).
- **Skip redundant erase+redraw (less flicker):**
  - Stationary player ship skips erase+draw when neither position nor `l047e` changed (tracked via `LastPlayerAngle` at `&008D` so Pod collision bounces still redraw immediately), saving ~2,860 cycles/frame and eliminating stationary player flicker.
  - Bullets bouncing off walls (`c2935`/`c294a`) skip redundant redraw on the stationary bounce tick.
  - Lizards reverting to Pods on the active entity (`c2fae`) skip duplicate redraw.
- **Startup relocation & tail calls:** Moved one-shot `InitSystemAndTitle` (105 bytes) into the disposable `&3000+` startup region alongside `CopyInitTablesAndShowTitle`, removed an unreachable 5-byte dead stub (`&2F66`), and tail-called `JMP DispatchCollision` and `JMP sub_c2262`.
