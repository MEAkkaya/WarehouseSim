# People: one model, layered textures (added 2026-12-15)

Everybody in the game (the player, co-workers, supervisors, the black market dealer, the fighting dummies) is the same
low-poly model, `assets/models/human_male.glb`, on `HumanModel` (`scripts/npc/human_model.gd`). Skin and clothes are NOT extra
models: they are **layers of one shared 256x256 texture atlas**, painted over each other by a shader. That keeps people eerie
and cheap, and lets anyone wear anything.

## The UV atlas

`assets/models/human_male.glb` was unwrapped (source `human_male.blend`; the old file is kept as `human_male_before_uv.blend/.glb` next
to it in `RAW/Phantoss`). All three meshes (`upperbody`, `arms`, `lowerbody`) share one atlas:

- 256x256, no two faces share a texel (left and right limbs are separate islands, so the sides can differ), islands sit on the pixel
  grid with at least 2 px padding, upright, unmirrored, about 111 px/m on the body and 1.5x on the head.
- Guides for painting (in `assets/textures/character/`): `uv_template.png` (256), `uv_template_x4.png` (1024, with names),
  `uv_regions.png` (flat colour per body part, black = unused) and `uv_regions.json` (region boxes, `zones` = which regions a shirt,
  pants, shoes, hair, face cover, `face_rect`).
- Layout: left half = torso row [side R | front | side L | back], hips, thighs, shins, feet; right strip = head (top/back, sides + face in
  a row, the mouth shell right under the face) and the two arms. Right-side parts are on the left of the image.
- Unused texels are black in the guides, so the **skin layer is opaque everywhere** (filled by dilation) and every clothing layer bleeds
  2 px past its islands, so nearest-neighbour sampling at an edge never shows black or the skin.

## The layers

`CharacterLook.LAYERS`, bottom to top: **skin, face, hair, pants, shoes, shirt**. A look = per layer a texture name and a tint colour
(`scripts/character/character_look.gd`).

- Textures: `assets/textures/character/<layer>/<name>.png`, 256x256 RGBA, alpha exactly 0 or 255 (0 = the layer below shows).
  **Put a new PNG in the folder and it appears in the creator and is handed out at random.** The name is the file name.
- The shader (`assets/shaders/character_layers.gdshader`) multiplies every layer's rgb by its tint. So all skin, hair, shirt, pants and
  shoes textures are drawn LIGHT (near white, details in darker grey) and the palette gives the colour; only the face layer is painted in
  real colours (white tint). Palettes: `CharacterLibrary` (8 skin tones, 8 hair colours, 14 cloth colours, 6 shoe colours).
- `hair` and `shoes` may also be "none" (bald, barefoot) in the creator; random people never are.
- Shipped placeholders (28, made by `tools/make_character_textures.py`, you will paint your own): skin plain / freckled / weathered /
  pale; face neutral / tired / smile / stern / hollow / stubble; hair short / buzz / long / parted / receding / messy; shirt tshirt /
  tshirt_striped / polo / workshirt / longsleeve / tank / sweater; pants jeans / trousers / workpants / shorts / sweatpants; shoes
  sneakers / boots / dress_shoes / sandals. Short sleeves, shorts, tank tops and sandals simply cover less of their zone (a long-sleeved
  shirt also covers the forearm regions).
- `python tools/make_character_textures.py [layer ...]` regenerates them (deterministic; one function per design). The texture import
  settings are lossless with `detect_3d` off: do not let Godot compress them (they are blended).

## In the game

| What | Where |
|---|---|
| One material per distinct look (shader + 6 textures + 6 tints), shared by everybody who looks the same | `CharacterMaterials` |
| Options and palettes, scanning the texture folders | `CharacterLibrary` |
| Remembers a look per person id and saves it (`"characters"` in the save file); new game clears it | `CharacterRegistry` |
| Dressing a body | `HumanModel.apply_look(look, unique)`; `HumanModel.character_id` |

**Persistent looks:** the first time anyone asks for an id, `CharacterRegistry.look_for(id)` makes a random look that is always the
same for that id, then REMEMBERS it and saves it, so adding textures later never changes how existing people look. Ids: `player`, `npc:<name>`
(co-workers, from `employee_name`), `supervisor:<n>` (red shirt, dark trousers: `ensure_uniform`), `black_market` (green jacket), and for anyone
placed in a scene without an id `node:<path in the scene>` (the dummies). Give your own persistent characters a `character_id` (set it before
the model enters the tree, as `WalkingNPC` does in `_enter_tree`), or call `CharacterRegistry.set_look` to dress somebody by hand.

