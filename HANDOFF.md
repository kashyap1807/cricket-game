# Handoff: 2026-12-19

Read `CLAUDE.md` first: it has the architecture, rules and commands. This file is the current state.

## Just finished: action replays

After every four, six and wicket (not LBW, which keeps its ball-tracking replay) the last few seconds play again in slow motion from other angles.

- **`scripts/game/replay.gd` (`class_name Replay`).**
  - A ring buffer of the last 8 s at 30 Hz: the ball, each `Rig`'s transform, every `HumanBody` bone pose (position and rotation, 24 bones), both bats, the stumps and the bails.
  - Playback interpolates between snapshots and writes the poses straight onto the skeletons.
  - Speed is `Replay.SPEED` = 0.5 (the plan said 0.4×; 0.5× keeps a boundary replay near 8 s). The slice starts `LEAD_IN` = 1 s before the bat meets the ball and is at most `MAX_WINDOW` = 4 s of play.
- **`main.gd`:**
  - New `Phase.ACTION_REPLAY`, entered when `RESULT` ends if `_complete_ball()` set `replay_pending`.
  - Recording runs in `RUNUP`, `FLIGHT`, `IN_FIELD` and the first 0.6 s of `RESULT` (so the bails flying are caught). `_begin_field()` marks the contact time and `_to_ready()` clears the buffer.
  - While it plays, each `Rig._process` is off and `actors.update` is skipped. Both are restored in `_end_action_replay()`.
  - Space skips a replay, or the result banner before it.
- **Cameras** (`_update_camera`). Each is a low fixed camera that looks at the ball and zooms to keep it framed:
  - bowled: behind the stumps
  - other wickets: low at square leg
  - boundaries: square leg for the stroke, then a cut to a camera inside the rope
- **UI:** a red "REPLAY 0.5x / SPACE to skip" tag at the top. The menu row "Replays: On / Off" and the `--no-replays` argument switch it off.
- **Only with the realistic bodies.** With `--simple` (primitive figures) there are no replays.
- **Tests:** `tests/replay_smoke.gd` plays a computer-v-computer match. Every replay must start, end and hand back to the match with the rigs processing again, and one is skipped with Space.

Earlier stages are all in `main`:
- realism stage: CC0 human bodies retargeted from the `Rig`, real grass, pitch and sky, broadcast rendering, a 15,000-strong crowd and graphics presets (about 60 fps on the GTX 1650 at Balanced)
- prototype physics, shots, LBW/DRS
- full matches, formats, running and run-outs
- left-handers, Super Over, sound, commentary, cameras, day/night, pitch types

## Test status (last run, on the replay work)

- `tests/run_tests.gd`: **94 checks, 0 failures.**
- `tests/play_smoke.gd`: a full quick match through key presses, no errors.
- `tests/super_over_smoke.gd`: a forced tie is decided by Super Over, no errors.
- `tests/replay_smoke.gd`: 16 replays started and 16 ended in one match, one skipped, 0 failures.

## Also done: camera and HUD rework

The game didn't look like cricket: the old camera sat 52 m back with a 13° lens, and the players were tiny. After a hit it cut to a high wide shot where the players were ant-sized. Big text boxes also covered the field.

- **Standard camera** (`main._update_camera`, the `GAME_CAM_*` constants): high and close behind the bowler's end. The batter, keeper and slips fill the middle of the screen and the bowler runs in from the bottom. It was called "Broadcast" and is now "Standard".
- **Chase camera** (`CHASE_*`): after a hit, a camera in the stand behind the bowler pans with the ball and zooms to keep about 16 m of field in frame, so the fielder chasing stays big.
- **HUD** (`scripts/ui/hud.gd`):
  - a slim score bar along the bottom: the score in the team colour, both batters, the bowler and this over, and the run rate or target
  - a small match line top-left with the powerplay, fielding limit and reviews
  - the controls help top-right
  - result messages in the lower third, above the bar
  - the functions `main.gd` calls are unchanged

## Also done: simpler batting

