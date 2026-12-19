# Cricket League 2026 (Godot 4.8)

An original cricket game: full limited-overs matches with real ball physics, a 360° shot system, animated players,
and rules taken from the **ICC Men's T20I and ODI Playing Conditions (October 2026)**, including DRS ball-tracking for LBW.

## Run it

- **Play:** double-click `C:\Godot\Godot_v4.8-stable_win64.exe`, choose **Import**, pick `C:\Godot\CricketGame\project.godot`, then press **F5**.
- Or from PowerShell: `& "C:\Godot\Godot_v4.8-stable_win64.exe" --path "C:\Godot\CricketGame"`
- **Watch the computer play itself:** add `-- --autoplay` to that command.

## A match

1. On the menu, pick:
   - the format (Quick 5 overs, T10, T20 or ODI 50)
   - your team and the opponent, and the difficulty
   - the pitch (Balanced, Green seamer, Dusty turner, Flat road)
   - day or floodlit night
   - graphics (High, Balanced, Performance), action replays on or off, and your toss call
2. If you win the toss, choose to bat or bowl.
3. You bat when your side bats and bowl when it fields.
4. Innings break: scorecard and target. Then the chase. Then the result ("won by 23 runs", "won by 4 wickets (7 balls left)") with full scorecards.
5. Scores level? A **Super Over** decides it, under ICC Appendix F:
   - 6 balls, 2 wickets; the side that batted second bats first.
   - One review each.
   - Repeat Super Overs until there is a winner. Batters already out in a Super Over and the previous Super Over's bowler can't take part.

## Controls

**Batting.** Hold an arrow to aim, then press **S** as the ball arrives.

- A yellow arrow on the ground shows where you're aiming.
- On Easy and Normal, a blue ring shows where the ball will pitch.
- After each shot, a bar shows how early or late you were. Green is perfect.
- Your footwork follows the length of the ball.

