# TRENCHLINE — Modern Warfare RTS (Godot 4.7 → Web)

Top-down real-time strategy on a 192×192 tile map: supply lines, trenches,
hills, towns, bridges, drones and a logistics-hungry OPFOR commander.

**Play:** https://c000nstantin420-rgb.github.io/trenchline/

## What is in it

- **Two towns, eleven objectives, one winner.** Hold oil derricks, ammo plants,
  rail stations and the majority of houses in ALDENHOF / STEINBACH to earn
  victory points (first to 100 wins). Or storm / capture the enemy HQ.
- **Logistics is the game.** Vehicles burn fuel, guns burn ammo. HQ, stations and
  rail-linked depots refill from the pool; forward depots only get stock from
  supply trucks you route (right-click own depot with a truck selected) or a rail
  line your engineers lay from HQ. Cut the line and the enemy stalls.
- **12 unit types.** Rifle squad, sniper team, engineers, AT team, MBT, IFV
  (transports a squad), supply truck, howitzer, MLRS, recon drone, FPV strike
  drone, AA truck.
- **Snipers & stealth.** Sniper teams and AT teams are concealed — invisible and
  untargetable until they fire or an enemy comes within 130 px (recon drones
  detect hidden troops from 200 px; forests hide troops from drones beyond
  5 tiles and from ground LOS beyond 2). Snipers gain +30 % range and +35 %
  vision on hills (high ground).
- **Urban vs open combat.** Town rubble gives infantry 0.72 cover (grass 1.0),
  absorbs 20 % of blast damage, halves vehicle speed, buildings block LOS and
  can be garrisoned (infantry fights from inside, +15 % range, hard to hit).
- **Terrain is an actor.** Engineers drag-dig trench lines (0.30 direct damage
  to infantry inside), lay rail, build bridges, depots, bunkers — and demolish
  bridge spans (units standing on them go down).
- **Artillery needs a spotter.** Howitzer (155 mm, 20 s reload) and MLRS (6-rocket
  salvo) fire only at targets someone on the team can see; without a spotter the
  shell scatters 60–190 px. Drone spotting is the intended play.
- **AI commander.** OPFOR expands to objectives, runs truck logistics, digs
  trenches, rebuilds blown bridges, keeps snipers in forest/hill ambush posts,
  sends guerrilla raids after your supply trucks, stages combined-arms waves at
  a forward point before assaulting, and keeps recon drones over the front.
- **You fight the fog.** Per-team visibility grid, fog-of-war shader and minimap
  fog; hidden units are drawn only when actually detected.

## 3D view (Round 3)

- **Real 3D rendering** (Godot 4.7 Compatibility/GLES3, works in WebGL2): terrain is a
  heightmap mesh built from the 192×192 grid (8×8 chunks of 24 tiles, SurfaceTool mesh,
  tile-atlas UVs), drawn with a perspective Camera3D at 50° pitch, sun with dynamic
  shadows, sky-less dark environment.
- **Real elevation, levels 0–4**: hills are generated as blobs with crest level 4 and
  slope rings 1–3 (not a binary flag any more). Corner heights are averaged over the four
  surrounding cells → smooth slopes. Trench cells are recessed 0.17 tiles deep, bridges
  sit 0.05 above the water plane, water follows the basin.
- **Elevation matters in the sim**: ridges block line of sight when an intermediate cell
  is higher than both endpoints; vision is ×(1.25 + 0.05·(level−1)), sniper range is
  ×(1.20 + 0.05·(level−1)); movement ×0.9 on any hill cell.
- **Rendered 3D content**: vehicles as multi-box/mesh models (tank, IFV, truck, howitzer,
  MLRS, AA, recon + FPV quadrotors with rotors, hover altitude + sun shadow), buildings as
  kind-specific models (house with pitched roof/door/windows/chimney, HQ with radar dish,
  derrick, chimneys, wall-top team stripe), soldiers as billboard quads (one per man, own
  weapon texture, per-soldier visibility), forest as a MultiMesh of ~1450 low-poly pines.
- **Fog of war in 3D**: the terrain and trees are shaded by a spatial shader sampling a
  384×384 fog texture (visible / explored / unknown), updated from the per-team visibility
  grids. Overlays (selection rings, HP/fuel/ammo bars, drag box, tile ghosts, tracers,
  explosions, arcs, smoke) are projected from world px through Camera3D on a 2D CanvasLayer.
- **Dynamic terrain**: trench/rail/bridge changes mark cells dirty; only the affected
  24×24 chunk is rebuilt.

## Round 5+6 — command, bridges, mobility + visual overhaul

- **Camera**: Q/E yaw, Z/C pitch (35–64°), WASD/edge/middle-drag/pinch pan camera-relative.
  `GFX` button / `J` toggles sun shadows (fps on weak GPUs).
- **Pontoon bridges**: engineer job `pontoon` (P, 25 ammo, 3 s per water tile) — passable deck for
  120 s, tanks crawl at 0.5×, trucks 0.72×; expiry collapses and hurts whoever stands on it.
- **Bridge repair**: a collapsed span can be rebuilt with the normal `bridge` job.
- **Mobility classes**: `Data.MOBILITY` — wheel (truck, howitzer, MLRS, AA) loses 40 % in mud and
  25 % on hills vs tracked (tank, IFV); all ground vehicles refuse ≥2-level cliff steps.
- **Track hits**: AP ≥ 80 direct hits on tank/IFV have a 20 % chance to immobilize 30 s
  (`immobilized_t`); an idle engineer within 74 px repairs 3 s/s (plus 2.5 hp/s).
- **Garrison visible**: soldiers of a garrisoned squad are drawn on the building; engineers repair
  nearby vehicles automatically; soldiers steer around building corners with rotated fallbacks.
- **Terrain bake**: whole-map 384×384 blended ground texture (soft cell transitions, field furrows,
  road centre dashes by road axis, water ripple + shore lightening, town paving) + shader detail
  noise + faceted slope tint + rock faces on steep cells. **No more tile checkerboard.**
- **Overlay decals**: transparent 32-px atlas (`Art.overlay_atlas`): trench line (seamless rows,
  closed ends only at ends), rail with sleepers/steel, `rail_x` junction, bridge planks,
  bridge_v, pontoon floats — drawn as second mesh per chunk, fog-aware.
- **Trees**: proper pine mesh (extended trunk + 3 cone tiers with vertex colours).
- **More model detail**: road wheels on all vehicles, truck windshield, howitzer trails,
  tank hatch/stowage, HQ flag + antenna, depot crates, oil storage tank, factory door,
  station platform + signal, house chimney/door/window.
- **HUD**: new dark-slate palette with cyan accent lines, rounded shadowed buttons, `GFX` button,
  PONTON order button, brighter minimap, version v0.5.0.

## Round 7 — graphics polish (5 steps)

1. **Height readability**: 192² heightmap texture (`view3d._build_hmap`, R=elev/4, G=water flag) sampled
   in the terrain shader → contour lines at every elevation level (`fract(el)` band) + crest lighten.
2. **Water**: animated shimmer on water pixels (two `h21` waves driven by `TIME`), deeper water palette,
   shore foam/wet-sand via two diagonal hmap taps on land pixels next to water.
3. **Buildings & vehicles**: 3 roof variants + 2 wall tones per house (hash), factory sawtooth roof,
   bunker firing slits + sandbags, HQ window bands; tank muzzle brake, antenna, bustle rack; IFV antenna.
4. **Forest & rocks**: two pine tones (MultiMesh 0.85/1.12), undergrowth bushes on 42 % of forest cells,
   gray boulders on steep slopes (corner spread ≥ 0.38) and crest cells.
5. **Finish**: radial vignette overlay (Art.vignette_tex → first child of HUD `_root`), 12-px resource
   icons in the top bar (fuel/ammo/men/vp), damage smoke on units/buildings under 50 % HP every 0.4 s.
   Also: AI failed-build toast no longer shown to the player.

## Round 8 — match flow, onboarding, QoL, audio, CI

- **AI difficulty** (menu button `AI: Easy/Normal/Hard`, stored in `Data.AI_LEVEL`): production cap
  26/44/58, wave interval 58/32/20 s, staging 14/10/7 s, raid cooldown 80/52/34 s, plus an OPFOR
  **vanguard** probe spawned mid-map at game start (1 rifle / 1 rifle / 2 rifles + AT + tank), marked
  `vanguard` so the AI's wave logic never pulls it back. Waves prefer player-owned targets over neutral ones.
- **Onboarding objectives** (HUD checklist, `game.goal_v`): move a squad, dig 5 trenches, start a truck
  route, garrison a house, take a VP site, destroy an enemy unit — collapses to "ALL COMPLETE".
- **Control QoL**: Shift-queues orders (up to 8, `unit.order_q`, `game._queuing()`), double-click
  selects same-type squads on screen, right-click a damaged friendly vehicle with an engineer sends
  it to repair (move + hold), order-button tooltips, `SQUADS 1:6 · 2:3` group readout.
- **Audio**: procedural 6-s ambient/music loop (`audio.start_music()`, drone + slow root notes, seamless
  loop), `SND` mute button; "Under attack!" / "Unit lost" alerts, minimap alert pings (`game.pings`,
  also on minimap clicks).
- **Tech**: adaptive quality (auto-disables shadows when avg fps < 23 for 4 s), GitHub Actions CI
  running the headless selftest on every push (`.github/workflows/ci.yml`).

## Round 9 — ammo realism + light fog

- **Finite ammo everywhere (verified, was mostly in place)**: vehicles fire from a shared ammo pool
  (`cost` per shot, `_w_ready`), infantry carry per-soldier rounds + grenades, drones have battery.
- **Rearm only while stationary**: `_supply_tick` skips any ground unit whose path is active; infantry
  and vehicles top up from stocked buildings/trucks only when standing still (`u.rearm_t = 0.4` flag).
  Selection cards show a status line: ammo fraction (`12/24`), drone battery seconds (`52s`, orange <12 s),
  or `REARM` / `NO AMMO` / `NO FUEL`.
