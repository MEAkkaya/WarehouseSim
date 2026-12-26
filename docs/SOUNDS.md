# Sounds

Every place that should make a noise asks for one by name; put a file called
`<name>.ogg`, `<name>.wav` or `<name>.mp3` into **`assets/audio/`** and it plays. The folders inside it are only for order: the game
finds a sound by its name wherever it lies, so no two may have the same name. No file means silence. Nothing else to
wire up (`Cues`, scripts/core/cues.gd). The volume and pitch of each call are set where it is played; adjust them there if a
recording comes out too loud or quiet.

"Yours" sounds are heard the same wherever you look; "from a place" sounds are positioned in the world.

| Folder in `assets/audio/` | What goes there |
|---|---|
| `ambience/` | the air outside (`ambience_1`...) |
| `weather/` | rain, thunder, wind |
| `home/` | your flat: clock, switches, curtains, door knock |
| `vehicles/` | horns, siren, engine, doors, crashes |
| `skateboard/`, `skateboard/tricks/` | the board and its tricks |
| `voice/<voice>/` | the vowels of people talking (this one folder has to keep its place) |

New kinds: make a folder of your own (`fishing/`, `golf/`, `ui/`...).

## Everyday
| Name | When | Heard |
|---|---|---|
| `coin` | money changes hands: buying, pay, bonus, winnings, trash collection | yours (from the slot machine on a win) |
| `deny` | "that does not work": hands full, no money, box shut, no room | yours |
| `equip` | putting something on, and (a little lower) taking it off | yours |
| `good` | something went right: belt check passed (lamp), slot win, clinic treatment | both |
| `ready` | the ATM | from the ATM |
| `bad` | belt check failed (lamp), slot or card loss | both |
| `munch` | eating | yours |
| `gulp` | drinking, the farm well | yours |
| `punch` | the time clock (in / out); higher: the order desk's printer | yours / from a place |
| `rattle` | a locked door | from the door |
| `spin` | slot machine reels (about 2.4 s) | from the machine |
| `siren` | the security alarm (about 2.4 s) | yours |
| `rumble` | an aftershock (about 2 s) | yours |
| `squeak` | the rat | from the rat |

## Weapons and golf
| Name | When |
|---|---|
| `swing` | the bat or the club swung |
| `swing_hit` | it (or a flying golf ball) lands on a person, a car or a prop |
| `golf_hit` | the club strikes the ball (pitch follows how hard) |

## Fishing and water
| Name | When |
|---|---|
| `cast` | the line goes out |
| `plop` | the float lands (higher and quieter on dry ground), a vehicle hits the water or is dragged out |
| `bite` | the float is pulled under: click now |
| `reel` | the line comes back in |
| `catch` | the catch reaches you |

## Skateboard
| Name | When |
|---|---|
| `ride_loop` | the backing loop while you are on the board (looped by the game, pitch never changes) |
| `combo_fail` | a combo is lost: you crash, land crooked or go into the water with it open |
| `deck_roll` | rolling (restarts when it ends, so set Loop on import; volume and pitch follow the speed) |
| `deck_grind` | grinding (same) |
| `deck_push` | a push of the foot |
| `deck_pop` | the jump off the tail (quieter and higher for an extra flip in the air) |
| `deck_land` | landing, locking onto a grind, coming off |

### Trick sounds (one per trick, 29 files, in `assets/audio/skateboard/tricks/`)

Heard when the trick's name pops up: a flip when the board is back under your feet, a grab once you have hold of it, a
grind as you lock on, spins and air bonuses on landing. Tricks that count at the same moment play one after another,
0.13 s apart (**Trick sounds** on the skateboard: `riff_gap`, `riff_volume_db`). The pitch is never changed, and the
"Switch" and "Wire" versions use the same file as the plain trick.

| Flips | Grabs | Grinds | Spins | Others |
|---|---|---|---|---|
| `trick_ollie` | `trick_indy_grab` | `trick_50_50` | `trick_180` | `trick_manual` |
| `trick_kickflip` | `trick_melon_grab` | `trick_5_0` | `trick_360` | `trick_nose_manual` |
| `trick_heelflip` | `trick_nose_grab` | `trick_nosegrind` | `trick_540` | `trick_powerslide` |
| `trick_shove_it` | `trick_tail_grab` | `trick_boardslide` | `trick_720` (and more) | `trick_vert_air` |
| `trick_front_shove` | `trick_jesus_pose` | `trick_crooked` | | `trick_big_air` |
| `trick_varial_flip` | | | | `trick_drop` |
| `trick_360_flip` | | | | |
| `trick_double_kickflip` | | | | |
| `trick_coffin_ride` (a lesson, on the ground) | | | | |