| Key | Action |
|---|---|
| Arrows | Aim, as you see it on screen. Up = straight back past the bowler, Down = fine, Left/Right = that side. Combine them. No arrow = play the line |
| **S** | Shot along the ground |
| **Shift + S** (or D) | Lofted shot |
| A | Block |
| F | Sweep |
| C (early) | Charge down the track |
| nothing | Leave the ball |
| **E** | Call a run, or go for another |
| **Q** | Stop, or send your partner back (if he's less than halfway) |
| R | Review an LBW |

**Bowling.** Move the yellow target, pick a delivery, then press Space to run in and Space again with the needle in the green.

- While you aim, coloured bands on the pitch mark the lengths (yorker, full, good length, short, bouncer). The panel names your target's length and line.
- The meter: green = accurate, amber = it may stray, red = front-foot no ball. A line after each ball tells you how you released it.
- The blue ring shows where your ball actually pitched.

| Key | Action |
|---|---|
| Arrows | Move the target on the pitch (Up = fuller) |
| Q / E or 1–6 | Change delivery. Pace: seam, inswing, outswing, off/leg cutter, slower ball. Spin: off-break, leg-break, googly, top-spinner, arm ball, slider |
| B | Change bowler (on the first ball of an over) |
| Space, then Space | Run in, then release with the needle in the green. In the red = front-foot no ball |
| R | Review an LBW not-out |

**Any time:** V = camera (Standard, Batter's eye, Stump cam, Side-on), K = scorecard, H = help, Esc = menu, Space = next ball.

## What's in it

- **Realistic look:**
  - Every player is a realistic human body. It's CC0, see `assets/LICENSES.md`.
  - A shader dresses each player in their team's coloured kit with shoes and varied skin tones. Helmets, caps, umpire hats, pads and gloves are fixed to the bones.
  - Our own animation rig drives each body's 24 bones every frame (`scripts/characters/human_body.gd`). Two-bone IK keeps hands on the bat and feet on the ground.
  - The ground uses photographic grass and pitch textures, with mowing stripes and a worn pitch.
  - A real HDR sky photo lights the scene, rendered with a filmic tonemapper (AgX), soft sun shadows, ambient occlusion, bounced light, temporal anti-aliasing and slight broadcast-camera blur on the stands.
  - A white ball and black sightscreens, as in coloured-kit cricket.
  - About 15,000 seated spectators who sway, then jump up with their arms in the air for boundaries and wickets.
- **Graphics presets:** on a GTX 1650 at 1600×900, Balanced runs at a steady 60 fps (the screen's limit), High at about 48 fps, and Performance at 60.

- **Ball physics** (`scripts/physics/ball_sim.gd`): drag, late swing, drift, bounce, seam and spin. A release solver makes every delivery pitch where the bowler aimed it.
- **Shots** (`scripts/batting/shot_system.gd`): about 45 named shots from direction × footwork × stroke. The result depends on timing, line, height and late movement. Edges, top edges and played-ons happen naturally.
- **Players** (`scripts/characters/`): articulated cricketers.
  - Arms and legs are solved with inverse kinematics, so hands stay on the bat handle through every stroke.
  - Run cycles are driven by actual movement, and heads track the ball.
  - Bowling action: gather, leap, windmill and follow-through.
  - Fielders walk in, chase, dive, pick up and throw. The keeper squats and takes the ball.
  - The umpire signals out, four, six, wide and no ball.
- **Running between the wickets** (`scripts/game/running.gd`): batters accelerate, turn and ground their bats. Fielders throw to the end where a run-out is likelier. Direct hits or the keeper/bowler break the stumps. Run-outs are decided by who made their ground.
- **Rules** (`scripts/rules/`):
  - Law 36 LBW and the ICC DRS ball-tracking protocol: Umpire's Call, the 3 m rule, and Umpire's Call reviews kept.
  - No ball → free hit (carried over through wides).
  - Fast short balls per over: 1 in T20I, 2 in ODI.
  - Powerplay fielding limits: T20I 2 / 5; ODI 2 / 4 / 5.
  - Bowler over limits, and no bowler bowls consecutive overs.
- **Action replays** (`scripts/game/replay.gd`): after every four, six and wicket (LBWs get the ball-tracking replay instead) the last few seconds play again at half speed from other angles.
  - Wickets: a low camera at square leg, or behind the stumps for a bowled.
  - Boundaries: square leg for the stroke, then a cut to a low camera by the rope.
  - Space skips a replay. Turn them off on the menu or with `--no-replays`.
- **Left-handed batters:** each team has some. The field, run-up and graphics mirror for them, while the game logic stays the same tested code.
- **Pitch and conditions:**
  - A green pitch seams and bounces.
  - A dusty one turns and keeps low or jumps.
  - A flat road does little.
  - The white ball swings more under lights.
- **Sound** (`scripts/audio/sfx.gd`): all synthesised at start-up, no audio files:
  - The bat sound changes with timing: a deep crack when middled, a thin click off an edge.
  - Bounce, stumps clatter, crowd murmur, roars, "ooh"s and applause.
- **Commentary** (`scripts/match/commentary.gd`): varied ball-by-ball lines, fifties and hundreds, and chase updates every over.
- **Teams** (`scripts/match/team.gd`): four fictional sides, each with batting and bowling ratings. Better batters time the ball better, weaker bowlers spray it more, and the batting side pushes harder at the death and in a tough chase.
- **Stadium** (`scripts/world/world_builder.gd`): a tiered bowl with about 15,000 spectators, a roof, floodlights, sightscreens, a rope, LED boards and a live big-screen score. The outfield is mown and the pitch is cracked.

## Tests

```powershell
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path "C:\Godot\CricketGame" -s res://tests/run_tests.gd
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path "C:\Godot\CricketGame" --fixed-fps 60 -s res://tests/play_smoke.gd
```

- `run_tests.gd` runs 94 checks, covering:
  - LBW, DRS, aiming, fielding limits for both formats, free hits and bouncers
  - leg-side yorkers, running and run-outs, bowling changes, scorecards and match results
  - an AI-v-AI balance run over 3,000 balls (about 6 runs an over, a wicket every ~20 balls)
- `play_smoke.gd` plays a whole quick match through the real game with key presses.
- `super_over_smoke.gd` forces a tie and plays the Super Over(s) through the real game.
- `replay_smoke.gd` plays a computer-v-computer match and checks that every replay starts, ends and hands back to play.

Developer extras:
- `-- --autoplay --force-lbw` makes every ball pad up.
- `--night` starts under lights, and `--cam=1` starts in the batter's-eye view.
- `--quality=0|1|2` picks a graphics preset, and `--fps` prints the frame rate.
- `--simple` swaps the realistic players for the old primitive figures.
- `res://scenes/model_view.tscn` shows the human model.
- `res://scenes/gallery.tscn` shows the player rig's poses.

## Next steps

Test matches, field settings you can edit, tournaments, finger and wrist detail on the bat grip, more body types and faces, and motion-captured animation.
