# Cricket Prototype (Godot 4.8)

An original cricket game prototype. It's built around real ball physics, a 360° shot system, and rules taken from the
**ICC Men's T20I Playing Conditions (October 2026)**, including a ball-tracking DRS for LBW.

## Run it

- **Play:** double-click `C:\Godot\Godot_v4.8-stable_win64.exe`, choose **Import**, pick `C:\Godot\CricketGame\project.godot`, then press **F5**.
- Or from PowerShell: `& "C:\Godot\Godot_v4.8-stable_win64.exe" --path "C:\Godot\CricketGame"`
- **Watch the computer play itself:** add `-- --autoplay` to that command.

## Controls

**Batting** (the default mode). Hold a direction, then press a stroke key as the ball arrives.

| Key | Action |
|---|---|
| Arrows | Direction. Left = off side, Right = leg side, Up = straight, Down = fine. Combine them, e.g. Up+Left = cover. No arrow = play with the line |
| A / S / D / F | Defend / ground shot / lofted shot / sweep |
| hold Shift | Back foot (otherwise footwork follows the length) |
| C (before the ball pitches) | Charge down the track |
| nothing | Leave the ball |
| R | Review when given out LBW |

**Bowling** (press Tab to switch)

| Key | Action |
|---|---|
| Arrows | Move the target marker on the pitch (Up = fuller) |
| 1–6 | Choose the variation: swing, cutters and slower ball, or off-break, googly, arm ball… |
| T | Switch between fast bowler and off-spinner |
| Space, then Space | Start the run-up, then release when the meter is about ¾ full. Overfill it = front-foot no ball |
| R | Review an LBW not-out decision |

**Any time:** Tab = bat/bowl, Enter = new innings, Space = skip to the next ball, H = hide help.

## What is modelled

- **Ball physics** (`scripts/physics/ball_sim.gd`): gravity, air drag, late swing, spinner's drift, bounce, seam and spin off the pitch. Every delivery is aimed by a solver, so it pitches where the bowler intended.
- **Shots** (`scripts/batting/shot_system.gd`): about 45 named shots, from direction × footwork × stroke type. The result depends on timing, how well the shot suits the ball's line and height, and how much the ball moved late. Edges (outside, inside, top) and played-on dismissals happen naturally.
- **LBW and DRS** (`scripts/rules/lbw_engine.gd`): Law 36 plus the ICC ball-tracking protocol:
  - Pitched outside leg is not out.
  - Impact must be in line, unless no shot was offered.
  - Umpire's Call zones for impact and wickets.
  - On a not-out decision, impact 3 m or more from the stumps stands. So does 2.5–3 m with less than 40 cm since pitching.
  - Umpire's Call reviews are not lost.
- **T20I rules** (`scripts/rules/match_state.gd`): no-balls and free hits (which carry over through wides), one fast short ball per over, wides, powerplay fielding limits (`scripts/fielding/fielding.gd`), and 2 unsuccessful reviews per innings.
- **AI** (`scripts/ai/`): the batter misjudges length, and can misread a googly or arm ball. It chooses shots that suit the ball, digs out yorkers and flicks them off the pads, leaves wide balls, and hooks or ducks bouncers. The bowler follows simple plans (mostly the off-stump channel, plus yorkers, short balls and variations).

## Tests

```powershell
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path "C:\Godot\CricketGame" -s res://tests/run_tests.gd
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path "C:\Godot\CricketGame" --fixed-fps 60 -s res://tests/play_smoke.gd
```

- `run_tests.gd` runs 62 checks: LBW law, DRS categories, aiming accuracy, fielding restrictions, free hits and bouncers, leg-side yorkers, and an AI-v-AI balance check over 3,000 balls.
- `play_smoke.gd` drives the real game with key presses.

The developer flag `-- --autoplay --force-lbw` makes every ball pad up, to check the DRS replay.

## Not yet built (next steps)

Running between the wickets and run-outs, wicket-keeper and fielder animations, real 3D character models, both innings with a chase, ODI and Test formats, sound and commentary, menus, and the Android build.
