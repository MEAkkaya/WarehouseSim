class_name FishSizes
extends RefCounted
## How big a fish is. Every fish item (`ItemData.sized`) has its own ordinary length, well under a metre; the one you pull out
## is that times a FACTOR (1x, 2.4x, 8x, 33x...). Big ones are exponentially rarer: every doubling is about 2.8 times less likely
## (`RARITY`), up to MAX_LENGTH metres.
##
## A fish of another size is an ItemData of its own, made from the plain one by `make()`: bigger model, heavier, dearer, a better
## weapon (raw) or a better meal (cooked). Its id carries the factor ("fish_koi@8.0"), and `ItemCatalog.find` understands
## that, so saves, the wardrobe, the hotbar and the collection bin need to know nothing about sizes.

## The chance of at least `f` times the ordinary size is f ^ -RARITY: 2x 35 %, 4x 13 %, 8x 4 %, 16x 1.6 %, 33x 0.5 %.
const RARITY := 1.5
const MAX_LENGTH := 25.0           ## metres
const MARK := "@"

const PRICE_POWER := 1.15          ## twice the size sells for 2.2 times as much
const WEIGHT_POWER := 2.0
const MAX_WEIGHT := 2000.0         ## kg (a real one would weigh far more; the physics would not enjoy it)
const MEAL_POWER := 0.35           ## a cooked fish 8x the size feeds you 2x as well...
const MEAL_MOST := 2.5             ## ...and never more than this


## A size for a fresh catch of this fish.
static func roll(item: ItemData) -> float:
	return clamp_factor(item, pow(maxf(randf(), 0.000001), -1.0 / RARITY))


static func clamp_factor(item: ItemData, factor: float) -> float:
	return snappedf(clampf(factor, 1.0, MAX_LENGTH / maxf(item.placeholder_size.z, 0.05)), 0.1)


## The item for `plain` at `factor` times its size. (Get it through ItemCatalog.sized, which keeps each one it made.)
static func make(plain: ItemData, factor: float) -> ItemData:
	var fish := plain.duplicate() as ItemData
	fish.base_item = plain
	fish.size_factor = factor
	fish.length = plain.placeholder_size.z * factor
	if factor > 1.0:
		fish.id = StringName("%s%s%.1f" % [plain.id, MARK, factor])
	fish.display_name = "%s %s" % [plain.display_name, length_text(fish.length)]
	fish.model_scale = plain.model_scale * factor
	fish.placeholder_size = plain.placeholder_size * factor
	fish.price = roundi(plain.price * pow(factor, PRICE_POWER))
	fish.weight = minf(plain.weight * pow(factor, WEIGHT_POWER), MAX_WEIGHT)
	fish.size = 4 if fish.length > 1.0 else plain.size
	if plain.edible:
		var better := minf(pow(factor, MEAL_POWER), MEAL_MOST)
		fish.energy_restore = roundf(plain.energy_restore * better)
		fish.health_restore = roundf(plain.health_restore * better)
		fish.meal_health = roundf(plain.meal_health * better)
		fish.meal_energy = roundf(plain.meal_energy * better)
		fish.meal_recovery = plain.meal_recovery * better
		fish.meal_healing = plain.meal_healing * better
	if plain.cooks_into != &"":
		fish.use = _slap(fish.length)
	# held by the tail, a little further to the side the thicker it is
	fish.hand_tail = true
	fish.hand_grip = 0.1
	fish.hand_offset = Vector3(0.22 + 0.1 * fish.length, -0.27 - 0.03 * fish.length, -0.42)
	fish.hand_rotation_degrees = Vector3(38.0, -8.0, 0.0)
	return fish


static func length_text(metres: float) -> String:
	return "%d cm" % roundi(metres * 100.0) if metres < 1.0 else "%.1f m" % metres


## What a raw fish of this length does when you slap with it: longer reaches further, hits harder, tires you more and
## comes round slower.
static func _slap(length: float) -> MeleeUse:
	var use := MeleeUse.new()
	use.verb = "Slap"
	use.hit_sound = &"fish_slap"
	use.hit_stat = &"fish_slaps"
	use.damage = 3.0 + 6.0 * length
	use.damage_full = use.damage * 1.8
	use.stance_damage = 10.0 + 14.0 * length
	use.stance_damage_full = use.stance_damage * 1.7
	use.push = minf(2.0 + 1.3 * length, 18.0)
	use.push_full = use.push * 1.5
	use.reach = 1.7 + 0.85 * length
	use.energy = 1.2 + 1.5 * length
	use.car_damage = 1.0 + 2.5 * length
	use.car_damage_full = use.car_damage * 2.0
	use.smash_limit = 2.0 + 1.5 * length
	use.force = 4.0 + 1.0 * length
	use.force_full = 9.0 + 1.2 * length
	use.heft = 1.0 + 0.09 * length
	use.sweeps = length > 1.0
	return use