- **Controls:**
  - hold the arrows to aim, then press **S** for a shot along the ground, **Shift + S** (or D) for a lofted shot, A to block, F to sweep
  - footwork always comes from the length (`BallResolver.auto_foot`): Shift no longer means back foot
  - `main._aim_input()` reads the arrows
- **Guides** (`main._update_guides()`; the nodes are made in `WorldBuilder.build` as `aim_arrow` and `pitch_ring`):
  - a yellow arrow on the ground from the batter shows the direction you're aiming
  - on Easy and Normal, a blue ring appears where the delivery will pitch the moment it's released
- **Timing bar** (`Hud.TimingBar`, `hud.show_timing(e)`): after each of your shots, a bar shows how early or late you were, using the same zones as `ShotSystem.timing_label`.
- **Not done yet:** playtesting by a person; only scripted key presses and rendered frames were checked. Up on the arrows means straight back past the bowler, which on this camera points down the screen. If that feels backwards, flip `dir.y` in `_aim_input`.

## Also done: simpler bowling

- **Length bands** (`main._show_length_bands`): while you aim in `READY`, the pitch is painted with the length zones of `Delivery.length_name` for the bowler's style, each labelled. They're rebuilt when the style or the left-hand mirror changes.
- **Panel** (`hud.set_bowling`, same signature): six delivery chips with the selected one highlighted, the target's length and line, and the last ball.
- **Delivery choice:** Q / E step through the deliveries (`main._bowl_key`), and 1–6 still work.
- **Release meter** (`Hud.BowlMeter`):
  - the zones are drawn from the `Hud.METER_*` constants, and `main._release` scores the release with the same constants
  - green ±0.07 around 0.85 means no extra error; past 1.0 is a front-foot no ball (clause 21.5)
  - after each ball a line says "perfect", "early", "late" or "not timed"
- **Landing ring:** the blue `pitch_ring` shows where your delivery actually pitched.

## Checked and not checked on the replay work

- **Seen in rendered frames:** a boundary replay (stroke from square leg, cut to the rope camera) and a caught-behind replay (keeper and slip celebrating at the end).
- **Not seen:** a bowled replay (stump cam, bails flying). The recorder does capture the stumps and bails, and bowled replays ran without errors in the smoke test, but I never caught one on screen. Look at one first (`--autoplay`; a line prints when a replay starts).
- **Frame rate:** with `--autoplay --fps` on the GTX 1650 at 1600×900 and Balanced, play ran at about 43 fps today. The same figure came out with `--no-replays` and on the previous commit with these changes stashed, so the replays cost nothing measurable. The "~60 fps" in the realism notes didn't reproduce on this run: re-measure before trusting that number. During a replay the rate was 54–60.

## Known bugs and limitations (most important first)

1. **Every player has the same body and face.** Only kit colours and skin tone vary. No height or build variation.
2. **Hands don't grip the bat.** The model has no finger bones; the wrists are IK'd onto the handle and the open hands overlap it. The bat's orientation in the hands isn't matched either. Slow motion makes this more obvious.
3. **Feet** are the model's bare feet painted as shoes, which shows in close-up cameras.
4. **Animation is procedural** (`Poses` plus IK plus a code-driven run cycle). Close-ups look stiff, especially strokes, bowling actions and dives. Horizontal-bat shot keyframes (`Actors.start_shot`) are approximate. The replays show this at half speed.
5. **The helmet is a plain dome** (`HumanBody._equipment`) and reads as a coloured ball from the game camera.
6. **Night barely looks like night** from the game camera. Floodlights light the field evenly and the sky is mostly out of shot.
7. **The sound has never actually been heard.** Tests run with the audio switched off. Volumes and timbre are guesses (`scripts/audio/sfx.gd`). Replays are silent.
8. **Scoring is a little low for T20.** It's about 6.7 runs an over against a real-world ~8. The AI batter collapses against near-perfect meter bowling (smoke test: 34/2 to 7/3 in 5 overs). Run-outs may be over-represented (they were about 13% of AI dismissals before the fielder-acceleration change; not re-measured since).
9. **For left-handers the bowler appears to bowl round the wicket.** The display is mirrored but the logic is always over the wicket.
10. **Replay rough edges:**
    - the cameras sit at fixed spots and only turn to follow the ball: there are no cuts for catches or run-outs beyond the single square-leg view
    - the last frame holds for 0.9 s, and the ball has usually reached the rope or a fielder by then, so the hold is a bit dull
    - the boundary camera stays inside the rope because the boards and sightscreens block the view from outside it