- **Warnings**: once-per-state toasts + floating text when a unit runs out of ammo / fuel; recon drone
  at <12 s battery announces and auto-returns to HQ (`_bat_warned`, order move to base), dies when empty.
- **Light fog instead of black map**: terrain/trees/overlay shaders shade unseen area to 0.46/0.42/0.46
  (explored 0.80, visible 1.0) with fog texture mipmaps (`textureLod(..., 1.7)`) for a soft vision
  boundary; minimap fog alpha 0.55 unexplored / 0.22 explored.
- **Enemy movement stays hidden**: units/soldiers still gated by `unit_visible_to` / `soldier_visible_to`
  (LOS, stealth, forest) — spotted only near your units, snipers or recon drones. Enemy FX now gated too:
  `_fx_vis(pos)` hides tracers, shell traces, muzzle smoke, explosions, shockwave shake, impacts, arcs
  and unit-death FX outside player vision (audio still positional).
- Tests I1/I2: stationary-only rearm, recon low-battery RTB + exhaustion. Suite: 163 asserts.

## Round 10 — combat feel, scenarios, tactics, maps, AI/perf (items 1–5)

**1. Combat feel**
- Suppression: suppressed shooters deal 55 % damage (`fire_bullet`), soldiers gain +35 % cooldown,
  `eff_speed()==0` above 1.1 (pinned); squad suppression bar (yellow → red) drawn above squads.
- Smoke grenades: new `game.smokes` clouds block `world.los` (radius 80 px, 14 s); infantry in cover
  (trench/garrison/forest) auto-pop smoke at their attacker when suppression > 1.2; `U` orders selected
  infantry to throw smoke forward (1 grenade each). Clouds rendered as layered translucent circles.
- Kill feed (top right, 6 s fade, green enemy losses / red own losses), white hit-marker rings on
  vehicle/shell hits (visible to player only).
- Buildings: burning stages (dark smoke < 55 % HP, orange flames < 30 %; vehicles flame < 25 %) and
  destroyed buildings leave a rubble ruin instead of vanishing.

**2. Scenarios & match setup + persistence**
- Menu option grid with map preview thumbnail: MODE (Skirmish / Mission: Crossing / Mission: Aldenhof /
  Mission: Last Stand), MAP (Valley / River / City), SEED (RANDOM or 4-digit), START resources
  (Low/Normal/High ×0.6/1.0/1.6), CAP (30/60/90), RES (100/80/65 % 3D render scale), plus AI tier.
- Missions: Crossing (river map, 2 bridges, win at 45 VP or HQ kill), Aldenhof (city map, OPFOR
  garrison of 4 squads in town centre, win by capturing every Aldenhof house), Last Stand (survive
  5:00 against Hard AI waves, 2 free bunkers + 2 engineers).
- Settings persist via `user://settings.cfg` (ConfigFile → IndexedDB on web): AI tier, map, seed,
  mode, start resources, cap, render scale, mute. Map/seed/mode changes regenerate the preview and
  trigger a clean scene reload on DEPLOY when the map differs (same map starts instantly).

**3. Tactical content**
- **Mortar Team** (Support tab): 81 mm indirect, range 760 / min 130, cheap, needs a spotter.
- **Anti-vehicle mines**: engineer job `mines` (M, 16 ammo, 1.4 s per tile; hidden from the enemy),
  enemy vehicles trigger them (`MINE_DMG 95 / AP 75 / blast 28`, stops the column), own vehicles
  pass safely, `demine` (N) clears a line; own mines drawn as overlay decals.
- **Tank AP/HE shells**: `V` toggles selected tanks — HE swaps the main gun to AP 22, +42 blast,
  +15 % dmg (anti-infantry/structures); selection card shows `24/24 HE`/`AP`.
- **Artillery aim preview**: selecting howitzer/MLRS/mortar draws the target burst circle at the
  cursor (hidden inside minimum range).

**4. Maps & selection**
- `world.generate(map_id, seed)`: Valley (original, SEED 2027 default), River (river twice as wide,
  southern crossing washed out → only two bridges → pontoon country), City (bigger Aldenhof with
  34 houses, fewer forests), plus arbitrary seeds. Live preview + persisted choice.

**5. AI tuning, balance matrix, performance**
- AI: garrisons forward houses (`_do_garrison`, up to 3 squads), counter-battery fire on player
  artillery (`game.last_arty_time/_pos` recorded in `fire_arty`, AI howitzers/MLRS answer within 20 s).
- `tests/soak_matrix.gd -- <min>`: runs Easy/Normal/Hard × Valley plus River, City, Last Stand and
  prints a one-line balance row each (state, winner, kills/lost, units, VP, first kill, ms/tick).
- Performance: soldiers batched into 10 MultiMeshes (team × weapon class, cap 256 each) instead of
  one MeshInstance per man; RES render-scale option; fog texture updates use an explicit mipmapped
  Image (fixes a v0.6/0.7-era `Image.create_from_data` mipmap-size error that froze the vision
  gradient).
- Tests: 184 asserts (J1–J5: mortar, mines/demine, AP/HE, smoke LOS block + dissipation + smoke
  order, kill feed, mission win conditions, unit cap).

## Round 11 — close the open gaps (AI bridging/mines/AA, pacing, persistence proof)

- **AI pontoon bridging** (`ai._do_pontoon`, runs before `_do_bridges`): when no intact bridge and no own
  pontoon exists, picks the bridge site nearest to its front and orders an idle engineer to lay pontoon
  cells across the contiguous water row; stops once a crossing exists again.
- **AI mine laying** (`ai._find_mine_cells` + `_do_mines`, after 72 s, every 44 s): an idle engineer lays
  up to 3 AT mines near the OPFOR front (roads preferred). Enemy mines stay hidden from the player's
  overlay (own mines only) — demine them blind or route around.
- **AA priority**: `unit._acquire` scores air targets −500 for `kind == "aa"`; AI builds AA after 110 s
  or immediately when the player fields 2+ air units (recon/FPV), up to 2 AA trucks.
- **Pacing**: vanguard spawn fractions moved closer to NATO (0.45 / 0.58 / 0.62 of the HQ line) so first
  contact arrives earlier on all tiers.
- **Persistence proof**: settings (AI, map, seed, mode, start resources, cap, RES, mute) round-trip
  through `user://settings.cfg`; selftest K4 covers save→reset→load (debug flag `_persist_test` bypasses
  the headless guard), and `tools/webtest_persist.py` drives the live web build: clicks RES + AI via
  `__tl.opt_pos` button centres, reloads the page, and checks the choices survived (IndexedDB).
  `__tl` now also exposes `settings` and `opt_pos` (menu button centres) — `webtest.py` uses
  `opt_pos.deploy` for an exact DEPLOY click instead of guessing rows.
- **Tests**: K1 pontoon order/build/one-crossing-only, K2 AI mine cells + laid mine, K3 AA locks air
  target and damages it, K4 settings round-trip. Suite: 198 asserts.

## Round 12 — mine detection & AI clearing, VP lead scoring, Hard tuning, persistence proof

- **Mine detection**: `Data.mine_detect(kind, role)` — engineer 78 px, air 66, infantry 48, vehicles 36.
  `game._update_mine_detection()` runs every 0.25 s and sets per-team bits in `world.mines_seen`;
  spotted enemy mines draw as red `mine_e` decals (Art.OVL 13) and become deminable
  (`work_cell_ok("demine", c, team)` checks `world.mine_known`). Spotting fires a toast. AI clears
  spotted player mines (`ai._do_demine`, engineer, up to 4 cells, 16 s cooldown, near front/HQ).
- **VP rule rework**: the side holding MORE objectives scores 1 VP/s (2 VP/s above 75 %), ties score
  nothing (old rule needed >50 % and produced 0:0 stalemates). HUD shows `GROUND a:b`.
  Matrix 2 min (idle): Easy 0:70, Normal 0:70, Hard 0:75 — an idle player now loses on map control
  around 2:20; River mission hits its 45 VP cap.
- **Hard & AI**: contested capture (defenders incl. defending vehicles inside the radius block it),
  HQ guard rifle inside the capture radius for both sides, HQ capture 18→24 s (kills the 67 s
  HQ-flip defeat); Hard starts reinforced (+1 tank, +1 IFV), veteran bonus +22 % damage dealt /
  −18 % taken, aggressive wave/raid timings kept; fixed raid target bug (`b.team != team` picked
  OWN buildings, so raiders orbited their own HQ); organic howitzer/MLRS now repositions into firing
  range of the wave objective when out of range. Idle Hard: first kill 26 s, 2 lost / 3 kills at
  2 min, no early flip.
- **Job pathing**: `unit._work_point` for solid targets (water/structures) picks the nearest walkable
  tile on the unit's own side — before, `nearest_free_point` could choose the far bank and engineers
  stood at the shore forever (also affected player pontoon orders).
- **Persistence E2E** (`tools/webtest_persist.py`): RES+AI change → reload → kept; MAP change →
  second reload → kept; reselect MAP → DEPLOY reloads the scene onto the new map and starts.
- **Tests**: 212 asserts (K1–K4, L1/L2 mine spotting + AI demine, M1 VP lead; start count updated
  for HQ guard squads). Version 0.8.0.

## v0.8.1 hotfix — fairness & controls (no more hidden 2:30 losses)

- **VP rule:** reverted the Round-12 "leader scores" rule (it let an expanding AI win 0:97 at 02:27 with
  zero player contact). Scoring needs a clear majority again: >50 % of all objectives → 1 VP/s,
  >75 % → 2 VP/s. Winning 4:0 scores nothing.
- **Artillery move bug:** plain right-click/tap now ALWAYS moves every unit (incl. howitzer/MLRS).
  Fire missions go through Attack mode: press `A` (or the Attack button), then click the target area.
  FPV drones likewise only dive in Attack mode. Menu tip + HUD hint updated.
- **Scattered trench blocks on the map:** the AI engineer's fallback dug endless random single trench
  tiles around its depot; removed. (Proper connected trench lines: roadmap Phase 2.)
