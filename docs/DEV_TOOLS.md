# Dev tools (DEVELOPMENT ONLY - REMOVE BEFORE PUBLISHING)

The phone has a **Dev** app (button "DEV", last on the home screen) with cheats for testing:

- **Time:** +1 h, +6 h, jump to 06:00 / 08:00 (next day) / noon / 18:00 / 23:00 / midnight, clock speed x1 / x5 / x20 / x60, freeze the clock.
- **Money and shift:** +$1,000, +$100,000, clock in / out, multiplier +0.5, power outage (blackout) toggle.
- **Body:** refill energy, refill health, infinite energy toggle.
- **Items:** "Give odd glasses" (into the hotbar; the only way to get them until their easter egg or quest exists).
- **Warehouse event:** one button per event in data/events (12), "Random mix of 2" / "Random mix of 3" (several events at once), "End the event" and "Today's real event" (the normal daily draw). It sets `Career.todays_event` and emits `event_changed`, so the running event ends and the new one starts at once while you are inside the warehouse; from outside it starts the next time you go in. The label shows the current event.
- **Cool Kids event:** "Skip to the event" (sleeps forward to Summer 22 and builds it) and "BMX course editor" (below).
- **Weather:** "Rain", "Fog", "Clear" force that weather (`Weather.force`), "Today's real weather" releases it.
- **Teleport:** also "Inside: pack hall", "Inside: pick towers" and "Inside: shipping". start, warehouse entrance, home, gambling apartment, club apartment, park, station, each tunnel, each lake (from the town layout). The phone closes after a teleport.
  "Copy my position" puts `Vector2(x, z)` on the clipboard (handy for adding places). The page also shows your live coordinates.

It only exists in **debug builds** (`DevPage.AVAILABLE = OS.is_debug_build()`), so an exported release never shows it. That is only a safety net - take the code out anyway.

## BMX course editor

`scripts/dev/course_editor.gd`, opened from the Dev app on any day. Fly with WASD, Space / Ctrl (Shift fast) and the mouse.
**1** ramp, **2** thin board, **3** block, **4** gate. **Left click** places (a board takes two clicks: start, end), **right
click** removes what you aim at, **Z/X** width, **C/V** block height, **T** turns the block, **G/B** lifts or lowers the next
point, **Enter** leaves. Every change is written to `data/courses/bmx_course.json` straight away; the game reads that file
(`BmxCourse`, which stays in the release). Run the game from the editor or the project folder, not an exported build, or the
file cannot be written.

## Before publishing: remove it

1. Delete the folder `scripts/dev/` (`dev_page.gd`, `course_editor.gd` and their `.uid` files).
2. In `scripts/ui/phone.gd` delete every line marked `DEV-ONLY`: the two lines in `_build_ui` (`if DevPage.AVAILABLE:` and the call under it) and the function `_build_dev_app` at the end of the file.
   Search for `DEV-ONLY` to find them all.
3. Run `--headless --import` and make sure nothing reports a missing `DevPage`.
4. Tick it off in `docs/ROADMAP.md` ("Release checklist").

Adding a cheat or a place: edit `scripts/dev/dev_page.gd` (`PLACES` for teleports, `_ready` for buttons). Nothing else in the game knows about it.