11. **Not implemented:**
    - byes, leg byes and overthrows; runs off wides or no-balls other than boundaries
    - caught-behind and edge DRS (only LBW goes to ball-tracking)
    - a field editor and user-controlled fielding
    - Test matches
    - saving progress, tournaments, a replay you can trigger yourself
12. **`scripts/game/main.gd` is about 1,300 lines.** It's the obvious refactor target: split the cameras, input, ball flow and replay flow out.
13. Shot naming oddities, e.g. a "Cover drive" can be lofted for six because ground shots can pop up when mistimed.
14. **Tooling:**
    - Git 2.39 makes the `gh` CLI warn that its expiring HTTPS token can go stale. If a push fails with an auth error, run `gh auth login` again.
    - Headless test exits print harmless "leaked" warnings.

## Key file paths

| What | Where |
|---|---|
| State machine, input, cameras, ball flow | `scripts/game/main.gd` |
| Action replays: recorder and player | `scripts/game/replay.gd` |
| Animation control: poses, strokes, fielding jobs, umpire signals | `scripts/characters/actors.gd` |
| Animation driver: IK, run cycle, head tracking | `scripts/characters/rig.gd`, `scripts/characters/poses.gd` |
| Realistic body, kit shader, equipment, retargeting | `scripts/characters/human_body.gd` |
| Stadium, crowd, shaders, sky, night, quality | `scripts/world/world_builder.gd` |
| Physics and deliveries | `scripts/physics/ball_sim.gd`, `scripts/bowling/delivery.gd` |
| Shots and per-ball resolution | `scripts/batting/shot_system.gd`, `scripts/game/ball_resolver.gd` |
| Rules | `scripts/rules/lbw_engine.gd`, `match_state.gd`, `match_format.gd` |
| Match, teams, commentary | `scripts/match/` |
| Running and run-outs | `scripts/game/running.gd` |
| Fielding | `scripts/fielding/fielding.gd` |
| UI | `scripts/ui/hud.gd` |
| Sound | `scripts/audio/sfx.gd` |
| Tests | `tests/run_tests.gd`, `tests/play_smoke.gd`, `tests/super_over_smoke.gd`, `tests/replay_smoke.gd` |
| Asset licences | `assets/LICENSES.md` |

## Exact next task: better hands and grip, and helmet shape

**Goal:** the replays make two close-up weaknesses obvious, so fix them next: open hands that overlap the bat handle, and a helmet that is just a coloured dome.

### Suggested plan

1. **Grip.**
   - The model has no finger bones, so build the hands in `HumanBody._equipment`: a glove shape on each hand bone, curled round the handle.
   - Match the bat's orientation to the hands (`Actors._update_bat` and `Actors.update` set `hand_global` from the bat's local points).
   - Check it from the batter's-eye and side-on cameras and in a replay.
2. **Helmet.** Replace the dome in `HumanBody._equipment` with a shell, peak and a proper faceguard grille, still painted in the team colour.
3. **Verify** with `--write-movie` frames from `--cam=1` and `--cam=3`, and in a replay (`--autoplay` prints a line when one starts). Check that Balanced still holds 60 fps (`--fps`).
4. **Tests and docs:** `run_tests.gd` must stay at 0 failures. Update README, CLAUDE.md and this file. Commit and push.

After that, the planned order is:
1. body and face variety
2. byes, leg byes and overthrows
3. a field editor
4. splitting `main.gd`
5. Test matches