- Tests: 215/215 (M0 artillery order semantics, M1 majority VP scoring). Version 0.8.1.
- Roadmap for the full gameplay overhaul: `.hermes/plans/2026-12-25_153130-trenchline-gameplay-overhaul.md`.

## v0.9.0 — Gameplay overhaul: zones, bigger map, touch controls, camera rotation, combat fixes

### Map & world (256×256, density, no artefacts)
- **Map enlarged 192→256 tiles** (8192 px, 65k cells); layout scaled and densified: 3 towns
  (ALDENHOF / STEINBACH / NEUDORF), ~90–117 buildings, 12 oil derricks, 6 factories, 6 stations,
  10 bunkers, 74–92 forest blobs, 84 fields, 16 hills. `tests/mapcheck.gd` (150 checks): all zones
  reachable by infantry + vehicles, rail never on high ground, no isolated trench blocks,
  content-within-6-tiles coverage ≥ 55 %.
- **Rail fixed**: dedicated corridors are flattened and cleared before painting; L-bends use new
  rail corner tiles (`rail_lu/ru/ld/rd`) instead of 90° crossings; pre-laid rail starts at the HQ
  edge into the forward station. UI overlays: 4 corner tiles for rail and trenches
  (`trench_lu/ru/ld/rd`, connected pre-built trench lines guarding town approaches).
- **No more scattered "tetris" trench blocks** (AI single-tile fallback was removed in 0.8.1; town
  defence lines are proper contiguous runs ≥ 5 tiles).

### Zones instead of 20 hidden objectives
- Every map has **named zones** (3 bridges + 3 towns on Valley/River; River loses the washed-out
  south bridge → 5 zones). HUD top-left card: **current tutorial objective** (6 guided steps:
  select → move → capture a zone → build a tank → call artillery → destroy an enemy unit), then
  the mission line; below it a **zone strip** with owner colour, capture progress bar and gold key
  outline. Minimap draws zone rings (ownership + progress), 3D view places a **flag pole per zone**
  (grey = neutral, green = NATO, red = OPFOR).
- **Capture**: infantry inside the ring for `4 s` (4.0), uncontested (enemy units block); vehicles
  alone cannot capture. Capture = **+3 VP** one-off and toast/ping.
- **Scoring**: each held zone pays out — regular **+0.12 VP/s**, key zones (CENTER BRIDGE,
  ALDENHOF) **+0.2 VP/s**; first side at 100 VP (or enemy HQ destroyed/captured) wins. HUD warning
  banner when OPFOR leads on zones: "OPFOR HOLDS n ZONES — capture zones to stop their score!".
- **End screen explains the result** (`game.end_reason`): "OPFOR reached 100 victory points by
  holding zones", "Our HQ was destroyed", "HQ captured by …", "ALDENHOF secured", "Held out for 5:00".
- **First launch defaults to Easy** (settings default `ai=0` when no settings file exists).

### AI pacing
- Expansion is now **zone-aware and throttled**: Easy waits 90 s, max 1 zone until 200 s; Normal
  60 s; Hard 30 s; enemy-held zones are ignored until 240/150/90 s. Easy's vanguard only secures
  the nearest zone — no early rush at the base. Wave timings: first wave 105/58/26 s, interval
  75/45/26 s. Waves pick the nearest unowned zone (enemy-held & key zones weighted up) and bring
  organic artillery into firing range as before.

### v0.9.4 — touch camera rework (feedback), combat TTK, measured idle KPI

### Touch camera: no more twist-vs-pan ambiguity
- **Two-finger gestures are pan + pinch only** — rotation was removed from the gesture. The old
  twist-vs-pan distinction was uncontrollable on a real iPad (and its yaw sign was inverted).
  `game._unhandled_input` ScreenDrag now only pans (centroid delta) and zooms (distance ratio).
- **Rotation = `<` `>` buttons above the minimap (or Q/E keys)**: `<` = `rotate_camera(-45°)`
  turns the view left/counter-clockwise, `>` = `+45°` right; previous mapping was swapped.
- `selftest P1` (6 asserts): two-finger drags change zoom but **never** yaw; `-45°` gives negative
  yaw; `+45°` returns; suite **226/226**. `webtest_ipad.py` final live run: OVERALL PASS —
  `ROTATE-LEFT PASS yaw 0.00 -> -0.79 (must go negative)`, `ROTATE-RIGHT PASS -0.79 -> 0.00`,
  `PLAY PASS units=17`, `SELECT sel=8`, `ATTACK-MODE PASS mode=attack_move`, JS_ERRORS [].

### Combat TTK (duel targets met)
- Root cause of slow/dumb fights: `unit.weapons` is empty for squads, so `_reach_against` returned
  0 and attack-moving infantry ran **into melee** and milled around. Squads now close to an
  effective distance: min comp weapon range × 0.65 (sniper/at: max × 0.8).
- Soldier HP 70→56, Rifle dmg 6→7, SAW 4.6→5.2, bullet falloff `1.45 − dist/range` floor 0.55.
- `tests/duel_matrix.gd`: **rifle vs rifle 13.0 s** (target 10–14, was 33.4 s); tank vs rifle 2.0 s
  (was a 60 s draw); AT vs tank 8.2 s; tank vs tank 11.5 s; IFV vs rifle 4.0 s — 5/5 resolved.
- `CHUNK 64` (16 terrain chunks instead of 36): boot 13.5 s (was 14.1), draws 262 (density stays
  the cost — Pi software GL steady 6.8 fps as before; real iPad fps unmeasured here).

### Measured idle-player KPI (AFK, Valley, until defeat — `tests/probe_idle.gd -- <lvl> <max_s>`)
- **Easy 6:24** (was 5:18 before v0.9.3: Easy vanguard had been grabbing the *key* town Aldenhof
  for free — now it secures a non-key zone; first wave 150 s, interval 100 s, expand grace 120 s,
  cap 1 zone until 240 s).
- **Normal 6:06** (wave size capped at 10).
- **Hard 3:52** (new: Hard peels one extra rifle squad to seize the neutral CENTER BRIDGE key zone
  at ~35 s; wave size capped at 14). Ordering now Easy > Normal > Hard, all above the ≥6/4/2 min
  targets.
- `soak_matrix` / earlier 2-min baseline: no early VP blowouts.

## v2.0.0-alpha1 — "Giant Front" foundation (Wave 0)

**Default map is now `giant` (512×384 tiles, 16384×12288 px — 3× the old 256² area).** Classic
valley/river/city remain selectable in the menu (cycle MAP); missions keep their maps.
- `scripts/mapdefs.gd`: per-map presets (`w`, `h`, counts for fields/mud/forest/hills/oil/factory/
  station/bunker/refinery/airfield, checkpoint slot count). `Data.MAPW/MAPH/MAP_PX` are runtime vars
  now (`Data.set_map(id)`, `Data.map_px()`, `Data.map_center()`); world generator uses normalized
  design space (`_sx/_sy` per axis, `_sc` for radii) + area-scaled feature counts.
- Giant map content (seeds 0 & 7): 273 buildings — 36 oil derricks, **4 refineries** (fuel income 5/s,
  bombardable), 18 ammo plants, 18 rail stations, 30 bunkers, **3 airfields**, 162 town houses in
  3 towns (large ALDENHOF radius 37 tiles, 72/45/45 houses). **10 zones** (3 bridge + 3 town +
  4 refinery zones), **24 checkpoint slots** along the NATO–OPFOR axis, 9 trench lines, 295 rail
  tiles (none on high ground). Elevation hills cover ~22k tiles (~11 %).
- Rendering/scale: shader UV uniforms `map_size` (no `/256`), rectangular ground bake/hmap,
  aspect-correct minimap projection + jump, camera limits per axis, `front_point` now uses the real
  map centre (was a stale 192-space vector). Fog texture rebuilt from byte buffers with mipmaps
  (no per-pixel set_pixel/resize); chunks stream lazily around the camera; enemy/neutral building
  meshes are only created once explored. Headless giant boot **7.85 s** (was ~14 s before lazy
  chunks/buildings); old maps byte-for-byte identical layout (mapcheck 150/150 unchanged).
- Module host contract: `scripts/event_bus.gd` + `game.bus`, `game.register_mod(name, mod)` with
  `setup(game)`/`tick(dt)` modules ticked from `sim_step`; frozen contract doc in the skill
  (`references/giant-front.md`). Wave 1+ modules (economy/tech/comms/intel/links/People…) plug in here.
