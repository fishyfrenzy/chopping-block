class_name EnemyLogic
extends RefCounted

# Modular, composable NPC Logic & Probability System for CHOPPING BLOCK.
# Every enemy always has a base [Rock%, Paper%, Scissors%] distribution PLUS an ordered
# list of composable Logic Rules:
#   - Standard enemies stack 1-3 probabilistic rules (e.g. boosting an option to ~75%
#     or shifting weights based on match history) so reading habits gives a real edge
#     without making every throw deterministic.
#   - Rare Special NPCs follow 1 pure signature rule (occasionally 100% locked) for
#     memorable archetypes like "Stone-Fist", "The Mirror", or "The Clockwork".
# Designed to scale seamlessly from BO3 to BO5+ as matches grow longer!

const ROCK := 0
const PAPER := 1
const SCISSORS := 2
const MOVE_NAMES: Array[String] = ["ROCK", "PAPER", "SCISSORS"]

enum Cond {
	ALWAYS,
	ON_FIRST_THROW,
	AFTER_PLAYER_PLAYED,
	AFTER_OWN_PLAYED,
	AFTER_ENEMY_WIN,
	AFTER_ENEMY_LOSS,
	AFTER_TIE,
	PLAYER_REPEATED_TWICE,
	ON_MATCH_POINT,
}

enum Action {
	PLAY_SPECIFIC,
	COPY_PLAYER_LAST,
	BEAT_PLAYER_LAST,
	LOSE_TO_PLAYER_LAST,
	REPEAT_OWN_LAST,
	AVOID_OWN_LAST,
	CYCLE_NEXT,
}

enum Mode {
	BOOST_TO,   # Pulls target option cleanly up to `strength`% (e.g. 75%), scaling others proportionally
	SHIFT_ADD,  # Adds +strength (or suppresses for AVOID_OWN_LAST) before normalizing to 100%
	LOCK_100,   # Rare 100% deterministic override (Special NPCs / habit intro)
}


static func beat_of(move: int) -> int:
	return (move + 1) % 3


static func loser_of(move: int) -> int:
	return (move + 2) % 3


static func make_rule(
	id: String,
	label: String,
	cond: Cond,
	action: Action,
	mode: Mode = Mode.BOOST_TO,
	strength: float = 75.0,
	cond_arg: int = -1,
	action_arg: int = -1,
	priority: int = 10
) -> Dictionary:
	return {
		"id": id,
		"label": label,
		"cond": cond,
		"cond_arg": cond_arg,
		"action": action,
		"action_arg": action_arg,
		"mode": mode,
		"strength": strength,
		"priority": priority,
	}


static func make_context(
	throw_index: int = 0,
	last_player_throw: int = -1,
	last_enemy_throw: int = -1,
	last_outcome: int = -99,
	player_repeated_twice: bool = false,
	player_score: int = 0,
	enemy_score: int = 0,
	wins_needed: int = 2,
	enemy_missing_fingers: int = 0
) -> Dictionary:
	return {
		"throw_index": throw_index,
		"last_player_throw": last_player_throw,
		"last_enemy_throw": last_enemy_throw,
		"last_outcome": last_outcome, # 1 = player won, -1 = enemy won, 0 = tie, -99 = none
		"player_repeated_twice": player_repeated_twice,
		"player_score": player_score,
		"enemy_score": enemy_score,
		"wins_needed": wins_needed,
		"enemy_missing_fingers": enemy_missing_fingers,
	}


static func roll_base_probs(round_number: int) -> Array[int]:
	var skew_min := 44 if round_number <= 2 else 38
	var skew_max := 58 if round_number <= 2 else 52
	var primary := randi_range(skew_min, skew_max)
	var rem := 100 - primary
	var secondary := randi_range(int(round(rem * 0.44)), int(round(rem * 0.68)))
	var tertiary := rem - secondary
	if tertiary < 10:
		var shift := 10 - tertiary
		tertiary += shift
		secondary -= shift
	var vals: Array[int] = [primary, secondary, tertiary]
	vals.shuffle()
	return [vals[0], vals[1], vals[2]]


# ---------------------------------------------------------------------------
# Enemy Profile Generator (Curated Early Arc + Procedural Multi-Rule & Special NPCs)
# ---------------------------------------------------------------------------