**Textures only for one person:** a file whose name starts with `npc_` (the farmer's `npc_farmer*`) is skipped by `CharacterLibrary._scan`, so the
creator does not list it and random people never wear it; `CharacterLibrary.texture()` still loads it by name. Draw them with
`tools/make_farmer_textures.py` as an example (it reuses the helpers of `tools/make_character_textures.py`).

## Making your own look

- **Character creator** (`scenes/ui/character_creator.tscn`, `scripts/ui/character_creator.gd`): a panel on the right with **tabs** on top
  (`CharacterCreator.TABS`): **Body** (the body type `<` male / female `>`, skin, face), **Hair**, **Top** (shirt), **Bottom** (pants), **Shoes**.
  Each tab shows its rows (`<` `>` for the texture and colour swatches); the page sits in a scroll box, so a small window (checked at
  800x450) still reaches everything. Fixed around the tabs: Full body / Head buttons above, Randomize (keeps the body type), Reset, Cancel
  and Done below. It always runs AT A MIRROR, over the real world:
  - The camera leaves your eyes, you turn to the glass, and the camera glides (0.9 s) to a shot from behind your shoulder, so you see
    yourself and your live reflection in the mirror; Full body / Head (or the wheel) moves the shot in. A soft light is switched on in
    front of the glass for the time, so your face is not black in the reflection. Every choice is on your body at once.
  - **Turning yourself round**: drag with the left mouse button anywhere off the panel (the side you see follows the mouse), or hold
    **A / D** or the arrow keys; the wheel moves the shot in and out. The **Front** and **Back** buttons turn you to face the camera
    (the mirror then shows your back) or the mirror. The camera stays put, you turn (`Player.set_look_yaw`); after Done you keep looking
    the way you ended up.
  - Done (or Cancel) hides the panel, glides the camera back into your eyes, gives the HUD back and the game goes on from the same spot.
    Done is remembered (`CharacterRegistry`) and saved.
  - **New Game** shows the loading screen (below), loads the world, puts you in your flat in front of the tall mirror (`HomeApartment/Flat3/Furniture/MirrorTall`,
    1.25 m from the glass, facing it) and opens the creator there with nothing to cancel (Esc does nothing). You start as a random person
    (random body, skin, clothes). `SaveGame.new_game` carries the request from the menu to `Player._ready`, which calls
    `CharacterCreator.begin_new_game`.
  - Without a mirror the creator is the old stand-alone screen (a turning 3D preview on a dark backdrop): nothing uses it any more.
- **The mirrors** in your flat (`scenes/props/mirror_tall.tscn` on the west wall of the main room, `mirror_small.tscn` over the bathroom sink;
  `scripts/props/mirror.gd`): look at one and press **E** ("Look in the mirror") to open the creator the same way
  (`CharacterCreator.open_overlay(host, can_cancel, mirror)`).

## The loading screen (2026-12-19)

New Game and Continue (`scripts/ui/main_menu.gd`) call `LoadingScreen.start(tree, world_scene, wait_for_creator)` (`scripts/ui/loading_screen.gd`):
an opaque cover with "Loading" and a bar, on the root window so it survives the scene change. It loads `world.tscn` on a background thread
(the bar moves), changes the scene (building the town blocks the main thread for a few seconds, the bar then stands at 45%) and keeps the
cover until the world STANDS: the player exists, `WarehouseSite.warm_up_done` (the black-screen warehouse warm-up of the start is over) and,
for a new game, `CharacterCreator.active` (the creator is open at the mirror). Then it fades out in 0.5 s (never shown for less than 0.8 s;
gives up after 90 s). `CharacterCreator.begin_new_game` itself waits for `warm_up_done` first, because the warm-up takes the camera and
unfreezes the player when it ends. Tests that set `NO_WARMUP` get `warm_up_done = true` at once.

## Body types (2026-12-19)

`CharacterLook.body` is `male` or `female` (saved with the look; a save from before has none and means male). `HumanModel` wears
`human_male.glb` or `human_female.glb` (same skeleton, same meshes, same atlas, so every clip and every layer fits both). Changing the body
type of a body that is already standing (the mirror) swaps the model in place (`HumanModel.model_replaced` fires; the fishing rod's arms
listen to it and attach to the new skeleton). A `model_scene` set on purpose on a HumanModel always wins over the body type.
- **Random people** (town folk without a fixed name, strangers): 50% female (`CharacterLook.FEMALE_CHANCE`). The body is rolled after
  everything else, so the skin and clothes of a given seed did not change. Random women never get the `stubble` face or the `receding`
  hair (`FEMALE_SKIPS`; the creator still offers everything).
- **Named people** get the body that goes with their name: `CharacterLibrary.FEMALE_NAMES` (any word of the name counts, "Nurse Odile") ->
  female, everybody else male. It is applied by `Talker`, `WalkingNPC` (so the town folk, named from `TownFolk.FIRST_NAMES`) and the black
  market dealer (always male). Supervisors are random. Add a name to `FEMALE_NAMES` when you add a woman.
- Women now: Edith, Lena, Patty, Ines, Wren, Nora, Rosa, Marge, Nurse Odile, Coach Dee and the town folk Ada, Cleo, Edda, Hana, Nia, Pia,
  Rhea, Tess, Uma, Xena, Bea, Dot, Fay, Isla, Jo, Mae.
- Checked 2026-12-19 (14 mirrors in the town): with the player in the street, on the ground outside the flat's wall, or in the room with their back
  to the glass, 0 mirrors render; looking at it, exactly 1. The idle mirrors cost a few arithmetic checks per frame (distance first, the wall
  raycast only when the cheap checks pass) and the memory of their small SubViewport.
- The mirror is a REAL reflection: a small SubViewport with a camera at the player's eye reflected across the glass and an off-axis
  frustum whose near plane is the glass (`assets/shaders/mirror.gdshader` shows it flipped). It only renders while you are within 7 m, in
  front of it, looking at it and it is not behind a wall (cost about 0.9 ms GPU when on, nothing when off). The mirror camera copies the
  world environment (SDFGI on, so the colours match).
- **Seeing your own body in first person** (only in mirrors): the hidden body parts (`upperbody`, and the `arms` while you hold something)
  are not switched to shadow-only any more but moved to visual layer 4 (`HumanModel.MIRROR_LAYER`); the player's camera (and the phone map
  camera) leave layer 4 out, the mirror camera draws it. Third person and NPCs are unchanged.