- Tests: `tests/run_all.sh` runs everything; `selftest` 226, `test_mapdefs` 15, `test_bus` 7,
  `mapcheck` 150, **`mapcheck_giant` 120** (zones ≥8, refineries ≥4, airfields ≥2, 24 checkpoints,
  towns/houses, elevation/water, rail flat, trench components, coverage 81 %, HQ paths), duel 5/5.
  (AI pontoon now builds from the engineer's own bank; pontoon test window 22 s.)
- Version strings unified to `2.0.0-alpha1` (`v`, HUD, project). `__tl` now also exposes `map/mw/mh`.
- **alpha2**: vegetation density per area (giant trees/bushes/rocks ×0.33 → 273k prims instead of ~740k).
  Live browser verification on giant: BOOT **17.2 s** (≤25 target), steady **11 fps** (baseline 256 map
  was 6.8; early T+1.7 sample 3.9–4.4 due to lazy-chunk build hitches — smoothing pending), draws 263
  (≤280), JS_ERRORS []. `webtest_persist.py`: OVERALL PASS (default map **giant** → reload keeps
  RES/AI, MAP click giant→valley persists, 2nd click valley→river deploys into river with units=17).
  `webtest_ipad.py`: OVERALL PASS at 1024×768 on giant (play/select/rotate/attack). Vision check of
  02_play.png: terrain readable, 10-zone strip fits, minimap 4:3 with round zone rings, no tofu/overlaps.
- Wave 0 remaining (P0.3 deeper perf): building MultiMesh batching, shadows default / auto-gfx tuning,
  chunk-hitch smoothing, sim LOD. Contracts/status: skill `trenchline-rts` → `references/giant-front.md`.

## v2.0.0-alpha5 — Wave 1 core: economy 2.0, cash/research, Tech Lab & tech tree, upgrades

- **Pools generalized** (`Data.POOL_KEYS`): `fuel, ammo, men, cash, research, food`. `pool_ok/pool_pay/cost_text`
  iterate arbitrary cost keys. New income (additive; old fuel/ammo/men rates unchanged): HQ +0.8 cash/s,
  oil +0.35, ammo plant +0.25, house +0.22, station +0.3, refinery +0.4; start cash 550, food 450.
- **Tech Lab** (3×3, 600 hp, 22 s, cost 80F/40M/220C; engineer order via order-bar `Lab` or key `L`;
  income **+1.6 research/s**). 10 techs (`scripts/content/techs.gd`): Field Logistics (+10 % income) →
  Composite Armour (veh −12 % dmg) → APFSDS (+15 % dmg vs veh); Drone Datalink (+25 % drone vision) →
  Signal Jamming → Fibre-Optic Drones → Fibre Interception; Field Agents → Sabotage Cells /
  Counter-Intelligence. Research queue (`scripts/tech.gd`, module `tech`): prereq + cost up front,
  timed progress. EW/agency techs are researchable flags now; active systems in Waves 3/5.
- **Upgrades** (cash, one-time, `scripts/content/upgrades.gd`): Reactive Armour Kit $300 (veh −10 % dmg),
  Ammo Industry Refit $220 (+5 % income), Drone Battery Pack $180 (+15 % drone vision), Gunner Optics
  $260 (+5 % dmg vs veh, needs Composite Armour). Stack with techs via `tech.mod(team, key)`.
- Wired effects: vehicle `take_damage` ×(1 − veh_armor); `fire_bullet` vs veh/arty ×(1 + dmg_veh);
  `vision_px` air ×(1 + drone_vision); `_supply_tick` income ×(1 + income_all).
- **UI:** top bar adds `$ cash` and `RES research` (+income) and is compacted (title 15, gap 5, PAUSE 58,
  TECH 50) to fit 1280; **TECH panel** (TECH button or `Y`; ESC/Y closes; overlay on top; click a row to
  research/buy; live status). Order bar shows `Lab` for engineers. `__tl` now exposes cash/research/tech_open.
- **AI:** builds Tech Lab after depot, researches logistics→drone_range→armor_plates→apfsds→…, buys upgrades
  when cash > 260.
- Tests: **`tests/test_tech.gd` 42 asserts** (pools generic, research gate/cost/progress, prereqs,
  stacking, tank damage −22 % applied, drone vision +25 %, techlab income, AI research). `tests/run_all.sh`
  = 7 suites: selftest 226, mapdefs 15, bus 7, **tech 42**, mapcheck 150, mapcheck_giant 120, duel 5/5.
- Live browser alpha5: BOOT 19.7 s, steady 10 fps, draws 269, JS_ERRORS []; TECH token click opens panel
  (`TECH PANEL open: True`); vision check: panel on top (no HUD overlap), right status column inside
  border; 3 long descriptions still truncated in live build (shortened in source for next deploy).
  Still open: Wave 1 automation policy engine (auto/ask/off), food consumption; P0.3 perf leftovers
  (building batching, shadows/auto-gfx, chunk hitch smoothing, sim LOD). Next: Wave 2 destruction/terrain.

## v2.0.0-alpha8 — Wave 2: destruction, terrain, fire, climate, dense forest

- **Dense forest** (`Data.G_FOREST_DENSE = 7`, 18 patches on Giant): impassable for vehicles
  (`cell_blocks`, `astar_veh`), walkable for infantry (speed ×0.38, cover 0.58), blocks LOS like
  forest. `G_TILE`/bake/minimap palettes extended for id 7; trees/bushes denser.
- **Fire** (`scripts/terrain.gd`, module `terrain`, registered after `tech`): `ignite(pos, radius)`
  lights dense/forest/field/grass; burns 42/30/16/14 s per cell; spread every 2.5 s with wind +x
  (0.34/0.12 on x, 0.16/0.20 on y, ×1.3 hot / ×0.75 cold, max 1200 burning cells); burned dense/forest
  becomes **mud → passable**, cell queued for tree clearing, `_sync_cell` clears astar_veh; burning
  cells damage vehicles (armour floor 0.25×) and soldiers; `explode()` radius ≥34 ignites forest ring,
  radius ≥50 makes a crater (tested 49 asserts).
- **Craters** (`apply_crater(pos, r)`, r clamped 16–44 px): ground→mud, destroys trenches, elev −1,
  crater layer + `crater_marks`, clears forest, extinguishes fire there.
- **Climate** bands on maps ≥300 tall: north <30 % cold (fuel ×1.2 measured on truck), south >72 %
  hot (fire spread ×1.3), middle temperate; classic 256 maps stay temperate.
- **Building states** (`building.gd`): `state` intact/damaged(<60 % hp)/ruined; damaged income ×0.6 in
  `_supply_tick`, ruined = 0 and removed (measured refinery intact → damaged → destroyed cash gains).
- **Light forest concealment**: vehicles in light forest seen only within `max(130, observer.vision × 0.5)`
  (`game.forest_see_radius`) — visibility distance halved vs open ground (tested 0.7× vision hidden,
  0.35× seen, open control seen). Dense forest conceals infantry with the old 130 px rule.
- **Gas plumbing**: `scripts/content/gas.gd` (chlorine/nerve, banned, crime weights) +
  `terrain.deploy_gas(pos, kind, team)`, cloud damage to infantry, `gas_used` recorded for P18 ROE.
- **Visuals** (`view3d.gd`): burn/crater scars as dark flat decals (1.06 overlap, random rotation),
  burning cells as additive crossed billboard flame clusters (hash variant/height), burning cells
  emit orange + dark smoke puffs; trees hidden when burned/cratered (`_vege_lookup` packed ids);
  QA hook (`?qa=1` + `window.__tl_cmd='fx'`) drops fire+crater at a central dense patch, auto-closes
  tech panel, moves camera — used by `TL_FX=1 tools/webtest.py` (`05_fire.png`, `06_fire_later.png`).
- **Bug fixed during deploy**: first alpha8 export had a parse error in `view3d.gd` (bad closing
  parens in scar transform) — caught immediately, fixed, re-exported (`c5af828e…`). Always gate
  deploy on `--check-only` / `RESULT` grep, not on exit code (Godot exits 0 on script errors).
- **Tests (`tests/run_all.sh`, 8 suites):** selftest 226, mapdefs 15, bus 7, tech 42, **terrain 49**,
  mapcheck 150, mapcheck_giant 120, duel 5/5 — all green. `selftest.clear_units()` clears transient
  fire/gas so earlier test blasts don't burn later repair tests.
- **Live (alpha8, pck `c5af828e…`):** BOOT 17.7 s, steady 11 fps, draws 269, prims 279k, JS_ERRORS [];
  FX run: fires 51 → 60 after 5 s (spread), scars 3, fps 8 with active blaze (first sample dipped to 2
  during camera jump/lazy chunks), JS []. Vision: flames read as glowing vertical fire around trees,
  3 dark scorch decals visible south-east; minor polish notes: flame quad edges blocky, crater decals
  are unmasked squares (FX polish in Wave 9/P25).
- **Still open:** Wave 1 automation policy engine (auto/ask/off), food consumption; P0.3 perf leftovers
  (building batching, shadows default, chunk hitch smoothing, sim LOD); active-fire fps dip when
  camera jumps (chunk streaming). Next: **Wave 3** comms/EW, Intel store, links/automation, tactic manager.

## v2.0.0-alpha10 — Wave 3: comms/EW, IntelStore, links/automation, Tactical Manager

- **Comms/EW** (`scripts/comms.gd`, `content/ew.gd`, module `comms`): radio nodes = HQ (2400 px),
  depot 1000, techlab 1100, station 1300, units (air 1100 / inf 1000 / veh+arty 1200 / truck 950);
  BFS net paths with per-edge jam checks; **jammer** unit (new, Support tab, 720 px bubble, needs
  `signal_jam` tech, cost 70F+1M+$260, model with mast) blocks all radio edges through its bubble;
  **DF**: jammed team gets a jittered jammer contact (conf 0.4 → 0.8 over ~6 s) + `jam_detected`
  event + toast; killing the jammer emits `jam_ended` and restores the net. **Fibre** links ignore
  normal jamming; enemy `fiber_jam` tech + jammer cuts fibre links.
- **IntelStore** (`scripts/intel.gd`, module `intel`): scans visible enemies at 2 Hz via
  `unit_visible_to`; contacts are **plain data only** (`id/kind/pos/t/conf/est/src`, TTL 12 s, no
  enemy object refs); `strength_label` returns weak/equal/strong only at conf ≥ 0.6 else
  "unconfirmed"; DF contacts from comms (`src: sigint`); alerts (`attack_detected`, `jam_detected`)
  with 9 s cooldown; `tac_contacts(team)` is the only enemy source for UI.
- **Links** (`scripts/links.gd`, module `links`): `spot_for` link → when spotter has an intel contact
  in artillery range & comms link ok, issues a real `order_attack_ground` mission (throttled by
  cooldown; auto `fiber` for drones with Fibre-Optic tech); jammer blocks the link & stops the
  link-issued mission; route links drive manual waypoint patrols; `auto_links` creates spotter→arty
  links for recon drones, `auto_drone_route` creates 3-zone patrol routes; **counter-battery**:
  `_update_arty` calls `links.on_arty_impact(target_team, aim, shell.from)` → own howitzer fires
  back at the enemy origin (8 s cooldown, range check).
- **Automation** (`scripts/automation.gd`): per-team policy `auto | ask | off` for `auto_spot_fire`,
  `auto_counter_battery`, `auto_drone_route`, `auto_links`, `auto_reinforce` (default auto except
  reinforce off); `ask` queues a pending decision and never blocks the sim; cycle in the TAC panel.
- **Tactical Manager** (`scripts/tacview.gd`, HUD `tac_panel`, **Tab**; ESC closes): fullscreen map
  (minimap bitmap + zone circles/labels, own units, own links/routes/coverage rings, IntelStore
  contacts solid ≥60 % / dashed DF with conf %, alert rings), tabs SITUATION / LINKS / RULES /
  LOGISTICS / CITIES (RULES rows click to cycle policy auto→ask→off), right-hand ALERTS + LEGEND,
  footer disclaimer; click map = jump camera. Help line now says `TAB tactics`.
- **Hooks**: `game.queue_build` refuses units requiring an unresearched tech (`jammer` → Signal
  Jamming); `_update_arty` impact → counter-battery; `__tl` adds `tac_open`, `contacts`, `alerts`,
  `links`, `auto_fires`, `jam_events`; QA `?qa=1` commands `tac`, `spot`, `ew` for browser demos.
- **Bug fixed during deploy**: alpha9 shipped the Tactical Manager with `world.map_px()` (method is
  on `Data`) — `_draw` aborted after the map bitmap, so markers/alerts were missing. Fixed in
  alpha10 (`Data.map_px()`), opaque backdrop, plus `draw_done` guard asserted in test_intel.
- **Tests (11 suites, all green):** selftest 226, mapdefs 15, bus 7, tech 42, terrain 49,
  **comms 22**, **intel 31** (incl. TAC _draw completes), **links 22**, mapcheck 150,
  mapcheck_giant 120, duel 5/5 → **686 checks**.
- **Live (alpha10, pck `00266a62…`):** BOOT 17.7 s, steady 12 fps, draws 269, JS_ERRORS [];
  `TL_W3=1 webtest.py`: TAC open True (contacts 8, alerts 3) → **SPOT links 4, auto_fires 3,
  kills0 1** (artillery auto-fired and destroyed an enemy in the real browser) → **EW jam_events 1**,
  contacts 10, alerts 4; vision: TAC map shows zone circles, own dots, red contacts with
  `INF · weak 90%`, ALERTS/LEGEND panel rendered; polish notes: clustered contact labels overlap,
  long zone names truncate, duplicate alert lines show "-0s", faint HUD bleed-through.
- **Still open:** Wave 1 food consumption; P0.3 perf leftovers (building batching, shadows default,
  chunk hitch smoothing, sim LOD); AI EW/jammer use is minimal (tech-gated AI research only ships
  jammer once researched); TAC polish (cluster labels, alert dedupe) → Wave 9. Next: **Wave 4**
  people/injuries, deep logistics, medical/training.

## v2.0.0-alpha11 — Wave 4: people/injuries, field medics, deep logistics, training

- **Real soldier model** (`scripts/people.gd`, `content/injuries.gd`, module `people`): every soldier now
  has `morale, fear, stamina, satiety, xp, injuries[], bleeding, carried_kg` (contract 4.3). Hits can
  wound instead of just subtracting hp: bullet → bleed 35 % / concussion 15 % / fracture 10 %; blast →
  concussion/burn/fracture; fire/gas apply burn/gas injuries. **8 injury types** with modifiers:
  bleed (hp drain 1.4/s ×sev), fracture (speed ×0.55), concussion (aim ×0.6, ROF ×0.85), burn (hp drain +
  fear), gas (hp drain, aim ×0.5, vision ×0.5), shock, frostbite, amputation (permanent speed ×0.65).
  Bleeding ticks hp and kills untreated soldiers. Fear rises from suppression, blasts (`explode` radius
  ≥70 → `people.on_blast`) and squad deaths (+0.35 each); **fear > 1.2 sends the squad to cover**
  (`_retreat_squad` sets `order_move` to nearest cover cell, 6 s cooldown). Stamina drains while moving,
  recovers when stationary; satiety drains over ~8 min, hunger (<0.15) costs morale/stamina.
- **Field Medic Team** (new unit, Infantry tab; 3 soldiers with SMG-class weapons, white-cross icon):
  every 0.25 s treats friendly wounded within ~150 px — stops bleeding, removes bleed injury, +3.2 hp/s.
  **Field Hospital `aidpost`** (engineer key **O**, 2×2, 520 hp, 50F/20M/140C): stationary squads within
  175 px stop bleeding, heal +6 hp/s, rest stamina/fear, and non-permanent injuries heal over their
  `heal_time` (fracture 34 s, etc.); permanent amputation stays. **Training Camp `training`** (key **F**,
  40F/20M/10M/150C): newly spawned infantry squads start with +1 XP (XP level gives +5 % aim/ROF via
  `people.xp_mult` in soldier aim time & cooldown). Houses now also produce **+0.18 food/s**; soldiers
  eat from the team food pool near own buildings (`satiety` +0.11/s, pool −0.08/s).
- **Deep logistics** (`scripts/logistics.gd`, rule `auto_logistics`): detects demand (unit ammo <55 %,
  fuel <45 %, squad satiety <45 %), picks the nearest own depot within 1800 px, and (policy **auto**)
  assigns an idle truck (`route_target`) which then loads at HQ/stock source and delivers to the depot
  (existing truck shuttle logic). Policy **ask** queues a decision without moving trucks; default is
  **ask** so existing manual truck behaviour is never overridden silently. Switch in Tactical Manager →
  RULES (now 6 rules incl. auto_logistics).
- **HUD squad detail**: selecting a single infantry squad shows `SQUAD DETAIL · Eff X%`, `XP / Fear /
  Satiety / Stamina` and a two-column roster `R# hp STATUS` (OK/BLEED/FRAC/CONC/BURN/GAS/SHOCK/FROST/
  AMPUT/FEAR/PANIC/HUNGRY/HUNGER/TIRED) next to the unit card. Help line now lists `O aidpost · F training`.
- **Visuals**: aidpost (white building with red cross) and training camp models in view3d; medic sprite
  gets a white cross armband.
- **Tests (13 suites, 730 checks):** selftest 226, mapdefs 15, bus 7, tech 42, terrain 49, comms 22,
  intel 31, links 22, **people 29**, **logistics 12**, mapcheck 150, mapcheck_giant 120, duel 5/5.
- **Live (alpha11, pck `85203703…`):** BOOT 19.9 s, steady 8 fps, draws 269, JS_ERRORS [];
  W4 QA shot: SQUAD DETAIL panel rendered without overlap (e.g. `Eff 93% · XP 1 · Fear 0.4 · Satiety
  43 % · Stamina 74 %`, `R1 31 FRAC`, R2–R5 56 OK), medic had already stopped R1's bleed; JS [].
  Perf note: steady fps dipped 12 → 8 (proc_ms ~300 vs 266) after adding the population scan — still
  above the 6.5 gate but P0.3 sim-LOD leftovers matter more now.
- **Still open:** German "Field Hospital/Lazarett" has no squad reassignment/rotation UI yet, no
  replacement convoy/squad replenish order, no amputation/invalid → men-pool return, frostbite only via
  injury data (no automatic cold roll yet), AI doesn't build aidpost/training/training logic, P0.3 perf
  leftovers, food/age long-term balance. Next: **Wave 5** civilians/siege + ROE, Geheimdienst/agents,
  infrastructure/surrender/POW camps.

## v2.0.0-alpha12 — Wave 5: siege & ROE, intelligence agency, infrastructure, surrender/POW camps

- **Cities, siege & ROE decisions** (`scripts/civilians.gd`, `content/roes.gd`, module `civilians`): every
  town is a city state (`attitude[2]`, `supplies`, `owner`, `siege`, `civ_loss`, `partisan`, `pop`).
  A siege starts when 3+ ground units stand inside a neutral city and no defenders remain (or via the
  `siege` QA command). A **decision event card** opens with six options, all with **estimated** civilian
  risk labels only: **Evacuation Corridor** (attitude +0.15, pop ×0.7, 110 s), **Precision Strikes**
  (130 s, minimal losses), **Blockade** (supplies −0.015/s; below 0.1 for 35 s forces capitulation;
  hunger beyond 60 s adds losses), **Area Bombardment** (+0.35 civ_loss, pop ×0.65, attitude −0.4,
  reputation −0.2, damages up to 12 city houses, **war crime**), **Prohibited Weapons** (+0.65 civ_loss,
  pop ×0.4, attitude −0.8, reputation −0.6, **condemned**, deploys chlorine/nerve gas clouds,
  **war crime**), **Wait**. War crimes are recorded in `civilians.war_crimes`. Capitulated cities get
  an owner; occupying a hostile city spawns **partisan** attacks (steal 15 fuel + 15 ammo every ≥20 s once
  attitude < −0.4). Friendly cities (attitude > 0.2) give periodic `civ_report` intel contacts on hidden
  enemy troops within 1200 px. Captured cities need a **water works** within 1500 px, else attitude
  drains (−0.02/s) instead of recovering (+0.002/s).
- **Event card overlay** (`scripts/eventcards.gd`): full-screen decision cards auto-show for team 0 while
  cards are pending: siege ROE, enemy agent captured (interrogate / exchange / release), enemy squad
  surrender offer (accept / reject). Crime options carry an explicit red **WAR CRIME WARNING**.
- **Intelligence Agency** (`scripts/agents.gd`, `content/agency.gd`, menu **I** in `agencyview.gd`):
  recruit field agents (requires **Field Agents** tech, $120, limit 4, covers civil/worker/refugee).
  Missions: **Reconnaissance** (20 s: every 5 s reports enemy units within 650 px and tech status to
  IntelStore; plain data only), **Sabotage** (18 s, success = 0.80 +0.06·XP −0.5·enemy security, +0.1
  with Double Agents): depot/factory/refinery take 70 % damage and lose 120 ammo + 60 fuel; airfield
  grounded 45 s (meta, air ops later); power/substation/comms/water take 75 % damage; jammer unit
  disabled 30 s; vehicles damaged and immobilized 20 s; **Propaganda** (+0.2 own / −0.1 enemy attitude),
  **Tech Theft** (+40 research + report), **Counter-Intelligence** (+0.25 security 60 s).
  Detection chance = 0.05 + 0.04 per nearby enemy unit (≤4) + 0.30·enemy security − 0.04·XP (cover
  modifiers); accumulated detection exposes the agent to IntelStore; enemy units within 150 px capture.
  Captured agent card options: interrogate (agent spent, +intel report), exchange (+$40, agent returns),
  release (+reputation). The agency menu lists only own agents/missions and never exposes enemy objects
  or hidden positions.
- **Infrastructure** (`scripts/infra.gd`, new buildings, engineer keys in brackets): **Power Plant** (3×3,
  gen 12, `[`), **Substation** (2×2, `]`), **Comms Tower** (2×2, radio relay 1400 px, `;`),
  **Water Works** (3×3, `'`), **POW Camp** (4×3, cap 24, `\`). Teams that never built infrastructure
  stay on legacy direct power with no penalty. Once on the grid: gen = 12/plant + 6 HQ backup;
  load = 0.5/building + 0.35/unit; blackout = 1 − gen/load — above 50 % unserved → **production −30 %**
  and **all radio ranges ×0.5** (units, HQ, depots, labs, stations, comms towers), with HUD warning.
  A comms tower acts as a radio relay node that bridges edges beyond direct unit range; destroying it
  cuts the link, rebuilding restores it. Rebuilding destroyed power plants restores the grid.
- **Surrender, POW camps & war crimes** (`scripts/prisoners.gd`, module `prisoners`): a squad whose
  surviving cohesion ≤ 0.25 and average fear ≥ 1.6 raises a white flag (`unit.surrendered = true`,
  `state_name() == "surrendered"`, freezes and ignores orders) and the enemy gets a surrender offer card.
  Accepting removes the squad, returns the men to the captor's holding and removes them from the
  owner's men pool (officers tracked for squads with 3+ men). Prisoners assign to POW camps (24 cap,
  overflow event). Camps tick per second: consume 0.02 food per prisoner; guards = friendly infantry
  squads within 260 px, required = ceil(n/6) — unguarded/no-food camps lose ~20 % of prisoners per
  escape event; an enemy unit within 230 px **liberates** the whole camp. **Interrogate** creates
  `pow_report` intel (80 % confidence with an officer, 65 % without; plus `pow_tech`); **mistreat**
  sets `condemned`, reputation −0.4 and records `pow_mistreatment`; release restores reputation.
- **Tests (16 suites / 847 checks):** selftest 226, mapdefs 15, bus 7, tech 42, terrain 49, comms 22,
  intel 31, links 22, people 29, logistics 12, **civilians 37**, **agents 40**, **infra_prisoners 40**,
  mapcheck 150, mapcheck_giant 120, duel 5/5.
- **Live (alpha12, pck `594b28ad…`):** remote == local (HTTP 200), JS_ERRORS []; QA `TL_W5`: siege card
  `cards 1 / sieges 1` rendered clean (all six options, risk labels, crime warnings), agency menu
  `agency_open True / agents 1`; vision caught missing-glyph `→` boxes in the agency menu, replaced
  with ASCII `->` and re-verified clean. Perf note: the passing run measured BOOT 30.5 s / steady 5 fps /
  proc 419 ms **while the Pi was under load average ~8.4 with another Godot at >200 % CPU**, so those
  numbers are not comparable to the alpha11 baseline (19.9 s / 8 fps / 301 ms) — re-baseline when idle.
  `webtest.py` now enables page focus emulation and retries DEPLOY clicks (slow boots had dropped
  clicks); Python tooling (`tools/webtest.py`) is not part of the deploy repo.
- **Still open:** AI never answers ROE cards / uses agency / builds infrastructure or POW camps; no
  sabotage target-picker UI yet (sabotage runs via API/field order); prohibited weapons are not gated
  behind an approval tech (always selectable, explicit warning); no white-flag 3D visual or POW camp UI
  panel (camp state via code/API); airfield "grounded" is only stored (no air ops yet); no exchange with
  the enemy; civilians are abstract (no refugee columns); engineers repairing damaged (not destroyed)
  infrastructure uses existing repair paths untested; giant map has no preplaced infrastructure.

## v2.0.0-alpha13 — Wave 6: air war (airfield, helicopters, strike jets, MANPADS, air missions)

- **Airfield & air units** (`data.gd`, `air.gd`, `content/units2.gd`): the existing map **Airfield** is now
  buildable (engineer key **`,`**, 4×3, 900 hp, 80F/20M/$220, 28 s; kept 4×3 instead of 5×3 to avoid
  churning mapcheck_giant layouts; giant already has 3 preplaced airfields). New units: **Attack
  Helicopter** (240 hp, strike/recon/CAP), **Transport Helicopter** (190 hp, carries 1–8 soldiers,
  medevac), **Strike Jet** (160 hp, requires **Air Superiority** tech, strike/CAP), **MANPADS Team**
  (3-man infantry, AA-only weapon). New **Air** build tab (tab buttons narrowed to 64 px so five tabs fit).
  Aircraft production requires an alive own airfield and spawns parked beside it; `queue_build` rejects
  otherwise.
- **Mission launch rules** (`air.launch(team, unit, kind, opts)`): needs alive own **airfield**, **ground
  crew** (any friendly infantry squad within 340 px), airfield fuel/ammo launch cost (heli_atk 22F/14A,
  heli_transport 18F/0A, jet_strike 30F/20A) and **Air Superiority** tech for the jet. Launch burns 25
  unit fuel; landing refuels the aircraft back to max from 15 pool fuel (`landed_refueled`).
  Missions: **STRIKE** (heli_atk/jet_strike: strike warning event + HUD "AIR STRIKE INBOUND", explosion
  85 px/260 dmg/heli or 120 px/420 dmg/ap 120/jet at target), **RECON** (reveals fog circle r=11 tiles
  and writes `air_recon` IntelStore contacts for enemy ground units within 900 px), **CAP** (jet patrols
  15 s at point, damaging enemy aircraft within 900 px every 0.5 s for 110 dmg), **TRANSPORT** (loads a
  ≤8-soldier friendly infantry squad, hides it in transit, drops it at the destination,
  `transports_done`), **EVAC** (flies to a friendly infantry squad, calls `people.stabilize_squad` —
  stops bleeding, removes bleed injuries, +10 hp per wounded soldier, `evac_saved`).
- **Aircraft movement & combat**: straight-line parametric flight over terrain/water (terrain/mountain
  collision and per-distance fuel are not modelled — launch/land costs are flat), heading follows travel
  direction, 3D models: helicopters with fuselage/boom/skids and **crossed thin rotor blades** (replaced
  an earlier opaque 10-sided rotor disc after vision review), jet with swept wings/twin tail; altitude
  offsets: heli 2.3, jet 4.2, recon 2.6, fpv 1.9. New air units are never concealed by forest; existing
  AA trucks get LOS bypass vs aircraft. **MANPADS**: 2 launchers + rifle, MANPADS weapon range 620,
  dmg 95, ap 40, rof 0.4, `aa_only`; rifle/ordinary infantry cannot target air units (tested).
  Helicopter crash: if a transport is shot down, 50 % of cargo soldiers survive and are dropped near the
  wreck (`air_shot_down`), otherwise the squad is lost.
- **Player controls**: select an aircraft and press **F1** (strike at cursor, heli_atk/jet_strike),
  **F2** (recon), **F3** (CAP, jet), **F4** (transport: selected or nearby idle infantry squad to cursor),
  **F5** (medevac: selected or nearest wounded friendly squad); **A + click ground** on a helicopter/jet
  also launches a STRIKE. Airfield: engineer key `,`; build-mode text and order tips updated.
- **AI**: `_do_air` (20 s cadence) queues a jet (tech + $280/fuel 160) or heli_atk (cash 200/fuel 120) when
  no air units exist, walks an idle infantry squad to the airfield if crew is missing, and launches
  CAP/STRIKE/RECON at the nearest intel contact or front-line point; AI research order now includes
  Air Superiority. (Minimal: no transport/evac AI, one launch per cycle.)
- **Bugfix found along the way**: HUD `_refresh_top` crashed on team-owned houses' `food` income
  (`rates` dictionary lacked `food`); added food rate bucket and safe lookup.
- **Tests (17 suites / 880 checks):** selftest 226, mapdefs 15, bus 7, tech 42, terrain 49, comms 22,
  intel 31, links 22, people 29, logistics 12, civilians 37, agents 40, infra_prisoners 40, **air 33**,
  mapcheck 150, mapcheck_giant 120, duel 5/5.
- **Live (alpha13, pck `7edfe8f9…`, fix commit `5a07c0e`):** remote == local HTTP 200, JS_ERRORS [];
  TL_W6: `BOOT 19.7 s`, steady 10 fps, draws 269, proc_ms 277.6 → `W6 air flight ops 1 strikes 1`;
  `air later hit True kills 2`; `airtrans dropped True transports 1 landed 1`. Vision: 13_air shows the
  attack helicopter in flight over the giant map with a clean four-blade rotor (no opaque disc);
  14_air_hit shows fires/smoke at the impact site, killfeed `Rifle Squad destroyed` + `Supply Truck
  destroyed`, helicopter banking away; 15/16 show the transport helicopter and the dropped cyan-ringed
  infantry squad at the drop area. QA helper decoupled from low-fps sim time: webtest polls `kills0` and
  `air_transports` instead of fixed sleeps; QA follow camera only while outbound so the impact/drop
  area stays framed.
- **Still open:** no air command panel/touch UI for F1–F5 (keyboard/browser only; iPad lacks these keys);
  straight-line flight ignores mountains/obstacles and per-distance fuel; no air-to-air dogfight beyond
  CAP periodic damage; no helicopter hover auto-attack (damage only via missions); no transport UI for
  loading arbitrary squads besides F4; no parachute/crash visuals (cargo survival is abstract);
  AI only uses strike/recon/CAP, not transport/evac; MANPADS is hitscan bullet with AA flag rather than a
  missile projectile; aircraft can't be shot by rifles but also don't evade; no airfield parking cap.

## v2.0.0-alpha14 — Wave 7: combat depth, squad AI, touch CLOSE buttons

- **Touch/UI:** **Tech, Intelligence Agency and Tactical Manager overlays now have a drawn `CLOSE` button**
  (92×32 px hit area, top-right; `tech_close` also exported via `__tl.opt_pos`). Keyboard Y / I / ESC / Tab
  still work. Browser check: tapping the Tech CLOSE at [1008,164] produced `tech_open False`.
- **Armour zones & ammunition** (`scripts/content/armor.gd`, unit hooks): vehicles have front/side/rear
  hit zones (`Armor.hit_zone` from target heading vs shooter position) with damage factors **1.0 / 1.35 /
  1.8**; tank gets `armor_r 30` and **reactive armour `era 1`**. `Armor.armor_pen(dmg, ap, armor, zone,
  ammo, era)` is pure/testable: **AP** kinetic ratio `clamp(ap/armor, 0.25, 1.5)`; **HEAT** uses constant
  pen 110, ×0.95 damage and is **countered by ERA** (spends one charge, ×0.55); **HE** caps AP at 30,
  ×0.85 (blast still does the work). Tank shell mode now cycles **AP → HE → HEAT → AP** (key V), payload
  `ammo_type` rides the projectile into `Unit.take_damage(..., ammo)`. Crits: track hit (existing),
  **turret jam** 6 s (8 % on side/rear; vehicle cannot fire meanwhile), **ammo rack** (rear, target at
  ≤45 % hp, 12 %: ×1.4 damage + explosion). Tested: identical fresh tank with saturating AP takes exactly
  1.8× from behind; HEAT first hit into ERA ≈ 0.55×, second full; AP leaves ERA intact.
- **House fighting** (`building.gd`, `combat2.gd`, civilians hook): houses have `floors_max 2`, `floors`,
  `rooms 2` and `floor_of(unit)` spreading garrison squads across storeys (test: squads on floor 1 and 2).
  **Artillery/heavy hits (≥55 dmg) collapse one floor at a time** (hp capped at 55 %, state damaged,
  remaining structures still need another hit; a 2-floor house takes more hits than a 1-floor ruin),
  light damage <55 is ×0.7 (floors absorb). Floor collapses raise **civilian losses** in the nearest city
  (+0.04 civ_loss, +0.08 fear, pop −6 %, `civilian_casualties` event) and leak 30 % damage into the
  garrison. **Room clear**: `game.combat2.order_room_clear(squad, house)` (player hotkey **F6** with an
  infantry squad selected and a house near cursor/squad): squad closes in and exchanges room-to-room fire
  every 0.35 s — defenders take 400 dmg per exchange (`inside`), attacker can lose a soldier (25 % when
  >2 alive); empty defenders → building flips to the squad's team (`room_cleared`). Tested: 5-man
  rifle garrison cleared, house switches team 1 → 0, defender losses.
- **Squad AI** (`scripts/squad_ai.gd`): pure helpers `choose_cover` (lowest cover-value cell nearby),
  `should_retreat` (alive cohesion ≤50 % and avg fear ≥0.7; respects `no_retreat` meta, skips garrison/work),
  `flank_waypoint` (230 px around target rotated **75°** from approach — tested >60°), `priority_score`
  (HQ 800 > building 260 > AT 420 > medic 340 > vehicles 140 > others 60, minus distance) and `pick_focus`.
  `think` applies retreat orders, **suppression >0.7 cover switch**, **focus retarget** to AT/medic when
  ≥60 score better, and idle **AT squads flanking nearby vehicles**. Automatic tick is opt-in for the
  player (`squad_ai.auto_enabled` + squad meta `sai_auto`); the AI calls the same `think` for all its
  infantry every 0.8 s (`ai._do_squad_ai`).
- **Performance/LOD** (for big battles): idle units with no enemy within 1500 px (order idle/hold, no
  target) are updated every 0.21 s instead of every tick (`_rebuild_unit_near` O(n²) gridless wake map at
  0.15 s; >260 units disables LOD); `fog.tick` skips the expensive full visibility recompute when the
  unit/building motion signature is unchanged; people module caches own-building positions per tick
  instead of scanning all buildings for every soldier. `tests/soak_big.gd`: Giant, **200 units / 600
  soldiers**, 60 s simulated (900 ticks at 1/15 s): **124.7 s wall, 138.52 ms/tick under system load ~10
  (ffmpeg 191 % + chromium)**; budget 220 ms/tick; 200 units and 600 soldiers alive after, no crash
  (before optimizations the same setup was ~600 ms/tick under load). Duel matrix expanded to **10 pairs**
  (all resolve, none >25 s).
- **Tests (21 suites / 924 result checks + 10 duel pairs + soak):** selftest 226, mapdefs 15, bus 7,
  tech 42, terrain 49, comms 22, intel 31, links 22, people 29, logistics 12, civilians 37, agents 40,
  infra_prisoners 40, air 33, **combat2 26**, **ui_close 9**, **squad_ai 14**, mapcheck 150,
  mapcheck_giant 120, duel 10 pairs, soak_big.
- **Live (alpha14, pck `ab5134c1…`):** remote == local HTTP 200, JS_ERRORS []; TL_W7: BOOT 24.7 s,
  steady 13 fps, proc_ms 278.3; **Tech touch CLOSE: `closed True tech_open False`** at [1008,164];
  QA `w7` (AT squad rear-shooting an MBT): `mbt_kill True kills 1`. Vision: 17_tech_closed shows the
  panel gone; 18_w7_combat shows explosion/smoke on the rail line and killfeed `MBT destroyed`.
- **Still open:** no touch/keyboard buttons for F1–F6 air/room-clear orders yet (iPad can close menus but
  not trigger those orders without keyboard); room clear is an abstract 0.35 s exchange (no room-by-room
  geometry, no grenade animation); floors have no 3D stacked-layer visual; ERA/ammo modes only for tank
  main guns (ATGM launchers keep default AP-like); AI does not yet order room clears or urban garrison
  tactics; `no_retreat`/`sai_auto` are code/meta flags without UI toggle; soak budget measured under
  foreign CPU load (re-baseline when idle); idle-far units don't re-acquire distant (>1500 px) targets
  until woken by the 0.15 s proximity check (all weapons <1500 px).

## v2.0.0 — Wave 8: Giant Front campaign, Save/Load, AI grand strategy

**Giant Front is now the default mode** (first entry in MODE; old skirmish/mission modes stay).
Giant map 512×384, 120 s quiet phase, preconfigured trench front, save/load, autosave and AI strategy.

- **Preconfigured front** (`world._giant_preplace()` + `scripts/giant.gd`): two-row main trench lines on both
  sides (702 cells total in the test seed), two-row second line (441), 7 bunkers per side, 4 forward depots
  per side, 2 techlabs + 1 aidpost near each HQ, nearest airfield assigned to each side; existing industry
  and oil is assigned to the closer side (seed check: refinery 2/2, factory 9/7, oil 15/20; existing neutral
  bunkers stay neutral). Zones are pre-owned: NATO 6, OPFOR 4 including REFINERY 1–4 ownership; ALDENHOF is
  the single **threatened** city at the front edge (supplies 0.82).
- **Starting armies:** **24 units per side** — 20 roster (2 tank, 2 IFV, howitzer, MLRS, AA truck, 4 rifle,
  2 AT, 2 engineer, medic, sniper, manpads, 2 trucks) + **3-air wing** (attack heli, transport heli, strike
  jet) parked at the airfield + 1 ground-crew rifle inside crew radius. Four forward units are spawned on
  the own trench line, the rest in a ring around HQ. Both sides start with `air_superiority` unlocked,
  **reserve personnel** (men 500 → **640**), +250 fuel/ammo, +220 cash and **prestige 25**. Trucks are
  explicitly routed to forward depots and `auto_logistics` is set to **auto** for both sides.
- **Camera opens on the own front line** (not the HQ) so trenches, the bunker and the forward garrison are
  visible immediately; fog reveals the local line and hides the rest of the depth.
- **Quiet phase 120 s** (`giant.quiet`): no normal AI waves, no AI air strikes; at 24 s/58 s/92 s light
  contact waves of **1–2 rifle squads** probe a non-player zone toward the front (never the NATO HQ).
  After 120 s **escalation stages 1–4** (`1 + floor((t-120)/90)`, clamped 1..4): notification on each
  stage, AI wave scale **1.15/1.32/1.55/1.8** (shorter wave intervals; wave-size cap +2 per stage), AI
  air/agents enabled again. Light waves show `Contact — OPFOR patrols probe the front line` once.
- **Power attacks:** every 140 s after the first at 150 s, a random region (zone name + centre) is chosen;
  a 25 s warning queues a **POWER ATTACK WARNING — <REGION>** decision card (ETA, region in title/text,
  BRACE / ACKNOWLEDGE options, risk labels) and toast. When the timer fires, 2 rifle squad + tank + IFV
  spawn from the OPFOR side and attack-move the region centre (`power_attacks`, `power_waves`). BRACE is
  cosmetic for now (the card is removed on choice; no defense modifier yet).
- **Victory/defeat in Giant mode:** `vp_win_ok(team)` = VP ≥ 100 **and** ≥ 2 of 3 capitals (a capital =
  all alive houses of a city owned by the team); OR all cities capitulated/owned (`all_cities_fallen_to`);
  optional end goal `giant.industry_goal` (all OPFOR refineries/factories destroyed). `_vp_step` no longer
  auto-ends Giant at 100 VP; `giant.tick` evaluates the combined conditions. HQ loss still ends the game.
- **Save/Load v1** (`scripts/save.gd`, `user://save_giant.json`, Godot compressed container, ~108 KB /
  3.79 MB raw JSON for the 48-unit start): pools, prestige, stats, VP/time, RNG seed+state, full world
  arrays (ground/elev/strct/scorch/burn/crater + bi), bridge/mine/pontoon state, buildings (team, hp,
  floors, stocks, garrisons, capture), units (kind/team/pos/heading/hp/ammo/fuel/battery/era/
  ammo_mode/order/target/garrison/route/meta; per-soldier alive/hp/ammo/grenades/morale/fear/stamina/
  satiety/xp/bleeding/position), fog vis/exp grids, zones, tech (done/upgrades/cur/prog), automation
  policies, civilians/cities/reputation, giant campaign state, terrain fire/dyn, infra, prisoners, path
  toggles. Restore reuses the already generated deterministic base when map+seed match (**save 241 ms /
  load 703 ms** at load ~9 in the test; budget 1500 ms; without base reuse the first version took
  ~3.1 s). **Autosave every 60 s** during play (headless `manual_sim` skipped unless `autosave_test`),
  menu **CONTINUE** button loads the save (`load_last_save`: same map → immediate restore; other map/seed →
  reload scene via `Data.PENDING_SAVE` static and restore in `start_game`).
- **AI grand strategy** (`ai._do_strategy` + `_do_air/_do_waves` hooks): AI forces automation policies
  `auto_logistics/auto_links/auto_spot_fire/auto_counter_battery/auto_drone_route` to **auto**; resolves its
  own decision cards via `pick_roe(ids)` by difficulty — Easy `evac > precision > wait > blockade > shell >
  banned`, Normal `precision > blockade > …`, Hard `shell > banned > blockade > precision > evac > wait`;
  `ai.roe_choices` counted; existing `_do_research` (order logistics→drone_range→armor_plates→apfsds→…,
  upgrades when cash > 260), `_do_agents`, `_do_air` run as before (air muted during quiet).
- **Tests:** **23 suites / 1002 checks** (+ 10 duel pairs + Giant soak). New: `test_giant.gd` 57
  (front counts, 24-unit armies, air wing/crew, routes, reserves, prestige, threatened city, quiet light
  waves, 120 s escalation 1→4 and wave scaling, power-attack card/region/follow-up, AI ROE pick by
  difficulty, policies, research/upgrade, capitals/capitulation/industry helpers, win trigger) and
  `test_save.gd` 21 (file compressed, <1500 ms load, pools/units/positions/hp/ammo/fuel/era/soldiers/
  routes, tech progress, policies, zones, fog hash, garrisons, menu CONTINUE and autosave). Selftest now
  pins `Data.MODE = "skirmish"` because Giant is the default mode.
- **Live v2.0.0** (pck **`75a78e0bf38f45fb`**, remote == local HTTP 200, JS_ERRORS `[]`):
  `webtest_giant.py` — BOOT 19.4 s, menu mission `giant` (default), DEPLOY starts Giant with 48 units
  (24/24), quiet True; Tactical Manager `tac_open True`; after 10 s idle units 49, TAC footer/hotkeys
  readable, kills 0, `JS []`. Vision: `20_giant_start.png` shows zig-zag trench lines, grey bunker,
  forward tanks on the line, smooth fog, single distinct toasts, no tofu; `21_giant_tac.png` shows the
  TAC map with zones REFINERY 1–4, 3 towns, bridges, contacts and no tofu.
- **Full `tests/run_all.sh` run:** 23/23 suites green (1002 checks), 10 duel pairs unresolved 0; `soak_big` in this run: **166.48 ms/tick**, 149.8 s wall under load, budget 220, 200 units / 600 soldiers alive.
- **Perf honestly missed Wave-8 gate:** core start ~**390 draws** (gate ≤ 280), TAC open 721 draws,
  `proc_ms` ~500, `fps` 4–5 right after Giant deploy **under system load ~9** (foreign ffmpeg/chromium;
  alpha14 steady was 13 fps / 278 ms when less loaded). No unit/building batching in this wave — open
  perf debt.
- **Still open:** Save restore does not resume in-flight air ops, links firing timers, agents missions
  or POW camps; standard `.gz` magic is not used (Godot compressed container); browser autosave/Continue
  E2E not run (headless Continue path tested); power-attack BRACE has no gameplay effect; only one save
  slot; no autosave-on-menu-exit; AI ROE test card is synthetic (AI rarely owns cities yet); optional
  industry goal has no UI toggle; front is static; webtest_persist/standard webtest not re-run for
  giant-default; draw/fps gate debt above.

## Controls & HUD (touch-first iPad)
- **Camera rotation**: Q/E keys, HUD `⟲ ⟳` buttons (touch), and **two-finger twist** on touch
  screens; `+ −` zoom buttons and pinch zoom; 2-finger pan unchanged. New `zoom`/`yaw` state in `__tl`.
- **Order semantics**: right-click/tap ground always MOVES every unit (formation grid spread for
  groups); **Attack mode (A / Attack button) + tap = attack-move**, for artillery a **fire mission**
  (with weapon-range ring under the cursor), for FPV a kamikaze dive. Mode hint line under the
  buttons; contextual order bar hides job buttons unless an engineer/infantry selection can use
  them. Stuck detector cancels blocked orders with a toast instead of freezing.
- Touch selection: drag box, tap, double-tap same type (existing) — verified via real touch events
  in the new `tools/webtest_ipad.py` (1024×768 mobile emulation: boot → tap DEPLOY → drag-select →
  tap rotate button (yaw changes) → tap Attack → mode switches).
- HUD label: `VP a:b  ZONES a:b`.

### Combat fixes
- `_reach_against` now respects the close-range AP-vs-infantry caps of `_w_should_use`: tanks and
  IFVs close to an effective distance instead of halting at ATGM/main-gun range and never firing
  (duel deadlock: rifle vs tank and AT vs tank were draws). `tests/duel_matrix.gd` (new): rifle/rifle
  resolves, rifle/tank (tank), AT/tank (AT), tank/tank, IFV/rifle all resolve.
- Tank coax MG ammo cost 0.5 → 0.15 so a tank can actually finish an infantry squad with 24 ammo.
- New `unit.status_text()` (PINNED/SUPPRESSED/BLOCKED/NO FUEL/NO AMMO/GARRISON/IN COVER).

### Tests & verification
- `selftest` 220/220 (`M0` artillery order semantics, `M1` zones VP/capture/bonus/vehicle-block,
  formation spread, camera rotate/zoom helpers; world-size/town/rail tests updated for 256).
- `tests/mapcheck.gd` 150 checks 0 failed (new), `tests/duel_matrix.gd` 5/5 resolved (new).
- `soak_matrix` 2 min: Easy vp 0:21 / Normal 0:0 (first wave still marching) / Hard vp 0:6 at
  1:59 — no early VP blowouts, idle Easy loses on zone control only after several minutes.
- Browser: `webtest.py`, `webtest_persist.py`, `webtest_ipad.py` (new) run against Pages.
  - `webtest.py` (v0.9.1, Pi Chromium/V3D): BOOT 14.1 s, SIM ADVANCING True, JS_ERRORS [], steady
    6.8 fps (same as v0.8.1 on Pi's software GL; draws 264 from the 256 map density).
  - `webtest_persist.py`: OVERALL PASS (RES 0.8 kept, AI 0→1 kept, MAP river kept after 2nd reload,
    DEPLOY-RESELECT-MAP units=17 city). Fresh profile boots with AI 0 (Easy).
  - `webtest_ipad.py` (1024×768 layout, mouse-driven because synthetic touch injection does not
    reach Godot's GUI in headless Chromium): play PASS (17 units), box select 8, rotate button
    PASS (yaw 0.00 → 0.79), Attack button PASS (mode attack_move), JS_ERRORS [] → OVERALL PASS.
- **0.9.1 polish**: CHUNK 24→44 (fewer draw calls), ground skirt hides the void beyond the map
  edge, ASCII `< > + -` camera buttons (the `\u27F2` escapes rendered as tofu), smaller base
  clearing + decorative fields around both bases, tutorial "build a tank" flag set on production
  completion (not on the free starting tank), toast column moved right of the objective card,
  menu panel now full-height with compact help so DEPLOY is visible on 1024×768 (it was at
  y=792 off-screen).

## Controls

Desktop: `WASD`/edge pan · wheel zoom · left-drag box select · right-click order
· `A` attack-move · `H` hold · `S` stop · `B` build menu · `T` trench · `R` rail
· `G` bridge · `X` demolish · `D` depot · `K` bunker · `Ctrl+1–9` groups ·
`Space` pause · `Esc` cancel. Right-click ground with artillery = fire mission;
right-click own building with infantry = garrison; right-click own depot with a
truck = automatic supply route.

Touch: drag box-select, tap select/execute, two fingers pan + pinch zoom, mode
buttons in the bottom bar, tap minimap to jump.

## Build & test

```bash
# rules test (headless, 68 assertions)
godot --headless --path src --script tests/selftest.gd
# web export
godot --headless --path src --import
godot --headless --path src --export-release "Web" index.html
```

Single-threaded Web export (`variant/thread_support=false`) — runs on plain
GitHub Pages with no COOP/COEP headers.

## Layout

- `src/scripts/data.gd` — every unit/building/weapon number
- `src/scripts/world.gd` — 192×192 map, terrain/elevation/struct grids, A* grid
- `src/scripts/unit.gd` — unit state machine (orders, stealth, logistics)
- `src/scripts/game.gd` — simulation root: combat, supply, capture, VP, input
- `src/scripts/ai.gd` — OPFOR commander
- `src/scripts/fog.gd` — visibility grids + fog shader
- `src/scripts/art.gd` — all textures procedurally generated at boot
- `src/scripts/audio.gd` — all sounds synthesised into WAV at boot
- `src/scripts/hud.gd` — HUD, minimap, menus
- `src/scripts/view3d.gd` — 3D terrain/chunk mesh, fog shader, buildings, vehicles, soldiers, trees, camera
- `src/scripts/fx.gd` — projected overlay & effects (tracers, explosions, bars, ghosts)
- `src/tests/selftest.gd` — headless rules suite (212 assertions)