static func build_profile_for_round(round_number: int, prev_profile_id: String = "") -> Dictionary:
	# Match 1 (while player temporarily wears the Lucky Ring):
	# Clear base lean + probabilistic reactive habit (75%) so the player can literally watch
	# the floating 3D % shift live when they trigger the opponent's tell!
	if round_number == 1:
		var base := roll_base_probs(1)
		return {
			"id": "flincher_m1",
			"codename": "THE FLINCHER",
			"is_special": false,
			"base_probs": base,
			"rules": [
				make_rule(
					"scissors_to_rock_75",
					"After your SCISSORS -> 75% ROCK",
					Cond.AFTER_PLAYER_PLAYED, Action.PLAY_SPECIFIC,
					Mode.BOOST_TO, 75.0, SCISSORS, ROCK, 20
				),
				make_rule(
					"win_stay_70",
					"After winning -> 70% repeats own move",
					Cond.AFTER_ENEMY_WIN, Action.REPEAT_OWN_LAST,
					Mode.BOOST_TO, 70.0, -1, -1, 10
				),
			],
			"host_tell_lines": [],
			"show_host_tell": false,
		}

	# Match 2 (right after the Host reclaims the Lucky Ring!):
	# Memorable 1-Rule Special NPC introduced with a dry, funny Host whisper so the player
	# immediately grasps that opponents follow hidden logic even without the ring!
	if round_number == 2:
		return {
			"id": "special_stone_fist",
			"codename": "STONE-FIST",
			"is_special": true,
			"base_probs": [42, 29, 29],
			"rules": [
				make_rule(
					"pavlov_scissors_rock_100",
					"After your SCISSORS -> 100% ROCK",
					Cond.AFTER_PLAYER_PLAYED, Action.PLAY_SPECIFIC,
					Mode.LOCK_100, 100.0, SCISSORS, ROCK, 50
				),
			],
			"host_tell_lines": [
				"NO RING THIS TIME. STILL, THIS ONE'S SIMPLE.",
				"SHOW HIM SCISSORS AND HE REACHES FOR ROCK. EVERY SINGLE TIME.",
			],
			"show_host_tell": true,
		}

	# Match 3+: ~26% chance of a rare 1-Rule Special NPC, ~74% Multi-Rule Probabilistic NPC!
	if randf() < 0.26:
		return _build_random_special_profile(round_number, prev_profile_id)
	return _build_multi_rule_profile(round_number, prev_profile_id)


static func _build_random_special_profile(round_number: int, prev_id: String) -> Dictionary:
	var pool: Array[Dictionary] = [
		{
			"id": "special_mirror",
			"codename": "THE MIRROR",
			"is_special": true,
			"base_probs": [34, 33, 33],
			"rules": [
				make_rule(
					"mirror_copy_100",
					"Always copies your last throw (100%)",
					Cond.ALWAYS, Action.COPY_PLAYER_LAST,
					Mode.LOCK_100, 100.0, -1, -1, 50
				),
			],
			"host_tell_lines": ["HE DOESN'T THINK. HE ONLY ECHOES."],
			"show_host_tell": randf() < 0.55,
		},
		{
			"id": "special_clockwork",
			"codename": "THE CLOCKWORK",
			"is_special": true,
			"base_probs": [50, 25, 25],
			"rules": [
				make_rule(
					"clockwork_cycle_100",
					"Cycles ROCK -> PAPER -> SCISSORS (100%)",
					Cond.ALWAYS, Action.CYCLE_NEXT,
					Mode.LOCK_100, 100.0, -1, -1, 50
				),
			],
			"host_tell_lines": ["TICK. TOCK. WATCH THE ORDER OF HIS HANDS."],
			"show_host_tell": randf() < 0.50,
		},
		{
			"id": "special_vengeful",
			"codename": "THE GRUDGE",
			"is_special": true,
			"base_probs": roll_base_probs(round_number),
			"rules": [
				make_rule(
					"grudge_counter_100",
					"After losing -> 100% beats your last throw",
					Cond.AFTER_ENEMY_LOSS, Action.BEAT_PLAYER_LAST,
					Mode.LOCK_100, 100.0, -1, -1, 50
				),
			],
			"host_tell_lines": ["HURT HIM ONCE AND HE CHASES WHAT JUST CUT HIM."],
			"show_host_tell": randf() < 0.50,
		},
		{
			"id": "special_blade_trap",
			"codename": "THE SHEAR",
			"is_special": true,
			"base_probs": [30, 30, 40],
			"rules": [
				make_rule(
					"rock_to_scissors_100",
					"After your ROCK -> 100% SCISSORS",
					Cond.AFTER_PLAYER_PLAYED, Action.PLAY_SPECIFIC,
					Mode.LOCK_100, 100.0, ROCK, SCISSORS, 50
				),
			],
			"host_tell_lines": ["HE SEES A FIST AND REACHES FOR BLADES. FOOLISH HABIT."],
			"show_host_tell": randf() < 0.45,
		},
	]
	pool.shuffle()
	for entry in pool:
		if String(entry["id"]) != prev_id:
			return entry
	return pool[0]


