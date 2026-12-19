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
| `deck_roll` | rolling (restarts when it ends, so set Loop on import; volume and pitch follow the speed) |
| `deck_grind` | grinding (same) |
| `deck_push` | a push of the foot |
| `deck_pop` | the jump off the tail (quieter and higher for an extra flip in the air) |
| `deck_land` | landing, locking onto a grind, coming off |

## Cars
| Name | When |
|---|---|
| `car_engine` | while you sit in a car (set Loop on import; pitch and volume follow the speed and the pedal) |
| `car_door` | getting in and out |
| `car_locked` | trying the door of a car that is locked (from the car) |
| `car_break_in` | the door of a locked car breaks open |
| `car_start` | the hot-wired engine starts |
| `car_crash` | hitting something (louder the harder) |
| `car_explosion` | the burning car blowing up |
| `car_fire` | a car catches fire (add a loop if you like) |
| `pizza_failed` | a pizza order ran 100 s late and the box was taken from you |
| `smash_metal` | a sign, lamp, hydrant or traffic light going over |
| `smash_wood` | a bench breaking |
| `smash_plastic` | a bin, cone or planter knocked flying |
| `smash_leaves` | a bush crushed |

Not asked for anywhere yet: weather, footsteps, punches, music, ambience.