So that any order sounds like music: one key and tuning for all of them (E minor pentatonic suits grunge), no silence
before the attack, under a second each, and about the same loudness.

## Cool Kids event
| Name | When |
|---|---|
| `checkpoint` | a gate of the BMX run is taken |

## Cars
| Name | When |
|---|---|
| `car_engine` | while you sit in a car (set Loop on import; pitch and volume follow the speed and the pedal) |
| `car_door` | getting in and out |
| `car_locked` | trying the door of a car that is locked (from the car) |
| `car_break_in` | the door of a locked car breaks open |
| `car_start` | the hot-wired engine starts |
| `car_honk` | a car in the traffic honks at somebody in its way (from the car); used by any vehicle that has no horn of its own below |
| `car_honk_sedan`, `car_honk_suv`, `car_honk_hatch`, `car_honk_coupe`, `car_honk_police`, `truck` | the same, for that kind of vehicle (in `assets/audio/vehicles/`; the delivery truck uses your `truck`) |
| `ambulance_siren` | the ambulance's siren while it drives to a scene (a LOOP, set Loop on import; from the car; the other drivers pull over for it) |
| `car_crash` | hitting something (louder the harder) |
| `car_explosion` | the burning car blowing up |
| `car_fire` | a car catches fire (add a loop if you like) |
| `message` | a phone message pops up |
| `pizza_delivered` | the pizza box lies at the customer's door |
| `pizza_failed` | a pizza order ran 100 s late and the box was taken from you |
| `campfire_loop` | the campfire by the lake burning (loops while you are within 45 m) |
| `fish_sizzle` | a fish starts cooking on the campfire |
| `fish_cooked` | it is done |
| `fish_slap` | a raw fish hits something |
| `tutorial_step` | a tutorial card was done |
| `door_unlock` | your flat door is unlocked with the key (from the door) |
| `switch` | the light switches at home (you have it) |
| `curtain` | the curtains and the blind at home (**no file yet**) |
| `tv_switch` | the TV at home turned on or off (**no file yet**) |
| `intro_handover` | Nora holds out the PHANTOSS box in the opening |
| `smash_metal` | a sign, lamp, hydrant or traffic light going over |
| `smash_wood` | a bench breaking |
| `smash_plastic` | a bin, cone or planter knocked flying |
| `smash_leaves` | a bush crushed |
| `clock_tick` | the clock in your flat, every 5 in-game minutes, only while you are inside (you have it) |
| `door_knock` | the pizza you ordered is at your door (you have it) |
| `rain_loop` | rain, looped; muffled under a roof (you have it) |
| `thunder_clap` | thunder, together with the flash; near strikes louder, muffled indoors (you have it; add `thunder_clap_2`, `thunder_clap_3`... and they take turns) |
| `ambience_1`, `ambience_2`... | the air outside, now and then, from a place near you; muffled indoors (you have 4; just add `ambience_5` and so on) |
| `wind_gust` | a gust that blows past, outside (you have it) |

Voices are in `assets/audio/voice/<voice>/` (see "Voices" in docs/SYSTEMS.md).

Not asked for anywhere yet: footsteps, punches, music.


## Credits of the stand-in horns (`assets/audio/vehicles/`)
Temporary sounds until you add your own (replace the file, keep its name). Both recordings are public domain (CC0) from Wikimedia Commons, cut short and made mono; the other kinds are the same recordings played higher or lower.
- Car horn: [Car Horn.wav](https://commons.wikimedia.org/wiki/File:Car_Horn.wav) (CC0, from Freesound) - sedan, SUV (lower), hatchback (higher), coupe, police.
- Siren: [Whelen.ogg](https://commons.wikimedia.org/wiki/File:Whelen.ogg) (CC0, Whelen emergency siren tones): the first wail cycle (5 s) looped, as `ambulance_siren` in `assets/audio/vehicles/`.
- The delivery truck's horn is your own `assets/audio/vehicles/truck.ogg`.