static func _build_multi_rule_profile(round_number: int, _prev_id: String) -> Dictionary:
	var base := roll_base_probs(round_number)
	var rules: Array[Dictionary] = []
	var hint_candidates: Array[String] = []

	# Slot 1: Reactive habit (probabilistic ~72-78% boost, NEVER boring 100%)
	var trig_move := randi() % 3
	var react_kind := randi() % 3
	var boost_val := float(randi_range(72, 78))
	if react_kind == 0:
		var resp_move := (trig_move + randi_range(1, 2)) % 3
		rules.append(make_rule(
			"react_%d_to_%d" % [trig_move, resp_move],
			"After your %s -> %d%% %s" % [MOVE_NAMES[trig_move], int(boost_val), MOVE_NAMES[resp_move]],
			Cond.AFTER_PLAYER_PLAYED, Action.PLAY_SPECIFIC,
			Mode.BOOST_TO, boost_val, trig_move, resp_move, 25
		))
		hint_candidates.append("SHOW HIM %s... HE USUALLY ANSWERS WITH %s." % [MOVE_NAMES[trig_move], MOVE_NAMES[resp_move]])
	elif react_kind == 1:
		rules.append(make_rule(
			"soft_mirror_%d" % int(boost_val),
			"Tends to copy your last throw (%d%%)" % int(boost_val),
			Cond.ALWAYS, Action.COPY_PLAYER_LAST,
			Mode.BOOST_TO, boost_val, -1, -1, 20
		))
		hint_candidates.append("WATCH CLOSELY. HE LIKES TO IMITATE THE HAND ACROSS FROM HIM.")
	else:
		rules.append(make_rule(
			"soft_counter_%d" % int(boost_val),
			"Tends to counter your last throw (%d%%)" % int(boost_val),
			Cond.ALWAYS, Action.BEAT_PLAYER_LAST,
			Mode.BOOST_TO, boost_val, -1, -1, 20
		))
		hint_candidates.append("HE ALWAYS FIGHTS THE LAST HAND YOU THREW.")

	# Slot 2: Emotional / rhythm habit (stacks cleanly with Slot 1!)
	var rhythm_kind := randi() % 4
	if rhythm_kind == 0:
		rules.append(make_rule(
			"win_stay_74",
			"After winning -> 74% repeats own move",
			Cond.AFTER_ENEMY_WIN, Action.REPEAT_OWN_LAST,
			Mode.BOOST_TO, 74.0, -1, -1, 30
		))
		hint_candidates.append("WHEN HE WINS A HAND, HE HATES TO CHANGE IT.")
	elif rhythm_kind == 1:
		rules.append(make_rule(
			"no_repeat_own",
			"Rarely repeats own move (-28% repeat)",
			Cond.ALWAYS, Action.AVOID_OWN_LAST,
			Mode.SHIFT_ADD, 28.0, -1, -1, 15
		))
		hint_candidates.append("RESTLESS FINGERS. HE SELDOM THROWS THE SAME SIGN TWICE.")
	elif rhythm_kind == 2:
		var tie_move := randi() % 3
		rules.append(make_rule(
			"tie_tilt_%d" % tie_move,
			"After a tie chop -> 78%% %s" % MOVE_NAMES[tie_move],
			Cond.AFTER_TIE, Action.PLAY_SPECIFIC,
			Mode.BOOST_TO, 78.0, -1, tie_move, 35
		))
		hint_candidates.append("BLEED HIM ON A TIE AND HE PANICS INTO %s." % MOVE_NAMES[tie_move])
	else:
		rules.append(make_rule(
			"lose_shift_beat_75",
			"After losing -> 75% beats your last throw",
			Cond.AFTER_ENEMY_LOSS, Action.BEAT_PLAYER_LAST,
			Mode.BOOST_TO, 75.0, -1, -1, 30
		))
		hint_candidates.append("HE DOESN'T TAKE A LOSS QUIETLY. EXPECT A COUNTER.")

	# Slot 3 (Round 4+ / deeper matches & BO5): Anti-spam or Match-Point tell!
	if round_number >= 4:
		if randf() < 0.55:
			rules.append(make_rule(
				"punish_repeat_82",
				"If you repeat 2x -> 82% counters you",
				Cond.PLAYER_REPEATED_TWICE, Action.BEAT_PLAYER_LAST,
				Mode.BOOST_TO, 82.0, -1, -1, 40
			))
		else:
			var mp_move := randi() % 3
			rules.append(make_rule(
				"match_point_%d" % mp_move,
				"At match point -> 76%% %s" % MOVE_NAMES[mp_move],
				Cond.ON_MATCH_POINT, Action.PLAY_SPECIFIC,
				Mode.BOOST_TO, 76.0, -1, mp_move, 38
			))

	var codenames: Array[String] = [
		"THE GAMBLER", "THE CARD-SHARK", "THE NERVOUS", "THE STUBBORN",
		"THE CALCULATOR", "THE DEBTOR", "THE TWITCH", "THE HOLLOW",
	]
	var chosen_name := codenames[randi() % codenames.size()]
	var chosen_hint := hint_candidates[randi() % hint_candidates.size()] if not hint_candidates.is_empty() else ""

	# Host only occasionally fades in to drop a tell (~35% of standard matches) so he stays eerie!
	var show_tell := (chosen_hint != "" and randf() < 0.35)
	return {
		"id": "multi_%d_%d" % [round_number, randi() % 9999],
		"codename": chosen_name,
		"is_special": false,
		"base_probs": base,
		"rules": rules,
		"host_tell_lines": [chosen_hint] if show_tell else [],
		"show_host_tell": show_tell,
	}


