# RivalsProAI

Roblox Studio Luau AI modules for RIVALS. Place the modules in
`ServerScriptService.RivalsProAI` as ModuleScripts (same names, `.lua` stripped):

| Module | Phase | Status | Requires |
|---|---|---|---|
| `AI_Config` | 1 | shipped | — |
| `AI_MathAndPhysics` | 1 | shipped | `AI_Config` |
| `AI_Perception` | 2 | shipped | `AI_Config`, `AI_MathAndPhysics` |
| `AI_ParkourEngine` | 3 | shipped | `AI_Config`, `AI_MathAndPhysics` |
| `AI_MapMemory` | 3.5 | shipped | `AI_Config` |
| `AI_WeaponCounters` | 4 | in progress | `AI_Config`, `AI_MathAndPhysics`, `AI_Perception` |
| `AI_UtilityManager` | 5 | queued | — |
| `AI_TacticalBrain` | 5 | queued | — |
| `NPC_BrainBootstrap` | 5 | queued | — |

## Phase 1 — AI_Config / AI_MathAndPhysics

- Attribute schema, difficulty presets (Hard / Pro / Nightmare), weapon,
  projectile, engagement, utility and map tables, live `AI_Config.Bind`.
- Maid cleanup, angle/vector helpers, sticky aim math, ballistic arcs,
  projectile kinematics, deterministic RNG, humanised aim noise.

## Phase 2 — AI_Perception (v2.0.0)

- 9-point extremity raycast visibility (60 Hz), 7-ray peek-edge fan
  (`PredictPeekEdge`), corner pre-fire (`EvaluateCornerPrefire`), sticky
  high-frequency aim lock with recoil compensation, loadout/animation/stance
  analysis, hazard + projectile scanner, cover / high-ground scoring.

## Phase 3 — AI_ParkourEngine (v3.0.0)

- Slide / slide-cancel / downhill slide, bhop window, air strafing,
  crouch-duck, obstacle scan with ledge vault (mantle), jiggle-peek bursts,
  jump-pad discovery/routing, spaced paths, per-NPC 60 Hz controller.

## Phase 3.5 — AI_MapMemory (v1.0.0)

- Parses the real RIVALS nav `.bin` assets: header JSON, node positions,
  next-hop and distance matrices, grid cell map; bounded LRU cache.
- Validates the exact byte size, header, node finiteness and every matrix /
  grid entry before caching; malformed input fails closed.
- Answers graph queries (`ShortestPath`, `PlanRoute`, reachability, snap,
  distance) from the stored navigation graph.
- Binds graph coordinates to the placed map's `Primary.CFrame` using the hub
  transform; rejects tilted placements (`|UpVector.Y| < 0.999`).
- Keeps hand-authored `AI_Config.MapProfiles` authoritative; maps resolving
  to `Default` get a profile derived from measured graph metrics.
- Optional hub module: if download, compile or runtime fails, Phases 1–3
  keep running and the bridge clears map state.

## Phase 4 — AI_WeaponCounters (v4.0.0)

Deterministic + utility-weighted counter-play routines adapting movement,
weapon switching, cadence and firing to the enemy's active threat. Covers
the full RIVALS weapon matrix plus 2026 utility/hazard counters.

## Verification

Compiled with `luau-compile --null` and exercised against a CLI stub harness
(RunService.Heartbeat, workspace raycasts, CollectionService tags, Part /
Character / Tool factories). `AI_MapMemory` runs against the real 1,065,157-byte
`assets/Arena.bin` fixture (956 checks), plus hub loader, module bundle and
bridge runtime harnesses (58 / 16 / 284 checks).
