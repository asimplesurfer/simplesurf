class_name ExoticTrick
extends RefCounted
## Exotic tricks: special moves done on a wave (or on something that shows up
## during the match), with a balance minigame, that share the same rules:
##   - while doing one, points pile up (POINTS_PER_SEC) and the music rises
##     (Rider.exotic_progress, read by AudioManager);
##   - falling keeps what was piled up;
##   - finishing gives a bonus that depends on how well it went (see
##     `bonus_for`: the more piled up and the longer it lasted, the bigger) and
##     motivation (a speed boost).
## Each kind is a rider state (see `state` below) that calls
## Rider.start_exotic / update_exotic / finish_exotic. TrickAttack adds the
## points and chains them in combos (see TrickCombo); the rest happens in Rider.
##
## To add a new one: a value in Kind, its row in each table, and its state.
## If it can be done at any time in a match (not only when an event shows up),
## add it to CORE too: the COMBO MAXIMO asks for every core kind.

enum Kind { NONE = -1, LIP, TUBE, WHALE }

## Display name (for the HUD).
const NAMES := {Kind.LIP: "Borde", Kind.TUBE: "Tubo", Kind.WHALE: "Ballena"}
## Points per second while doing it (trick mode).
const POINTS_PER_SEC := {Kind.LIP: 150.0, Kind.TUBE: 500.0, Kind.WHALE: 900.0}
## Rider state that runs it.
const STATES := {Kind.LIP: &"lip", Kind.TUBE: &"barrel", Kind.WHALE: &"whale"}
## Name of its link in a combo (see TrickCombo).
const LINKS := {Kind.LIP: &"lip", Kind.TUBE: &"tube", Kind.WHALE: &"whale"}
## The ones that can always be done (the waves are always there). A COMBO
## MAXIMO needs all of them in the same chain.
const CORE: Array[Kind] = [Kind.LIP, Kind.TUBE]
## Bonus for finishing: what was piled up, times BONUS_BASE plus BONUS_PER_SEC
## for each second it lasted (so it grows faster than the time: holding one for
## 12 s pays far more than four times a 3 s one). BONUS_SCALE: per kind.
const BONUS_BASE := 0.5
const BONUS_PER_SEC := 0.15
const BONUS_SCALE := {Kind.LIP: 1.0, Kind.TUBE: 1.0, Kind.WHALE: 1.0}
## The bonus is rounded to this.
const BONUS_ROUND := 10


static func points_per_sec(kind: Kind) -> float:
	return float(POINTS_PER_SEC.get(kind, 0.0))


## Bonus for finishing a trick of `kind` after piling up `earned` points over
## `seconds`. `quality` (0..1): how it ended (1 = to the very end; less if the
## rider left early, see Rider.exotic_quality).
static func bonus_for(kind: Kind, earned: float, seconds: float, quality: float = 1.0) -> int:
	if earned <= 0.0:
		return 0
	var k := (BONUS_BASE + BONUS_PER_SEC * maxf(seconds, 0.0)) * float(BONUS_SCALE.get(kind, 1.0))
	return roundi(earned * k * clampf(quality, 0.0, 1.0) / BONUS_ROUND) * BONUS_ROUND


static func display_name(kind: Kind) -> String:
	return String(NAMES.get(kind, ""))


## Name of the combo link of `kind` (&"" if none).
static func link(kind: Kind) -> StringName:
	return LINKS.get(kind, &"")


## Combo links a COMBO MAXIMO asks for (besides air tricks).
static func core_links() -> Array[StringName]:
	var out: Array[StringName] = []
	for k in CORE:
		out.append(link(k))
	return out
