# Cricket League 2026: project guide

An original, realistic cricket game for Windows PC, built in Godot. The goal is a game that is clearly ahead of
EA Sports Cricket 07 and moves toward modern broadcast realism (the owner's visual reference is Cricket 26 gameplay).
See `HANDOFF.md` for the current state and the next task.

## Engine and tools

- **Godot 4.8 stable, standard build (not .NET). GDScript only.** Renderer: Forward+ (Vulkan).
  - Editor / game: `C:\Godot\Godot_v4.8-stable_win64.exe`
  - Console build for scripts and tests: `C:\Godot\Godot_v4.8-stable_win64_console.exe`
- Target platform: **Windows PC** (keyboard first). Android is **on hold** at the owner's request.
- Reference GPU: **NVIDIA GTX 1650**. The default "Balanced" graphics preset must hold **60 fps at 1600×900**. Measure with `-- --autoplay --fps`.
- Git: branch `main`, remote `origin` = https://github.com/kashyap1807/cricket-game (private). Commit each finished stage and push.
- The GitHub CLI is at `C:\Users\KASHYAP CHUDASAMA\AppData\Local\Programs\GitHubCLI\bin\gh.exe`. It is not on the Git Bash PATH.

## Permanent rules

1. **Assets: only CC0 or clearly licensed for this use.** Record every third-party file in `assets/LICENSES.md` (source URL plus licence). Ask the owner before downloading anything.
2. **Never use anything from the owner's Cricket 07 folder** (`D:\Games\EA.Cricket.07...`). It is EA's copyrighted game, not source code. Don't copy any commercial game's names, art, audio, menus or look either.
3. **Teams and players are fictional.** No real cricketers, teams, leagues or sponsors.
4. **Rules come from the ICC Men's Playing Conditions (October 2026: Test, ODI, T20I).** When code implements a rule, cite the clause in a comment, e.g. `# clause 41.6`, `# Appendix D 3.4.6`.
5. **Game logic is scene-free and tested.**
   - Rules, physics, AI and match logic are `RefCounted` classes with no nodes.
   - Scene code (`main.gd`, `actors.gd`, `world_builder.gd`, `hud.gd`) only drives visuals and input.
   - The tests call the same logic classes the game uses.
6. **The logic works in a right-hander's frame.**
   - Left-handers are mirrored on screen only: `main._vis()` and `Actors.mirror` / `Actors.M()`.
   - Never mirror the logic itself.
7. **After every change:**
   - Run `--import` if you added a `class_name`.
   - Run the tests and the smoke matches.
   - For visual changes, render frames with `--write-movie` and look at them before saying a change works.

## Coordinates and units

- Metres, seconds, km/h only for display. **y is up.**
- **The striker's stumps are at z = 0 and the bowler's stumps at z = 20.12.** Popping creases are at z = 1.22 and z = 18.9.
- **x: off side is negative** for a right-handed batter (the LBW `off_sign` is -1). Pitch centre: `Dims.PITCH_CENTRE` = (0, 0, 10.06).
- The boundary is a 65 m radius from the pitch centre. The 30-yard circle is two 27.43 m semicircles joined by straight lines (`Dims.is_outside_circle`).
- Ball paths are arrays of samples `[t, pos, flag]`:
  - Deliveries are sampled at `BallSim.DT` = 1/240 s; the flag means "has pitched".
  - Hit balls are sampled at `HIT_DT` = 1/60 s; the flag means "still in the air".
- The broadcast camera sits behind the bowler's arm at (0.6, 9, 52) with a 13° field of view.

## Architecture

```
main.gd (Phase state machine: MENU → TOSS → READY → RUNUP → FLIGHT → IN_FIELD → REVIEW_WINDOW → REPLAY → RESULT → ACTION_REPLAY → BREAK → MATCH_OVER)
 ├─ Replay .................................. ring buffer of the last 8 s (ball, skeletons, bats, stumps) and slow-motion playback
 ├─ Match / MatchState / MatchFormat ........ toss, innings, chase, Super Over, cards, format rules
 ├─ AiBowler → Delivery.make() → BallSim .... aim, release solver, flight (swing, seam, spin, bounce)
 ├─ AiBatter / your keys → ShotSystem ....... 360° shot choice and the contact model
 ├─ BallResolver ............................ contact, edges, pad/stumps/keeper interception, LBW data
 ├─ LbwEngine ............................... Law 36 plus DRS ball-tracking protocol and review status
 ├─ Fielding.resolve() → Running ............ catches, boundaries, pick-ups, then running and run-outs in real time
 ├─ Commentary, Sfx (procedural audio), Hud
 ├─ Actors ── Rig (invisible animation driver: poses, IK, run cycle, head tracking)
 │             └─ HumanBody (realistic CC0 human; retargets the Rig onto 24 bones every frame; kit shader)
 └─ WorldBuilder ............................ stadium, crowd, ground and pitch shaders, HDRI sky, lights, quality presets
```

### Key flows

- **One ball:**
  1. `_release()` builds a `Delivery` and simulates it.
  2. The AI shot is resolved straight away with `BallResolver.resolve_ball`. Your shot is resolved when you press a key.
  3. `_tick_flight` plays the ball back.
  4. On contact, `_begin_field()` runs `Fielding.resolve` and `Running.start`, then `_tick_field` plays them out.
  5. The ball ends through `_finish_hit()` or `_end_delivery()`, then `_complete_ball()`, which calls `MatchState.record()`, the crowd, the umpire signal and the commentary.
- **Action replay (four, six, wicket; not LBW):**
  - `Replay.record()` runs from `main._process` in `RUNUP`, `FLIGHT` and `IN_FIELD`, plus the first 0.6 s of `RESULT` so the bails are caught. It snapshots at 30 Hz: the ball, every `Rig`'s transform, every `HumanBody` bone pose, the bats, stumps and bails. `_begin_field()` marks the contact time and `_to_ready()` clears the buffer.
  - `_complete_ball()` sets `replay_pending`. When `RESULT` ends, `_begin_action_replay()` switches to `Phase.ACTION_REPLAY`: it stops each `Rig._process`, skips `actors.update`, and `Replay.tick()` writes interpolated poses straight onto the skeletons at 0.5× speed.
  - Cameras are in `_update_camera`: stump cam for bowled, low square-leg for wickets, and for boundaries a cut from square leg to a low camera inside the rope. Space skips (`_end_action_replay()`).
  - Only with the realistic bodies (`Actors.realistic`); the menu row "Replays" or `--no-replays` turns it off.
- **LBW:** `_lbw_appeal()`, then `_start_replay(reviewed)` (ball-tracking graphic), then `_finish_lbw()`. Umpire's Call reviews aren't lost (`MatchState.use_review`).
- **Innings:** `_after_result()` calls `Match.next_innings()`. That returns false when the match is over. A tie starts Super Overs (Appendix F).
- **Animation:**
  - `Actors` sets poses and targets on each `Rig` (`Poses.*`, bat keyframes `_bat_keys`, fielder jobs).
  - `Rig._process` blends poses, adds the gait and solves IK in rig-local space.
  - It then calls `HumanBody.retarget()`.

### Folder structure

```
CricketGame/
├─ project.godot              rendering settings (TAA, shadow sizes, anisotropic filtering)
├─ CLAUDE.md  HANDOFF.md  README.md
├─ scenes/
│  ├─ main.tscn               the game (script: scripts/game/main.gd)
│  ├─ gallery.tscn            dev: Rig poses with primitive figures
│  └─ model_view.tscn         dev: the human model front and side
├─ scripts/
│  ├─ core/dims.gd            field dimensions and constants (Dims)
│  ├─ physics/ball_sim.gd     delivery and hit-ball simulation, path sampling helpers (BallSim)
│  ├─ bowling/delivery.gd     variations, release solver, pitch and night conditions (Delivery)
│  ├─ batting/shot_system.gd  shot names, angles, timing and contact model (ShotSystem)
│  ├─ ai/ai_batter.gd  ai/ai_bowler.gd
│  ├─ game/ball_resolver.gd   per-ball resolution (BallResolver)
│  ├─ game/running.gd         running between the wickets and run-outs (Running)
│  ├─ game/replay.gd          action-replay recorder and player (Replay)
│  ├─ game/main.gd            state machine, input, cameras, glue (largest file: candidate for splitting)
│  ├─ fielding/fielding.gd    field placements per phase, catch/field/boundary resolution (Fielding)
│  ├─ rules/lbw_engine.gd  rules/match_state.gd  rules/match_format.gd
│  ├─ match/match.gd  match/team.gd  match/commentary.gd
│  ├─ characters/rig.gd  poses.gd  actors.gd  human_body.gd
│  ├─ world/world_builder.gd  stadium, shaders, sky, lights, set_night(), set_quality()
│  ├─ ui/hud.gd               all 2D UI, built in code (no .tscn UI)
│  ├─ audio/sfx.gd            sound synthesised at start-up (no audio files)
│  └─ dev/                    developer scenes' scripts
├─ assets/                    CC0 only. See assets/LICENSES.md
│  ├─ characters/man_base_rigged.glb (+ textures)
│  ├─ hdri/                   day_partly_cloudy_4k.hdr, night_clear_2k.hdr
│  └─ textures/grass/  textures/pitch/
└─ tests/
   ├─ run_tests.gd            logic tests (94 checks)
   ├─ play_smoke.gd           a whole quick match through the real game, driven by key presses
   ├─ super_over_smoke.gd     forced tie → Super Over through the real game
   └─ replay_smoke.gd         a computer-v-computer match: every replay starts, ends and hands back; one is skipped
```

## Commands

```powershell
# play
& "C:\Godot\Godot_v4.8-stable_win64.exe" --path "C:\Godot\CricketGame"
# register new class_name scripts / re-import assets
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path "C:\Godot\CricketGame" --import
# tests
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path "C:\Godot\CricketGame" -s res://tests/run_tests.gd
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path "C:\Godot\CricketGame" --fixed-fps 60 -s res://tests/play_smoke.gd
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path "C:\Godot\CricketGame" --fixed-fps 60 -s res://tests/super_over_smoke.gd
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path "C:\Godot\CricketGame" --fixed-fps 60 -s res://tests/replay_smoke.gd
# parse-check one script
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --headless --path "C:\Godot\CricketGame" --check-only -s res://scripts/game/main.gd
# render frames to look at (PNG sequence); then open a few PNGs
& "C:\Godot\Godot_v4.8-stable_win64_console.exe" --path "C:\Godot\CricketGame" --resolution 1600x900 --write-movie <dir>/f.png --fixed-fps 30 --quit-after 150 -- --autoplay
```

User arguments (after `--`):

| Argument | Effect |
|---|---|
| `--autoplay` | computer v computer quick match, printing one log line per ball |
| `--night` | start under lights |
| `--cam=0..3` | camera: 0 broadcast, 1 batter's eye, 2 stump cam, 3 side-on |
| `--quality=0..2` | graphics: 0 High, 1 Balanced, 2 Performance |
| `--fps` | print the GPU name and frame rate |
| `--simple` | primitive figures instead of the realistic players |
| `--force-lbw` | every ball pads up (DRS check) |
| `--log-frames` | print the frame number when a left-hander is on strike |
| `--no-crowd` | hide the crowd (performance check) |
| `--no-replays` | switch action replays off |

## GDScript and Godot gotchas learned here

- `:=` can't infer a type from a Variant (Dictionary values, ternaries mixing types). Write the type out: `var x: float = d["k"]`.
- `signal` is a reserved word, so it can't be a function name. Parameters named `name` shadow `Node.name`.
- A new `class_name` isn't visible to other scripts until you run `--import`.
- `look_at` fails when the direction is parallel to the up vector. Guard against it (see `Rig._look`).
- A mirrored node (negative-scale basis) needs rig-local maths. `Rig._solve` and `HumanBody.retarget` work in rig space for this reason.
- Static vars hold shared state: `Delivery.pitch`, `Delivery.night`, `Actors.realistic`, `WorldBuilder.crowd_material`, and the `HumanBody` mesh and material cache.
- Paths longer than about 260 characters fail in Godot and Python on this machine. Copy files to a short path first.
- Headless test runs print "leaked at exit" warnings when a script quits mid-scene. These are harmless.

## Conventions

- Tabs for indentation, typed GDScript, `##` doc comments on classes and public functions.
- Comments explain *why* or cite the rule. Don't restate the code.
- Commit messages: a summary line, a bullet body, then `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Keep `README.md` (for players: how to play and what's in it), `HANDOFF.md` (current state) and this file current at the end of each stage.