# ---------------------------------------------------------------------------
# Rule Evaluation & Probability Resolution
# ---------------------------------------------------------------------------

static func _check_condition(rule: Dictionary, ctx: Dictionary) -> bool:
	var cond: int = int(rule.get("cond", Cond.ALWAYS))
	var arg: int = int(rule.get("cond_arg", -1))
	var throw_idx: int = int(ctx.get("throw_index", 0))
	var last_p: int = int(ctx.get("last_player_throw", -1))
	var last_e: int = int(ctx.get("last_enemy_throw", -1))
	var last_out: int = int(ctx.get("last_outcome", -99))

	match cond:
		Cond.ALWAYS:
			return true
		Cond.ON_FIRST_THROW:
			return throw_idx == 0
		Cond.AFTER_PLAYER_PLAYED:
			return last_p >= 0 and last_p == arg
		Cond.AFTER_OWN_PLAYED:
			return last_e >= 0 and last_e == arg
		Cond.AFTER_ENEMY_WIN:
			return last_out == -1
		Cond.AFTER_ENEMY_LOSS:
			return last_out == 1
		Cond.AFTER_TIE:
			return last_out == 0
		Cond.PLAYER_REPEATED_TWICE:
			return bool(ctx.get("player_repeated_twice", false)) and last_p >= 0
		Cond.ON_MATCH_POINT:
			var wn: int = maxi(int(ctx.get("wins_needed", 2)), 1)
			return int(ctx.get("player_score", 0)) >= wn - 1 or int(ctx.get("enemy_score", 0)) >= wn - 1
	return false


static func _resolve_action_move(rule: Dictionary, ctx: Dictionary) -> int:
	var action: int = int(rule.get("action", Action.PLAY_SPECIFIC))
	var arg: int = int(rule.get("action_arg", 0))
	var last_p: int = int(ctx.get("last_player_throw", -1))
	var last_e: int = int(ctx.get("last_enemy_throw", -1))

	match action:
		Action.PLAY_SPECIFIC:
			return clampi(arg, 0, 2)
		Action.COPY_PLAYER_LAST:
			return last_p if last_p >= 0 else -1
		Action.BEAT_PLAYER_LAST:
			return beat_of(last_p) if last_p >= 0 else -1
		Action.LOSE_TO_PLAYER_LAST:
			return loser_of(last_p) if last_p >= 0 else -1
		Action.REPEAT_OWN_LAST:
			return last_e if last_e >= 0 else -1
		Action.AVOID_OWN_LAST:
			return last_e if last_e >= 0 else -1
		Action.CYCLE_NEXT:
			return (last_e + 1) % 3 if last_e >= 0 else -1
	return -1


