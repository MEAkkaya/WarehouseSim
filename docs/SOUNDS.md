# Sounds

The game ships **without any sound effects**. Every place that should make a noise asks for one by name; put a file called
`<name>.ogg`, `<name>.wav` or `<name>.mp3` into **`assets/sounds/`** and it plays. No file means silence. Nothing else to
wire up (`Cues`, scripts/core/cues.gd). The volume and pitch of each call are set where it is played; adjust them there if a
recording comes out too loud or quiet.

"Yours" sounds are heard the same wherever you look; "from a place" sounds are positioned in the world.

## Everyday
| Name | When | Heard |
|---|---|---|
| `coin` | money changes hands: buying, pay, bonus, winnings, trash collection | yours (from the slot machine on a win) |
| `deny` | "that does not work": hands full, no money, box shut, no room | yours |
| `good` | something went right: belt check passed (lamp), slot win, clinic treatment, a clean catch | both |
| `bad` | belt check failed (lamp), slot or card loss | both |
| `munch` | eating | yours |
| `gulp` | drinking, the farm well | yours |
| `punch` | the time clock (in / out); higher: the order desk's printer | yours / from a place |
| `rattle` | a locked door | from the door |
| `spin` | slot machine reels (about 2.4 s) | from the machine |
| `siren` | the security alarm (about 2.4 s) | yours |
| `rumble` | an aftershock (about 2 s) | yours |
| `squeak` | the rat | from the rat |

## Fishing and water
| Name | When |
|---|---|
| `cast` | the line goes out (higher pitch on a perfect cast) |
| `plop` | the float or a vehicle hits the water, dragging a vehicle out, a line slipping off |
| `ready` | a charge is full (perfect cast, yank); also the float settling and the ATM |
| `nibble` | a nibble |
| `bite` | the bite: strike now |
| `warn` | struck too early; the catch is about to bolt |
| `surge` | the catch pulls hard |
| `reel` | one click of the reel (repeats while winding, pitch follows the tension) |
| `yank` | the final heave |
| `snap` | the line breaks |
| `lost` | it got away |
| `catch` | landed |

## Skateboard
| Name | When |
|---|---|
| `deck_roll` | rolling (restarts when it ends, so set Loop on import; volume and pitch follow the speed) |
| `deck_grind` | grinding (same) |
| `deck_push` | a push of the foot |
| `deck_pop` | the jump off the tail |
| `deck_land` | landing, locking onto a grind, coming off |

Not asked for anywhere yet: weather, footsteps, punches, vehicle engines, music, ambience.
