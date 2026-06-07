# Word Game — Build Guide

## Linkset Structure

The game is a single linked object made of these prims:

| Prim | Script | Description field |
|---|---|---|
| Root (controller) | `controller.lsl` | *(anything)* |
| Letter tiles (×16) | `letter.lsl` | `letter` |
| Submit button | `button.lsl` | `submit` |
| Clear button | `button.lsl` | `clear` |
| Display board | `display.lsl` | `display` |

**The Description field is how the controller identifies each prim — set it exactly as shown above.**

You can have more or fewer than 16 letter tiles; the controller scans for all prims with description `letter` and uses however many it finds. Rounds in `ROUND_LETTERS` use space-separated letters and assume 16 tiles — adjust the ROUND_LETTERS strings if you change the tile count.

---

## How to Link in SL

Link numbering in SL is determined by selection order: the **last selected** prim becomes the root (link 1). The simplest approach:

1. Build and place all prims. Drop each script into the appropriate prim *before* linking.
2. To form the linkset: select all the non-root prims first (any order), then **shift-click the controller prim last**.
3. Press **Ctrl+L** (or Build → Link).

The controller finds all other prims by their Description field at startup, so link ordering doesn't matter for this build.

---

## Display Prim (MOAP Scoreboard)

The display prim shows an HTML scoreboard via Media On A Prim on **face 0**.

- Use a flat box prim (e.g., 1m × 1.5m × 0.05m) standing upright.
- Face 0 on a default SL cube is the bottom face. For a standing panel: rotate the prim so what was the bottom faces outward toward players. Alternatively, check which face is the front-facing one using the Edit texture panel (highlighted face = selected face).
- Players need **Media** enabled in their viewer preferences to see the scoreboard. Letter tiles and buttons work for everyone regardless.
- The page auto-refreshes every 3 seconds — no manual reload needed.

---

## Gameplay

1. Any player touches a letter tile or the controller prim to start.
2. Click letter tiles to build a word (shown live on the scoreboard).
3. Click **SUBMIT** to guess. Click **CLEAR** to erase and start over.
4. Letter tiles may be reused freely — you aren't limited to one use per tile.
5. **Target words**: pre-defined per round, worth (word length) points each. All 8 targets found = round over.
6. **Bonus words**: any word you can spell from the pool that isn't a target = +1 point.
7. Round ends when all target words are found, or the 3-minute timer runs out.
8. Scores accumulate across rounds within the same session.

---

## Experience Data (Optional — Global Leaderboard)

To save cumulative lifetime scores across sessions:

1. Create or obtain an Experience via the SL Marketplace or Experience Tools panel.
2. Associate this object with the Experience (via the object's script settings or Experience Key field).
3. When players first interact, they'll see a one-time Experience permission dialog.
4. On granting permission: lifetime scores are read at join and updated at game end.
5. If no Experience is configured, the game works fully — scores just aren't persisted between sessions.

---

## Adding Rounds

Edit `ROUND_LETTERS` and `ROUND_TARGETS` in `controller.lsl`. Rules:

- **Letters**: 16 space-separated uppercase characters. Repeats allowed (e.g. include common vowels multiple times).
- **Targets**: pipe-separated uppercase words. Every target word must be spell-able using only letters present in the pool (letters can be reused freely).
- Both lists must stay the same length (one entry per round, in parallel).

Example round addition:
```
// In ROUND_LETTERS:
"W O R D S M A K E I T F U N P L"
// In ROUND_TARGETS:
"WORDSMITH|FLUENT|DOMAIN|PROWL|SNAKE|TIMES|FLUTE|WORM"
```