static func evaluate_probs(profile: Dictionary, ctx: Dictionary) -> Dictionary:
	var base_raw: Array = profile.get("base_probs", [34, 33, 33])
	var weights: Array[float] = [
		maxf(float(base_raw[0]), 1.0),
		maxf(float(base_raw[1]), 1.0),
		maxf(float(base_raw[2]), 1.0),
	]
	var triggered: Array[String] = []
	var is_locked := false

	var rules_raw: Array = profile.get("rules", [])
	var sorted_rules: Array[Dictionary] = []
	for r in rules_raw:
		if r is Dictionary:
			sorted_rules.append(r)
	sorted_rules.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("priority", 10)) < int(b.get("priority", 10))
	)

	for rule in sorted_rules:
		if not _check_condition(rule, ctx):
			continue
		var target_move := _resolve_action_move(rule, ctx)
		if target_move < 0 or target_move > 2:
			continue

		var mode: int = int(rule.get("mode", Mode.BOOST_TO))
		var action: int = int(rule.get("action", Action.PLAY_SPECIFIC))
		var strength: float = float(rule.get("strength", 75.0))
		triggered.append(String(rule.get("label", rule.get("id", "rule"))))

		if mode == Mode.LOCK_100:
			weights = [0.0, 0.0, 0.0]
			weights[target_move] = 100.0
			is_locked = true
		elif action == Action.AVOID_OWN_LAST:
			is_locked = false
			var drop := minf(weights[target_move] - 5.0, strength)
			if drop > 0.0:
				weights[target_move] -= drop
				var o1 := (target_move + 1) % 3
				var o2 := (target_move + 2) % 3
				var osum := weights[o1] + weights[o2]
				if osum > 0.001:
					weights[o1] += drop * (weights[o1] / osum)
					weights[o2] += drop * (weights[o2] / osum)
				else:
					weights[o1] += drop * 0.5
					weights[o2] += drop * 0.5
		elif mode == Mode.BOOST_TO:
			is_locked = false
			var desired := clampf(strength, 10.0, 92.0)
			var rem := 100.0 - desired
			var o1 := (target_move + 1) % 3
			var o2 := (target_move + 2) % 3
			var osum := weights[o1] + weights[o2]
			weights[target_move] = desired
			if osum > 0.001:
				weights[o1] = maxf(rem * (weights[o1] / osum), 4.0)
				weights[o2] = maxf(rem * (weights[o2] / osum), 4.0)
			else:
				weights[o1] = rem * 0.5
				weights[o2] = rem * 0.5
		elif mode == Mode.SHIFT_ADD:
			is_locked = false
			weights[target_move] = maxf(weights[target_move] + strength, 4.0)

	var final_probs := _normalize_to_100(weights, is_locked)
	return {
		"probs": final_probs,
		"triggered_rules": triggered,
		"is_locked": is_locked,
	}


static func _normalize_to_100(weights: Array[float], allow_zero: bool) -> Array[int]:
	var total := weights[0] + weights[1] + weights[2]
	if total <= 0.0001:
		return [34, 33, 33]

	var exact: Array[float] = [
		(weights[0] / total) * 100.0,
		(weights[1] / total) * 100.0,
		(weights[2] / total) * 100.0,
	]
	var ints: Array[int] = [int(floor(exact[0])), int(floor(exact[1])), int(floor(exact[2]))]
	if not allow_zero:
		for i in range(3):
			if ints[i] < 1:
				ints[i] = 1
	var diff := 100 - (ints[0] + ints[1] + ints[2])
	while diff > 0:
		var best_i := 0
		var best_frac := -1.0
		for i in range(3):
			if allow_zero and weights[i] <= 0.0001:
				continue
			var frac := exact[i] - float(ints[i])
			if frac > best_frac:
				best_frac = frac
				best_i = i
		ints[best_i] += 1
		diff -= 1
	while diff < 0:
		var max_i := 0
		for i in range(1, 3):
			if ints[i] > ints[max_i]:
				max_i = i
		ints[max_i] -= 1
		diff += 1
	return ints


static func pick_throw(profile: Dictionary, ctx: Dictionary) -> Dictionary:
	var eval := evaluate_probs(profile, ctx)
	var probs: Array[int] = eval["probs"]
	var roll := randf() * 100.0
	var choice := SCISSORS
	if roll < float(probs[0]):
		choice = ROCK
	elif roll < float(probs[0] + probs[1]):
		choice = PAPER
	eval["choice"] = choice
	return eval
