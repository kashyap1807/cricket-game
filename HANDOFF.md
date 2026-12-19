# Handoff: 2026-12-19

Read `CLAUDE.md` first: it has the architecture, rules and commands. This file is the current state.

## Just finished: realism stage (commit `f61b951`, pushed to `origin/main`)

- **Realistic players.**
  - A CC0 human (`assets/characters/man_base_rigged.glb`, Grab3D) replaces the primitive figures.
  - `HumanBody` (`scripts/characters/human_body.gd`) retargets the existing `Rig` onto the model's 24 bones every frame, with its own two-bone IK for arms and legs.
  - The kit is painted by a shader. Each vertex is tagged once as skin, shirt, trousers or shoe from its rest position; instance uniforms set the colours and skin tone.
  - Helmets, caps, hats, pads and gloves sit on `BoneAttachment3D` nodes.
- **The `Rig` is now an invisible driver.** `build(kit, false)` strips its meshes, and IK and head-look run in rig-local space, so left-handers stay correct. `Actors.realistic` (or `--simple`) switches back to the primitive figures.
- **Real ground and sky.**
  - Grass: ambientCG Grass005 in the ground shader, with mowing stripes.
  - Pitch: Poly Haven dry_ground_01, with a grass cover, worn strip and footmarks.
  - Sky: Poly Haven HDRIs, day and night.
- **Broadcast rendering.** AgX tonemapping, soft sun shadows, SSAO and SSIL, TAA, anisotropic filtering, depth-of-field blur on the stands, a white ball and black sightscreens.
- **Crowd.** About 15,000 seated spectators drawn as one MultiMesh, each figure about 120 triangles. A crowd shader makes them sway and react through `WorldBuilder.crowd_material` "excite".
- **Graphics presets.** `WorldBuilder.set_quality(w, 0|1|2)`, set from the menu row "Graphics". Measured on the GTX 1650 at 1600×900:

  | Preset | fps |
  |---|---|
  | High | ~48 |
  | Balanced (default) | ~60 |
  | Performance | ~60 |

Earlier stages are all in `main`:
- prototype physics, shots, LBW/DRS
- full matches, formats, running and run-outs
- left-handers, Super Over, sound, commentary, cameras, day/night, pitch types

## Test status (last run, on the realism commit)

- `tests/run_tests.gd`: **94 checks, 0 failures.** AI-v-AI balance: about 6.7 runs an over, a wicket every ~16 balls.
- `tests/play_smoke.gd`: a full quick match through key presses, no errors.
- `tests/super_over_smoke.gd`: a forced tie is decided by Super Over, no errors.

## Known bugs and limitations (most important first)

1. **Every player has the same body and face.** Only kit colours and skin tone vary. No height or build variation.
2. **Hands don't grip the bat.** The model has no finger bones; the wrists are IK'd onto the handle and the open hands overlap it. The bat's orientation in the hands isn't matched either.
3. **Feet** are the model's bare feet painted as shoes, which shows in close-up cameras.
4. **Animation is procedural** (`Poses` plus IK plus a code-driven run cycle). Close-ups look stiff, especially strokes, bowling actions and dives. Horizontal-bat shot keyframes (`Actors.start_shot`) are approximate.
5. **The helmet is a plain dome** (`HumanBody._equipment`) and reads as a coloured ball from the broadcast camera.
6. **Night barely looks like night** from the broadcast camera. Floodlights light the field evenly and the sky is mostly out of shot.
7. **The sound has never actually been heard.** Tests run with the audio switched off. Volumes and timbre are guesses (`scripts/audio/sfx.gd`).
8. **Scoring is a little low for T20.** It's about 6.7 runs an over against a real-world ~8. The AI batter collapses against near-perfect meter bowling (smoke test: 34/2 to 7/3 in 5 overs). Run-outs may be over-represented (they were about 13% of AI dismissals before the fielder-acceleration change; not re-measured since).
9. **For left-handers the bowler appears to bowl round the wicket.** The display is mirrored but the logic is always over the wicket.
10. **Not implemented:**
    - byes, leg byes and overthrows; runs off wides or no-balls other than boundaries
    - caught-behind and edge DRS (only LBW goes to ball-tracking)
    - a field editor and user-controlled fielding
    - Test matches
    - saving progress, tournaments, replays
11. **`scripts/game/main.gd` is about 1,200 lines.** It's the obvious refactor target: split the cameras, input and ball flow out.
12. Shot naming oddities, e.g. a "Cover drive" can be lofted for six because ground shots can pop up when mistimed.
13. **Tooling:**
    - Git 2.39 makes the `gh` CLI warn that its expiring HTTPS token can go stale. If a push fails with an auth error, run `gh auth login` again.
    - Headless test exits print harmless "leaked" warnings.

## Key file paths

| What | Where |
|---|---|
| State machine, input, cameras, ball flow | `scripts/game/main.gd` |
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
| Tests | `tests/run_tests.gd`, `tests/play_smoke.gd`, `tests/super_over_smoke.gd` |
| Asset licences | `assets/LICENSES.md` |

## Exact next task: action replays of boundaries and wickets

**Goal:** after every four, six or wicket, show a short slow-motion replay from a different camera angle, the way TV coverage does. The player can skip it with Space.

### Implementation plan

1. **New `scripts/game/replay.gd` (`class_name Replay`, scene-free buffer).** Each frame, record a snapshot into a ring buffer covering the last ~8 s at 30 Hz:
   - the ball's global position
   - for every `Rig` in `Actors` (batter, non-striker, bowler, umpires, fielders): the rig's global transform, plus its `HumanBody` skeleton bone poses (position and rotation for all 24 bones)
   - the bat node's transform
   - the bails' and stumps' transforms
2. **Record from `main._process`** only while the phase is `RUNUP`, `FLIGHT` or `IN_FIELD`. Clear the buffer at `_to_ready()`.
3. **Add a `Phase.ACTION_REPLAY` to `main.gd`,** entered from `_complete_ball()` when the ball was a four, a six or a wicket (and not an LBW, which already gets the ball-tracking replay).
   - Stop rig updates: `set_process(false)` on each rig, so `Rig._process` and `HumanBody.retarget` don't overwrite the recording.
   - Play the snapshots back at 0.4× speed by applying the bone poses directly to each `Skeleton3D`, along with the rig transforms and the ball.
   - Restore normal processing afterwards, then go on to `RESULT`.
4. **Replay cameras:**
   - Wickets: a low side-on view at the striker's end, plus a stump cam for bowled dismissals.
   - Boundaries: a ground-level view from the boundary edge, following the ball.
   - Show a "REPLAY" tag in the HUD. Space skips it.
5. **Add a menu row "Replays: On / Off"** (default On) and a `--no-replays` argument for the tests.
6. **Tests:**
   - Extend `play_smoke.gd`, or add `tests/replay_smoke.gd`, to show that a replay starts after a boundary or wicket and returns to `READY` without errors.
   - `run_tests.gd` must stay at 0 failures.
7. **Verify visually** with `--write-movie` frames of a replay at the broadcast and replay angles. Check that the frame rate on Balanced stays at 60 (`--fps`).
8. **Update README, CLAUDE.md** (architecture: the replay flow) **and this file.** Commit and push.

After that, the planned order is:
1. better hands and grip, and helmet shape
2. body and face variety
3. byes, leg byes and overthrows
4. a field editor
5. splitting `main.gd`
6. Test matches