## Props made along the way

15 flat-colour models for the town (two mirrors, traffic light, fire hydrant, ATM, bus stop, mailbox, phone booth, gas station, pizzeria,
pub, tobacco kiosk, theatre front, pigeon, street banner pole) are in `assets/models/`, listed in [MODELS.md](MODELS.md). They are not placed
in the town yet and have no collision.

## Slimmer body (`human_female.glb`, 2026-12-19)

Same rig, same meshes, same atlas as the male: `assets/models/human_female.glb` only moves vertices (and the arm joints, see below), so every
clip in `human_animations.res` and every texture layer works on it without changes. Compared with the male (`blender_scripts/femalize.py`):
shoulders and upper chest about 30% narrower, waist about 25% narrower, hips about as wide as before, thighs and calves 15-25% slimmer, arms
about 20% thinner, head 5% smaller. Height is unchanged (the player's capsule and the `model_height` check stay valid).

- The arm chain (shoulder bone end, upper arm, lower arm, hand) is moved 4.5 cm towards the body together with the arm mesh, otherwise the arms
  would hang away from the narrow torso. The shoulder bone keeps its original slope on purpose: with a different slope Godot's humanoid
  retarget (`fix_silhouette`) re-fits the arm chain and the arms rise out of their poses. Hands end up 4-5 cm closer to the body in every
  clip (checked idle, walk, run, guard, jabs, crouch walk); the other axes differ by about 1 cm.
- The game picks it by `CharacterLook.body` (see "Body types" below); there is no need to set `model_scene`.
- To retune: edit the tables at the top of `femalize.py` (`TORSO_X`, `ARM_THICK`, `ARM_DX`, `LEG_X`, ...) and run
  `blender -b RAW/Phantoss/human_female.blend --python femalize.py -- out.blend out.glb`, then re-import in Godot. Your own
  `human_female.blend` is not touched; the result is saved as `human_female_slim.blend`.

## Removed

`assets/models/employee.glb` (+ its textures), `scenes/npc/employee_model.tscn`, `scripts/npc/character_model.gd` and the old
`character_tint` shader. The old clothes-mask approach (two tinted colours) is replaced by the layers.
