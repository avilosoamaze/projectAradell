extends RefCounted
class_name ZoneRules

## Combat rules with no scene tree. A later zone server can run this file's decisions:
## the client asks with an ability id and target ids, and the zone writes the result.

var data: Dictionary = {}


func _init() -> void:
	var path := "res://data/rules.json"
	if not FileAccess.file_exists(path):
		push_error("Missing combat data at %s" % path)
		return
	data = JSON.parse_string(FileAccess.get_file_as_string(path))


func amount(key: String) -> int:
	return int(data["combat"]["amounts"][key])


func new_encounter(hero_name: String, class_id: String, inventory: Array, seed_value: int, start_hp: int = -1, start_mp: int = -1, enemy_id: String = "ash_scavenger") -> Dictionary:
	var cls: Dictionary = data["classes"][class_id]
	var foe: Dictionary = data["enemies"][enemy_id]
	var state := {
		"rng_seed": seed_value,
		"rng_state": 0,
		"phase": "fight",
		"waiting_on": "",
		"next_id": 1,
		"combatants": {},
		"log": [],
	}
	state["combatants"]["hero"] = _blank_actor("hero", hero_name, "party", class_id, str(cls["sprite"]))
	var hero: Dictionary = state["combatants"]["hero"]
	hero["hp_max"] = int(cls["hp"])
	hero["hp"] = int(cls["hp"]) if start_hp < 0 else clampi(start_hp, 0, int(cls["hp"]))
	hero["mp_max"] = int(cls["mp"])
	hero["mp"] = int(cls["mp"]) if start_mp < 0 else clampi(start_mp, 0, int(cls["mp"]))
	hero["speed"] = int(cls["speed"])
	hero["ai"] = "player"
	hero["inventory"] = inventory.duplicate(true)
	var rows: Array = []
	for row in foe.get("steal", []):
		rows.append((row as Dictionary).duplicate(true))
	state["combatants"]["scavenger"] = _blank_actor("scavenger", str(foe["name"]), "enemy", "", str(foe["sprite"]))
	var enemy: Dictionary = state["combatants"]["scavenger"]
	enemy["hp"] = int(foe["hp"])
	enemy["hp_max"] = int(foe["hp"])
	enemy["speed"] = int(foe["speed"])
	enemy["ai"] = "enemy"
	enemy["polymorph_ok"] = bool(foe["polymorph"])
	enemy["boons"] = []
	for boon in foe.get("boons", []):
		enemy["boons"].append((boon as Dictionary).duplicate(true))
	enemy["steal_rows"] = rows
	enemy["enemy_id"] = enemy_id
	return state


func _blank_actor(id: String, actor_name: String, side: String, class_id: String, sprite: String) -> Dictionary:
	return {
		"id": id,
		"name": actor_name,
		"side": side,
		"class_id": class_id,
		"sprite": sprite,
		"hp": 1,
		"hp_max": 1,
		"mp": 0,
		"mp_max": 0,
		"speed": 8,
		"gauge": 0.0,
		"ready": false,
		"alive": true,
		"hex": null,
		"boons": [],
		"burn": null,
		"glower": false,
		"image": 0,
		"redirect_owner": "",
		"pending": null,
		"form": "",
		"form_stamina": 0,
		"form_stamina_max": 0,
		"form_fills": 0,
		"stun": 0,
		"inventory": [],
		"is_decoy": false,
		"owner": "",
		"ai": "player",
		"polymorph_ok": false,
		"steal_rows": [],
		"steal_lock": false,
		"smoke": false,
		"opened": false,
		"ai_step": 0,
		"hex_step": 0,
		"enemy_id": "",
	}


func advance(state: Dictionary, delta: float) -> Array:
	var events: Array = []
	if str(state["phase"]) != "fight":
		return events
	if str(state["waiting_on"]) != "":
		return events
	var rate := float(data["combat"]["gauge_rate"])
	for id in state["combatants"].keys():
		var actor: Dictionary = state["combatants"][id]
		if not bool(actor["alive"]) or bool(actor["ready"]):
			continue
		actor["gauge"] = float(actor["gauge"]) + _speed_of(actor) * rate * delta
	var guard := 0
	while str(state["phase"]) == "fight" and str(state["waiting_on"]) == "" and guard < 16:
		guard += 1
		var ready: Array = []
		for id in state["combatants"].keys():
			var actor: Dictionary = state["combatants"][id]
			if bool(actor["alive"]) and float(actor["gauge"]) >= 100.0 and not bool(actor["ready"]):
				ready.append(id)
		if ready.is_empty():
			break
		ready.sort_custom(func(a, b):
			var ca: Dictionary = state["combatants"][a]
			var cb: Dictionary = state["combatants"][b]
			var pa := 0 if str(ca["side"]) == "party" else 1
			var pb := 0 if str(cb["side"]) == "party" else 1
			if pa != pb:
				return pa < pb
			return float(ca["gauge"]) > float(cb["gauge"])
		)
		events.append_array(_on_gauge_full(state, str(ready[0])))
	return events


func _speed_of(actor: Dictionary) -> float:
	var speed := float(actor["speed"])
	var hex = actor.get("hex")
	if hex is Dictionary and str(hex.get("kind", "")) == "slow":
		speed *= 0.5
	for boon in actor["boons"]:
		if str((boon as Dictionary).get("id", "")) == "ash_rush":
			speed *= 1.5
	return speed


func _on_gauge_full(state: Dictionary, id: String) -> Array:
	var events: Array = []
	var actor: Dictionary = state["combatants"][id]
	actor["ready"] = true
	actor["gauge"] = 100.0
	if actor.get("pending") is Dictionary:
		var pending: Dictionary = actor["pending"]
		actor["pending"] = null
		_spend(actor)
		var charged: Dictionary = data["abilities"][str(pending["ability"])]
		var charged_targets: Array = pending.get("targets", [])
		for tid in charged_targets:
			if not state["combatants"].has(str(tid)):
				continue
			if not bool(state["combatants"][str(tid)]["alive"]):
				continue
			events.append_array(_apply_hit(state, id, str(tid), _ability_amount(charged), true, str(charged.get("element", "")), str(charged["name"])))
		_after_fill(state, actor, events)
		_check_end(state, events)
		return events
	if actor.get("burn") is Dictionary:
		var burn: Dictionary = actor["burn"]
		var tick := int(burn["amount"])
		var source := str(burn.get("source", ""))
		events.append_array(_apply_hit(state, source, id, tick, false, "fire", "Burn"))
		burn["ticks"] = int(burn["ticks"]) - 1
		if int(burn["ticks"]) <= 0:
			actor["burn"] = null
			_log(state, events, "Burn on %s ends." % str(actor["name"]))
		if not bool(actor["alive"]):
			_spend(actor)
			_check_end(state, events)
			return events
	if int(actor["stun"]) > 0:
		actor["stun"] = int(actor["stun"]) - 1
		_log(state, events, "%s is stunned." % str(actor["name"]))
		_spend(actor)
		_decay_hex(state, actor, events)
		_check_end(state, events)
		return events
	if str(actor.get("form", "")) != "":
		# Polymorph silences the enemy: only its basic attack is legal.
		var basic_id := enemy_basic_attack(actor)
		var basic_targets: Array = []
		if basic_id != "":
			basic_targets = [_pick_party_target(state, actor)]
		if basic_id != "" and str(basic_targets[0]) != "":
			events.append_array(_resolve_ability(state, id, basic_id, basic_targets, {}))
		actor["form_fills"] = int(actor["form_fills"]) - 1
		if int(actor["form_fills"]) <= 0:
			_end_form(state, actor, events, false)
		_spend(actor)
		_decay_hex(state, actor, events)
		_check_end(state, events)
		return events
	if str(actor["ai"]) == "player" and not bool(actor["is_decoy"]):
		state["waiting_on"] = id
		events.append({"type": "ready", "id": id})
		return events
	var intent := _enemy_intent(state, actor, events)
	_spend(actor)
	events.append_array(_resolve_ability(state, id, str(intent["ability"]), intent["targets"], intent["extra"]))
	_decay_hex(state, actor, events)
	_check_end(state, events)
	return events


func _enemy_intent(state: Dictionary, actor: Dictionary, events: Array) -> Dictionary:
	if bool(actor["is_decoy"]):
		_log(state, events, "Image braces.")
		return {"ability": "brace", "targets": [], "extra": {}}
	var foe: Dictionary = data["enemies"][str(actor["enemy_id"])]
	var ability_id: String
	if not bool(actor["opened"]):
		actor["opened"] = true
		ability_id = str(foe["ai_opening"])
	else:
		var cycle: Array = foe["ai_cycle"]
		var step := int(actor["ai_step"])
		ability_id = str(cycle[step % cycle.size()])
		actor["ai_step"] = step + 1
	var ability: Dictionary = data["abilities"][ability_id]
	if bool(ability.get("spell", false)) and _silenced(actor):
		_log(state, events, "Silence blocks %s." % str(ability["name"]))
		ability_id = "strike"
		ability = data["abilities"]["strike"]
	var targets: Array = []
	var extra := {}
	if ability_id == "ash_hex":
		var kinds := ["slow", "silence", "blind"]
		var step_hex := int(actor["hex_step"])
		extra["hex"] = str(kinds[step_hex % kinds.size()])
		actor["hex_step"] = step_hex + 1
	var kind := str(ability["target"])
	if kind == "all_allies" or (bool(ability.get("area", false)) and kind != "one_enemy"):
		targets = _living(state, "party")
	elif kind == "one_ally":
		targets = [_pick_party_target(state, actor)]
	return {"ability": ability_id, "targets": targets, "extra": extra}


func _pick_party_target(state: Dictionary, actor: Dictionary) -> String:
	var allies := _living(state, "party")
	if allies.is_empty():
		return ""
	if bool(actor.get("smoke", false)):
		actor["smoke"] = false
		return str(allies[_rng_int(state, allies.size())])
	for ally_id in allies:
		var ally: Dictionary = state["combatants"][ally_id]
		if not bool(ally["is_decoy"]):
			return str(ally_id)
	return str(allies[0])


func act(state: Dictionary, actor_id: String, ability_id: String, targets: Array, extra: Dictionary) -> Dictionary:
	var events: Array = []
	if str(state["phase"]) != "fight":
		return {"ok": false, "error": "The fight is over.", "events": events}
	if not state["combatants"].has(actor_id):
		return {"ok": false, "error": "Unknown combatant.", "events": events}
	if str(state["waiting_on"]) != actor_id and ability_id != "run":
		return {"ok": false, "error": "It is not your gauge.", "events": events}
	var actor: Dictionary = state["combatants"][actor_id]
	if not data["abilities"].has(ability_id):
		return {"ok": false, "error": "Unknown ability.", "events": events}
	var ability: Dictionary = data["abilities"][ability_id]
	if not _actor_may_use(actor, ability_id):
		return {"ok": false, "error": "That action is not yours.", "events": events}
	if bool(ability.get("spell", false)) and _silenced(actor):
		_log(state, events, "Silence blocks %s." % str(ability["name"]))
		return {"ok": false, "error": "Silenced.", "events": events}
	if int(actor["mp"]) < int(ability.get("mp", 0)):
		return {"ok": false, "error": "Not enough MP.", "events": events}
	var check := _precheck(state, actor, ability_id, targets, extra)
	if not bool(check["ok"]):
		return {"ok": false, "error": str(check["error"]), "events": events}
	actor["mp"] = int(actor["mp"]) - int(ability.get("mp", 0))
	_spend(actor)
	state["waiting_on"] = ""
	events.append_array(_resolve_ability(state, actor_id, ability_id, targets, extra))
	_decay_hex(state, actor, events)
	_check_end(state, events)
	return {"ok": true, "error": "", "events": events}


func _actor_may_use(actor: Dictionary, ability_id: String) -> bool:
	if ability_id == "wait" or ability_id == "run":
		return true
	if str(actor["class_id"]) == "":
		return false
	var cls: Dictionary = data["classes"][str(actor["class_id"])]
	return (cls["abilities"] as Array).has(ability_id)


func _precheck(state: Dictionary, actor: Dictionary, ability_id: String, targets: Array, extra: Dictionary) -> Dictionary:
	var ability: Dictionary = data["abilities"][ability_id]
	var kind := str(ability["target"])
	if ability_id == "polymorph":
		if targets.is_empty() or not state["combatants"].has(str(targets[0])):
			return {"ok": false, "error": "No target."}
		var target: Dictionary = state["combatants"][str(targets[0])]
		if str(target["side"]) != "enemy" or bool(target["is_decoy"]) or not bool(target.get("polymorph_ok", false)):
			return {"ok": false, "error": "That cannot be polymorphed."}
	if ability_id == "redirect":
		if _decoys_of(state, str(actor["id"])).is_empty():
			return {"ok": false, "error": "Redirect needs a decoy. The gauge is not spent."}
	if ability_id == "double" or ability_id == "echo":
		if _decoys_of(state, str(actor["id"])).size() >= amount("decoy_max"):
			return {"ok": false, "error": "No empty decoy slot."}
	if ability_id == "use":
		var index := int(extra.get("item_index", -1))
		var bag: Array = actor["inventory"]
		if index < 0 or index >= bag.size():
			return {"ok": false, "error": "No item."}
	if ability_id == "hex" or ability_id == "ash_hex":
		var choice := str(extra.get("hex", ""))
		if choice != "slow" and choice != "silence" and choice != "blind":
			return {"ok": false, "error": "Pick Slow, Silence, or Blind."}
	if kind == "one_enemy" or kind == "pack" or kind == "other" or kind == "one_ally":
		if targets.is_empty():
			return {"ok": false, "error": "Pick a target."}
		var tid := str(targets[0])
		if not _is_legal_target(state, actor, ability_id, tid):
			return {"ok": false, "error": "Illegal target."}
	return {"ok": true, "error": ""}


func legal_targets(state: Dictionary, actor_id: String, ability_id: String) -> Array:
	var actor: Dictionary = state["combatants"][actor_id]
	var out: Array = []
	for id in state["combatants"].keys():
		if _is_legal_target(state, actor, ability_id, str(id)):
			out.append(str(id))
	return out


func _is_legal_target(state: Dictionary, actor: Dictionary, ability_id: String, target_id: String) -> bool:
	if not state["combatants"].has(target_id):
		return false
	var target: Dictionary = state["combatants"][target_id]
	if not bool(target["alive"]):
		return false
	var ability: Dictionary = data["abilities"][ability_id]
	var kind := str(ability["target"])
	match kind:
		"one_enemy", "pack":
			return str(target["side"]) == "enemy" and not bool(target["is_decoy"])
		"one_ally":
			return str(target["side"]) == "party"
		"other":
			return target_id != str(actor["id"])
		"self":
			return target_id == str(actor["id"])
		_:
			return false


func _resolve_ability(state: Dictionary, actor_id: String, ability_id: String, targets: Array, extra: Dictionary) -> Array:
	var events: Array = []
	var ability: Dictionary = data["abilities"][ability_id]
	var actor: Dictionary = state["combatants"][actor_id]
	var resolve := str(ability["resolve"])
	match resolve:
		"damage":
			var ids := _expand_targets(state, ability, targets)
			for tid in ids:
				events.append_array(_apply_hit(state, actor_id, str(tid), _ability_amount(ability), bool(ability.get("area", false)), str(ability.get("element", "")), str(ability["name"])))
		"charge":
			actor["pending"] = {"ability": ability_id, "targets": _living(state, "enemy")}
			_log(state, events, "%s begins Conflagration. It lands on the next gauge." % str(actor["name"]))
			events.append({"type": "charge", "id": actor_id})
		"burn":
			if targets.is_empty():
				_tag_ability(events, ability_id)
				return events
			var target: Dictionary = state["combatants"][str(targets[0])]
			target["burn"] = {"ticks": amount("kindle_ticks"), "amount": amount("kindle_tick"), "source": actor_id}
			_log(state, events, "%s kindles %s." % [str(actor["name"]), str(target["name"])])
			events.append({"type": "burn", "id": str(targets[0])})
		"hex":
			var tid := str(targets[0])
			var victim: Dictionary = state["combatants"][tid]
			var kind := str(extra.get("hex", "slow"))
			victim["hex"] = {"kind": kind, "fills": amount("hex_fills"), "blind_armed": kind == "blind"}
			_log(state, events, "%s hexes %s with %s." % [str(actor["name"]), str(victim["name"]), kind])
			events.append({"type": "hex", "id": tid, "kind": kind})
		"dispel":
			var foe: Dictionary = state["combatants"][str(targets[0])]
			if (foe["boons"] as Array).is_empty():
				_log(state, events, "Dispel finds no boon on %s." % str(foe["name"]))
			else:
				var boon: Dictionary = (foe["boons"] as Array).pop_front()
				_log(state, events, "Dispel removes %s from %s." % [str(boon.get("name", "a boon")), str(foe["name"])])
			events.append({"type": "dispel", "id": str(targets[0])})
		"polymorph":
			events.append_array(_cast_polymorph(state, actor, state["combatants"][str(targets[0])]))
		"glower":
			var marked: Dictionary = state["combatants"][str(targets[0])]
			marked["glower"] = true
			_log(state, events, "%s glowers at %s." % [str(actor["name"]), str(marked["name"])])
			events.append({"type": "glower", "id": str(targets[0])})
		"unhex":
			var ally: Dictionary = state["combatants"][str(targets[0])]
			if ally.get("hex") == null:
				_log(state, events, "%s has no hex." % str(ally["name"]))
			else:
				ally["hex"] = null
				_log(state, events, "Unhex clears %s." % str(ally["name"]))
			events.append({"type": "unhex", "id": str(targets[0])})
		"image":
			actor["image"] = amount("image_charges")
			_log(state, events, "%s splits the light. Image has %d charges." % [str(actor["name"]), amount("image_charges")])
			events.append({"type": "image", "id": actor_id, "charges": amount("image_charges")})
		"double":
			events.append_array(_spawn_decoy(state, actor, str(actor["sprite"]), str(actor["id"])))
		"echo":
			var source: Dictionary = state["combatants"][str(targets[0])]
			events.append_array(_spawn_decoy(state, actor, _display_sprite(source), str(source["id"])))
		"redirect":
			var ward: Dictionary = state["combatants"][str(targets[0])]
			ward["redirect_owner"] = str(actor["id"])
			_log(state, events, "The next single-target hit on %s goes to an Image." % str(ward["name"]))
			events.append({"type": "redirect", "id": str(targets[0]), "owner": actor_id})
		"steal":
			events.append_array(_steal(state, actor, state["combatants"][str(targets[0])], float(data["combat"]["steal_chance"])))
		"mug":
			events.append_array(_apply_hit(state, actor_id, str(targets[0]), amount("mug"), false, "", "Mug"))
			if bool(state["combatants"][str(targets[0])]["alive"]):
				events.append_array(_steal(state, actor, state["combatants"][str(targets[0])], float(data["combat"]["mug_steal_chance"])))
		"use":
			events.append_array(_use_item(state, actor, int(extra.get("item_index", 0)), targets))
		"escape":
			if _rng_float(state) <= float(data["combat"]["flee_chance"]):
				state["phase"] = "escaped"
				state["waiting_on"] = ""
				_log(state, events, "%s slips away. Stolen items stay stolen." % str(actor["name"]))
				events.append({"type": "escape"})
			else:
				_log(state, events, "%s fails to escape." % str(actor["name"]))
		"run":
			state["phase"] = "escaped"
			state["waiting_on"] = ""
			_log(state, events, "%s runs from the fight." % str(actor["name"]))
			events.append({"type": "escape"})
		"wait":
			_log(state, events, "%s waits." % str(actor["name"]))
		_:
			_log(state, events, "Nothing happens.")
	_tag_ability(events, ability_id)
	return events


func _tag_ability(events: Array, ability_id: String) -> void:
	for event in events:
		if event is Dictionary and not (event as Dictionary).has("ability"):
			(event as Dictionary)["ability"] = ability_id


func _expand_targets(state: Dictionary, ability: Dictionary, targets: Array) -> Array:
	var kind := str(ability["target"])
	if kind == "all_enemies" or kind == "pack":
		if kind == "pack" and not targets.is_empty():
			var selected: Dictionary = state["combatants"][str(targets[0])]
			var pack := str(selected.get("pack", ""))
			if pack != "":
				var grouped: Array = []
				for id in _living(state, "enemy"):
					if str(state["combatants"][id].get("pack", "")) == pack:
						grouped.append(id)
				return grouped
		return _living(state, "enemy")
	if kind == "all_allies":
		return _living(state, "party")
	return targets


func _ability_amount(ability: Dictionary) -> int:
	if not ability.has("amount"):
		return 0
	return amount(str(ability["amount"]))


func _cast_polymorph(state: Dictionary, actor: Dictionary, target: Dictionary) -> Array:
	var events: Array = []
	var animals: Array = data["animals"]
	var animal := str(animals[_rng_int(state, animals.size())])
	target["form"] = animal
	# HP carries into the form. Polymorph does not refill or replace it.
	target["form_stamina"] = int(target["hp"])
	target["form_stamina_max"] = int(target["hp_max"])
	target["form_fills"] = amount("form_fills")
	_log(state, events, "%s becomes a %s. HP stays where it is." % [str(target["name"]), animal])
	events.append({"type": "form", "id": str(target["id"]), "animal": animal})
	return events


func _spawn_decoy(state: Dictionary, owner: Dictionary, sprite: String, source_id: String) -> Array:
	var events: Array = []
	var decoy_id := "image_%d" % int(state["next_id"])
	state["next_id"] = int(state["next_id"]) + 1
	var decoy := _blank_actor(decoy_id, "Image", "party", "", sprite)
	var hp := maxi(1, int(owner["hp_max"]) / amount("decoy_hp_divisor"))
	decoy["hp"] = hp
	decoy["hp_max"] = hp
	decoy["speed"] = maxi(1, int(owner["speed"]) / 2)
	decoy["is_decoy"] = true
	decoy["owner"] = str(owner["id"])
	decoy["ai"] = "decoy"
	decoy["sprite_source"] = source_id
	state["combatants"][decoy_id] = decoy
	_log(state, events, "An Image appears, wearing a copied sprite. It is not another person.")
	events.append({"type": "spawn", "id": decoy_id, "sprite": sprite, "owner": str(owner["id"])})
	return events


func _steal(state: Dictionary, thief: Dictionary, enemy: Dictionary, chance: float) -> Array:
	var events: Array = []
	if bool(enemy.get("steal_lock", false)):
		_log(state, events, "The steal row is locked.")
		return events
	enemy["steal_lock"] = true
	var roll := _rng_float(state)
	if roll > chance:
		enemy["steal_lock"] = false
		_log(state, events, "%s finds nothing to take." % str(thief["name"]))
		events.append({"type": "steal", "ok": false})
		return events
	var rows: Array = []
	var total := 0
	for row in enemy["steal_rows"]:
		if int((row as Dictionary)["count"]) > 0:
			rows.append(row)
			total += int((row as Dictionary)["weight"])
	if rows.is_empty() or total <= 0:
		enemy["steal_lock"] = false
		_log(state, events, "There is nothing left to steal.")
		events.append({"type": "steal", "ok": false})
		return events
	var pick := _rng_int(state, total)
	var chosen: Dictionary = rows[0]
	var cursor := 0
	for row in rows:
		cursor += int((row as Dictionary)["weight"])
		if pick < cursor:
			chosen = row
			break
	chosen["count"] = int(chosen["count"]) - 1
	var item_id := str(chosen["item_id"])
	(thief["inventory"] as Array).append(item_id)
	enemy["steal_lock"] = false
	var item_name := str(data["items"][item_id]["name"])
	_log(state, events, "%s steals a %s." % [str(thief["name"]), item_name])
	events.append({"type": "item", "id": str(thief["id"]), "item": item_id})
	return events


func _use_item(state: Dictionary, actor: Dictionary, index: int, targets: Array) -> Array:
	var events: Array = []
	var bag: Array = actor["inventory"]
	var item_id := str(bag[index])
	bag.remove_at(index)
	var item: Dictionary = data["items"][item_id]
	var effect := str(item["effect"])
	match effect:
		"damage":
			if not targets.is_empty():
				events.append_array(_apply_hit(state, str(actor["id"]), str(targets[0]), amount(str(item["amount"])), false, str(item.get("element", "")), str(item["name"])))
		"heal":
			if not targets.is_empty():
				var target: Dictionary = state["combatants"][str(targets[0])]
				var before := int(target["hp"])
				target["hp"] = mini(int(target["hp_max"]), before + amount(str(item["amount"])))
				_log(state, events, "%s recovers %d." % [str(target["name"]), int(target["hp"]) - before])
				events.append({"type": "heal", "id": str(targets[0]), "amount": int(target["hp"]) - before})
		"mp":
			if not targets.is_empty():
				var target: Dictionary = state["combatants"][str(targets[0])]
				var before := int(target["mp"])
				target["mp"] = mini(int(target["mp_max"]), before + amount(str(item["amount"])))
				_log(state, events, "%s recovers %d MP." % [str(target["name"]), int(target["mp"]) - before])
				events.append({"type": "mp", "id": str(targets[0]), "amount": int(target["mp"]) - before})
		"smoke":
			if not targets.is_empty():
				var target: Dictionary = state["combatants"][str(targets[0])]
				target["smoke"] = true
				_log(state, events, "Smoke clouds %s." % str(target["name"]))
				events.append({"type": "smoke", "id": str(targets[0])})
	return events


func _apply_hit(state: Dictionary, source_id: String, target_id: String, raw_amount: int, is_area: bool, element: String, label: String) -> Array:
	var events: Array = []
	if target_id == "" or not state["combatants"].has(target_id):
		return events
	var source: Dictionary = state["combatants"][source_id] if state["combatants"].has(source_id) else {}
	var target: Dictionary = state["combatants"][target_id]
	if not source.is_empty() and not is_area:
		var hex = source.get("hex")
		if hex is Dictionary and str(hex.get("kind", "")) == "blind" and bool(hex.get("blind_armed", false)):
			hex["blind_armed"] = false
			_log(state, events, "Blind: %s misses." % label)
			events.append({"type": "miss", "id": target_id, "reason": "blind"})
			return events
	if not is_area and str(target.get("redirect_owner", "")) != "":
		var owner_id := str(target["redirect_owner"])
		var decoys := _decoys_of(state, owner_id)
		target["redirect_owner"] = ""
		if not decoys.is_empty():
			var bounced := str(decoys[0])
			_log(state, events, "Redirect: %s was aimed at %s and hits Image." % [label, str(target["name"])])
			events.append_array(_apply_hit(state, source_id, bounced, raw_amount, false, element, label))
			return events
	if not is_area and int(target.get("image", 0)) > 0 and raw_amount > 0:
		target["image"] = int(target["image"]) - 1
		_log(state, events, "Image absorbs %s. %d charges remain." % [label, int(target["image"])])
		events.append({"type": "miss", "id": target_id, "reason": "image"})
		return events
	var dealt := raw_amount
	if bool(target.get("glower", false)) and dealt > 0:
		dealt = int((float(dealt) * 3.0) / 2.0)
		target["glower"] = false
		_log(state, events, "Glower swells the blow to %d." % dealt)
	var before := int(target["hp"])
	target["hp"] = before - dealt
	_log(state, events, "%s hits %s for %d." % [label, str(target["name"]), dealt])
	events.append({"type": "damage", "id": target_id, "amount": dealt, "element": element, "label": label})
	if dealt > 0 and target.get("pending") is Dictionary:
		target["pending"] = null
		_log(state, events, "Conflagration fizzles. The MP stays spent.")
		events.append({"type": "fizzle", "id": target_id})
	if str(target.get("form", "")) != "":
		target["form_stamina"] = maxi(int(target["hp"]), 0)
	if int(target["hp"]) <= 0:
		_kill(state, target, events)
	return events


func _end_form(state: Dictionary, actor: Dictionary, events: Array, stunned: bool) -> void:
	if not bool(actor.get("alive", false)) or int(actor.get("hp", 0)) <= 0:
		actor["form"] = ""
		actor["form_stamina"] = 0
		actor["form_fills"] = 0
		actor["alive"] = false
		actor["hp"] = 0
		return
	var was := str(actor.get("form", ""))
	actor["form"] = ""
	actor["form_stamina"] = 0
	actor["form_fills"] = 0
	# HP carries out of the form. Do not refill it.
	if stunned:
		actor["stun"] = 1
		_log(state, events, "The %s bursts. %s is stunned." % [was, str(actor["name"])])
	else:
		_log(state, events, "The %s fades. %s is back, and is not stunned." % [was, str(actor["name"])])
	events.append({"type": "unform", "id": str(actor["id"]), "stunned": stunned})


func _kill(state: Dictionary, actor: Dictionary, events: Array) -> void:
	if not bool(actor["alive"]):
		return
	actor["alive"] = false
	actor["hp"] = 0
	actor["ready"] = false
	actor["pending"] = null
	actor["form"] = ""
	actor["form_stamina"] = 0
	actor["form_fills"] = 0
	_log(state, events, "%s falls." % str(actor["name"]))
	events.append({"type": "down", "id": str(actor["id"])})
	if not bool(actor["is_decoy"]):
		for decoy_id in _decoys_of(state, str(actor["id"])):
			var decoy: Dictionary = state["combatants"][decoy_id]
			if bool(decoy["alive"]):
				decoy["alive"] = false
				decoy["hp"] = 0
				_log(state, events, "Image fades with its caster.")
				events.append({"type": "down", "id": decoy_id})


func _decay_hex(state: Dictionary, actor: Dictionary, events: Array) -> void:
	var hex = actor.get("hex")
	if not (hex is Dictionary):
		return
	hex["fills"] = int(hex["fills"]) - 1
	if int(hex["fills"]) <= 0:
		actor["hex"] = null
		_log(state, events, "The hex on %s ends." % str(actor["name"]))
		events.append({"type": "hex_end", "id": str(actor["id"])})


func _after_fill(state: Dictionary, actor: Dictionary, events: Array) -> void:
	_decay_hex(state, actor, events)


func _check_end(state: Dictionary, events: Array) -> void:
	if str(state["phase"]) != "fight":
		return
	var party_alive := false
	var enemy_alive := false
	for id in state["combatants"].keys():
		var actor: Dictionary = state["combatants"][id]
		if not bool(actor["alive"]) or bool(actor["is_decoy"]):
			continue
		if str(actor["side"]) == "party":
			party_alive = true
		elif str(actor["side"]) == "enemy":
			enemy_alive = true
	if not enemy_alive:
		state["phase"] = "victory"
		state["waiting_on"] = ""
		_log(state, events, "The wastes go quiet.")
		events.append({"type": "victory"})
	elif not party_alive:
		state["phase"] = "defeat"
		state["waiting_on"] = ""
		_log(state, events, "You fall in the ash.")
		events.append({"type": "defeat"})


func _decoys_of(state: Dictionary, owner_id: String) -> Array:
	var found: Array = []
	for id in state["combatants"].keys():
		var actor: Dictionary = state["combatants"][id]
		if bool(actor["alive"]) and bool(actor["is_decoy"]) and str(actor["owner"]) == owner_id:
			found.append(str(id))
	return found


func _living(state: Dictionary, side: String) -> Array:
	var found: Array = []
	for id in state["combatants"].keys():
		var actor: Dictionary = state["combatants"][id]
		if not bool(actor["alive"]):
			continue
		if side == "enemy" and (str(actor["side"]) != "enemy" or bool(actor["is_decoy"])):
			continue
		if side == "party" and str(actor["side"]) != "party":
			continue
		if side != "enemy" and side != "party" and str(actor["side"]) != side:
			continue
		found.append(str(id))
	return found


func _display_sprite(actor: Dictionary) -> String:
	if str(actor.get("form", "")) != "":
		return str(actor["form"])
	return str(actor["sprite"])


func display_sprite(actor: Dictionary) -> String:
	return _display_sprite(actor)


## One HP pool. While polymorphed, that same HP is the polymorph HP.
func displayed_hp(actor: Dictionary) -> Dictionary:
	var kind := "original"
	if str(actor.get("form", "")) != "":
		kind = "polymorph"
	return {
		"current": int(actor.get("hp", 0)),
		"maximum": int(actor.get("hp_max", 0)),
		"kind": kind,
		"bars": 1,
	}


func fight_status_line(actor: Dictionary) -> String:
	var shown: Dictionary = displayed_hp(actor)
	var form := ""
	if str(actor.get("form", "")) != "":
		form = "  %s" % str(actor["form"])
	var hex := ""
	if actor.get("hex") is Dictionary:
		hex = "  %s" % str(actor["hex"]["kind"])
	return "%s  %d/%d  MP %d%s%s" % [
		str(actor["name"]),
		int(shown["current"]),
		int(shown["maximum"]),
		int(actor.get("mp", 0)),
		form,
		hex,
	]


func enemy_basic_attack(actor: Dictionary) -> String:
	var enemy_id := str(actor.get("enemy_id", ""))
	if enemy_id == "" or not data.get("enemies", {}).has(enemy_id):
		return ""
	var foe: Dictionary = data["enemies"][enemy_id]
	return str(foe.get("basic_attack", ""))


func _silenced(actor: Dictionary) -> bool:
	if str(actor.get("form", "")) != "":
		return true
	var hex = actor.get("hex")
	return hex is Dictionary and str(hex.get("kind", "")) == "silence"


func _spend(actor: Dictionary) -> void:
	actor["gauge"] = 0.0
	actor["ready"] = false


func _log(state: Dictionary, events: Array, text: String) -> void:
	(state["log"] as Array).append(text)
	events.append({"type": "log", "text": text})


func _rng(state: Dictionary) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	if int(state.get("rng_state", 0)) == 0:
		rng.seed = int(state["rng_seed"])
		state["rng_state"] = rng.state
	else:
		rng.state = int(state["rng_state"])
	return rng


func _rng_int(state: Dictionary, modulo: int) -> int:
	var rng := _rng(state)
	var value := int(rng.randi() % modulo) if modulo > 0 else 0
	state["rng_state"] = rng.state
	return value


func _rng_float(state: Dictionary) -> float:
	var rng := _rng(state)
	var value := rng.randf()
	state["rng_state"] = rng.state
	return value


func run_tests() -> PackedStringArray:
	var errors := PackedStringArray()
	_expect(errors, "cinder", _test_cinder_data())
	_expect(errors, "fleet", _test_fleet_walk())
	_expect(errors, "cinder hit", _test_cinder_hit())
	_expect(errors, "basic attacks", _test_basic_attacks())
	_expect(errors, "mp and silence", _test_mp_and_silence())
	_expect(errors, "wildfire", _test_wildfire())
	_expect(errors, "conflagration", _test_conflagration())
	_expect(errors, "kindle", _test_kindle())
	_expect(errors, "polymorph", _test_polymorph())
	_expect(errors, "polymorph display and silence", _test_polymorph_display_and_silence())
	_expect(errors, "polymorph hp carry", _test_polymorph_hp_carry())
	_expect(errors, "witch kit", _test_witch_kit())
	_expect(errors, "images", _test_images())
	_expect(errors, "steal", _test_steal())
	_expect(errors, "classes", _test_each_class())
	_expect(errors, "escape keeps hp", _test_escape_keeps_hp())
	_expect(errors, "run keeps hp", _test_run_keeps_hp())
	_expect(errors, "ash rat", _test_ash_rat())
	_expect(errors, "enemy levels", _test_enemy_levels())
	return errors


func _expect(errors: PackedStringArray, name: String, problem: String) -> void:
	if problem != "":
		errors.append("%s: %s" % [name, problem])
		print("FAIL ", name, " ", problem)
	else:
		print("ok ", name)


func _fill(state: Dictionary) -> String:
	var guard := 0
	while str(state["waiting_on"]) == "" and str(state["phase"]) == "fight" and guard < 30:
		advance(state, 3.0)
		guard += 1
	if str(state["waiting_on"]) == "":
		return "gauge never readied the hero"
	return ""


func _test_enemy_levels() -> String:
	var rat := int(data["enemies"]["ash_rat"]["level"])
	var scavenger := int(data["enemies"]["ash_scavenger"]["level"])
	if rat != 1:
		return "ash rat is not level 1"
	if scavenger != 2:
		return "ash scavenger is not slightly higher"
	return ""


func _test_ash_rat() -> String:
	var rat: Dictionary = data["enemies"]["ash_rat"]
	if int(rat["level"]) != 1:
		return "level"
	if int(rat["hp"]) > 36 or int(rat["speed"]) >= int(data["classes"]["fire_mage"]["speed"]):
		return "not weak"
	if not (rat["boons"] as Array).is_empty():
		return "has a boon"
	if str(rat["ai_opening"]) != "bite":
		return "opening is not bite"
	for step in rat["ai_cycle"]:
		if str(step) != "bite":
			return "cycle is not only bite"
	var bite: Dictionary = data["abilities"]["bite"]
	if str(bite["resolve"]) != "damage" or bool(bite.get("spell", false)) or bool(bite.get("area", false)):
		return "bite is not a plain hit"
	var state := new_encounter("DJCB", "fire_mage", [], 40, -1, -1, "ash_rat")
	if str(state["combatants"]["scavenger"]["enemy_id"]) != "ash_rat":
		return "fight did not use the rat"
	if int(state["combatants"]["scavenger"]["hp"]) != 32:
		return "rat hp"
	if not (state["combatants"]["scavenger"]["boons"] as Array).is_empty():
		return "rat entered with a boon"
	return ""


func _test_escape_keeps_hp() -> String:
	var state := new_encounter("DJCB", "thief", [], 21, 40)
	if int(state["combatants"]["hero"]["hp"]) != 40:
		return "fled hp did not enter the next fight"
	if int(state["combatants"]["hero"]["hp_max"]) != int(data["classes"]["thief"]["hp"]):
		return "max hp changed"
	state["combatants"]["scavenger"]["speed"] = 0
	_apply_hit(state, "scavenger", "hero", 7, false, "", "Bite")
	var wounded := int(state["combatants"]["hero"]["hp"])
	if wounded != 33:
		return "setup hit %d" % wounded
	var guard := 0
	while str(state["phase"]) == "fight" and guard < 12:
		state["waiting_on"] = "hero"
		state["combatants"]["hero"]["ready"] = true
		state["combatants"]["hero"]["gauge"] = 100.0
		act(state, "hero", "escape", [], {})
		guard += 1
	if str(state["phase"]) != "escaped":
		return "escape never succeeded"
	if int(state["combatants"]["hero"]["hp"]) != wounded:
		return "escape healed"
	var again := new_encounter("DJCB", "thief", [], 22, wounded)
	if int(again["combatants"]["hero"]["hp"]) != wounded:
		return "next fight healed the escape"
	return ""


func _test_run_keeps_hp() -> String:
	var state := new_encounter("DJCB", "fire_mage", [], 41, 50)
	if int(state["combatants"]["hero"]["hp"]) != 50:
		return "run did not keep the entered hp"
	state["waiting_on"] = ""
	var result: Dictionary = act(state, "hero", "run", [], {})
	if not bool(result["ok"]):
		return str(result["error"])
	if str(state["phase"]) != "escaped":
		return "run did not leave"
	if int(state["combatants"]["hero"]["hp"]) != 50:
		return "run healed"
	return ""


func _test_cinder_data() -> String:
	var cinder: Dictionary = data["abilities"]["cinder"]
	if int(cinder["mp"]) != 0:
		return "mp is not 0"
	if bool(cinder.get("staff", true)):
		return "staff must be false"
	if str(cinder.get("presentation", "")) != "finger_snap":
		return "presentation is not a finger snap"
	if amount("cinder") * 3 != amount("fire"):
		return "cinder is not a third of fire"
	if amount("wildfire") * 2 != amount("fire"):
		return "wildfire is not half of fire"
	if amount("kindle_tick") * 4 != amount("fire"):
		return "kindle tick is not a quarter of fire"
	if not (data["animals"] as Array).has("toad"):
		return "animal table missing"
	return ""


func _test_fleet_walk() -> String:
	var mage: Dictionary = data["classes"]["fire_mage"]
	var thief: Dictionary = data["classes"]["thief"]
	if int(thief["map_speed"]) != int(mage["map_speed"]):
		return "thief walk speed differs"
	if int(thief["speed"]) != int(mage["speed"]) * 2:
		return "fleet is not double the mage gauge"
	return ""


func _test_cinder_hit() -> String:
	var state := new_encounter("DJCB", "fire_mage", [], 1)
	var problem := _fill(state)
	if problem != "":
		return problem
	var before := int(state["combatants"]["scavenger"]["hp"])
	var mp_before := int(state["combatants"]["hero"]["mp"])
	var result := act(state, "hero", "cinder", ["scavenger"], {})
	if not bool(result["ok"]):
		return str(result["error"])
	if int(state["combatants"]["hero"]["mp"]) != mp_before:
		return "cinder spent mp"
	if before - int(state["combatants"]["scavenger"]["hp"]) != amount("cinder"):
		return "cinder damage %d" % (before - int(state["combatants"]["scavenger"]["hp"]))
	return ""


func _test_basic_attacks() -> String:
	var expected := {
		"fire_mage": "cinder",
		"witch": "cat",
		"illusionist": "clone",
		"thief": "knife",
		"sorceress": "spark",
		"voidling": "wisp",
	}
	for class_id in expected.keys():
		var cls: Dictionary = data["classes"][class_id]
		var ability_id := str(cls.get("basic_attack", ""))
		if ability_id != str(expected[class_id]):
			return "%s basic is %s" % [class_id, ability_id]
		if not (cls["abilities"] as Array).has(ability_id):
			return "%s basic is missing from the battle list" % class_id
		var ability: Dictionary = data["abilities"][ability_id]
		if not bool(ability.get("basic", false)):
			return "%s is not marked as the basic attack" % ability_id
		if int(ability.get("mp", -1)) != 0:
			return "%s costs mp" % ability_id
		if str(ability.get("resolve", "")) != "damage":
			return "%s is not a damage attack" % ability_id
		var state := new_encounter("DJCB", class_id, [], 50)
		if _fill(state) != "":
			return "%s never readied" % class_id
		var mp_before := int(state["combatants"]["hero"]["mp"])
		var before := int(state["combatants"]["scavenger"]["hp"])
		var result := act(state, "hero", ability_id, ["scavenger"], {})
		if not bool(result["ok"]):
			return "%s %s" % [ability_id, str(result["error"])]
		if int(state["combatants"]["hero"]["mp"]) != mp_before:
			return "%s spent mp" % ability_id
		if before - int(state["combatants"]["scavenger"]["hp"]) != amount("cinder"):
			return "%s damage" % ability_id
	if str(data["abilities"]["cinder"].get("presentation", "")) != "finger_snap":
		return "cinder is not a finger snap"
	return ""


func _test_mp_and_silence() -> String:
	var state := new_encounter("DJCB", "fire_mage", [], 2)
	if _fill(state) != "":
		return "no ready"
	state["combatants"]["hero"]["mp"] = 0
	var gauge := float(state["combatants"]["hero"]["gauge"])
	var refused := act(state, "hero", "fire", ["scavenger"], {})
	if bool(refused["ok"]):
		return "fire should refuse at 0 mp"
	if float(state["combatants"]["hero"]["gauge"]) != gauge:
		return "refused fire spent the gauge"
	var snapped := act(state, "hero", "cinder", ["scavenger"], {})
	if not bool(snapped["ok"]):
		return "cinder should work at 0 mp"
	state = new_encounter("DJCB", "fire_mage", [], 3)
	_fill(state)
	state["combatants"]["hero"]["hex"] = {"kind": "silence", "fills": 3, "blind_armed": false}
	gauge = float(state["combatants"]["hero"]["gauge"])
	refused = act(state, "hero", "fire", ["scavenger"], {})
	if bool(refused["ok"]):
		return "silence should block fire"
	if float(state["combatants"]["hero"]["gauge"]) != gauge:
		return "silence spent the gauge"
	snapped = act(state, "hero", "cinder", ["scavenger"], {})
	if not bool(snapped["ok"]):
		return "silence should not block the finger snap"
	var outside := act(state, "hero", "fire", ["bystander"], {})
	if bool(outside["ok"]):
		return "bystander was a legal target"
	return ""


func _test_wildfire() -> String:
	var state := new_encounter("DJCB", "fire_mage", [], 4)
	_fill(state)
	var before := int(state["combatants"]["scavenger"]["hp"])
	var result := act(state, "hero", "wildfire", ["scavenger"], {})
	if not bool(result["ok"]):
		return str(result["error"])
	if before - int(state["combatants"]["scavenger"]["hp"]) != amount("wildfire"):
		return "wildfire damage wrong"
	return ""


func _ready_hero(state: Dictionary) -> void:
	state["waiting_on"] = "hero"
	state["combatants"]["hero"]["ready"] = true
	state["combatants"]["hero"]["gauge"] = 100.0
	state["combatants"]["scavenger"]["speed"] = 0
	state["combatants"]["scavenger"]["gauge"] = 0.0
	state["combatants"]["scavenger"]["ready"] = false


func _test_conflagration() -> String:
	var state := new_encounter("DJCB", "fire_mage", [], 5)
	_ready_hero(state)
	var mp := int(state["combatants"]["hero"]["mp"])
	var result := act(state, "hero", "conflagration", [], {})
	if not bool(result["ok"]):
		return str(result["error"])
	if state["combatants"]["hero"].get("pending") == null:
		return "no pending charge"
	var spent := mp - int(data["abilities"]["conflagration"]["mp"])
	if int(state["combatants"]["hero"]["mp"]) != spent:
		return "mp was not spent on commit"
	var hp := int(state["combatants"]["scavenger"]["hp"])
	advance(state, 5.0)
	if state["combatants"]["hero"].get("pending") != null:
		return "charge did not resolve on the next gauge"
	if hp - int(state["combatants"]["scavenger"]["hp"]) != amount("conflagration"):
		return "conflagration damage missing"
	state = new_encounter("DJCB", "fire_mage", [], 6)
	_ready_hero(state)
	result = act(state, "hero", "conflagration", [], {})
	if not bool(result["ok"]):
		return "second charge refused"
	var foe_hp := int(state["combatants"]["scavenger"]["hp"])
	var mp_after := int(state["combatants"]["hero"]["mp"])
	_apply_hit(state, "scavenger", "hero", amount("strike"), false, "", "Strike")
	if state["combatants"]["hero"].get("pending") != null:
		return "damage did not cancel the charge"
	if int(state["combatants"]["hero"]["mp"]) != mp_after:
		return "cancel refunded the MP"
	if int(state["combatants"]["scavenger"]["hp"]) != foe_hp:
		return "cancelled spell still dealt damage"
	return ""


func _test_kindle() -> String:
	var state := new_encounter("DJCB", "fire_mage", [], 7)
	_fill(state)
	var result := act(state, "hero", "kindle", ["scavenger"], {})
	if not bool(result["ok"]):
		return str(result["error"])
	state["combatants"]["hero"]["speed"] = 0
	state["waiting_on"] = ""
	var burns := 0
	for _i in 8:
		state["combatants"]["scavenger"]["gauge"] = 100.0
		state["combatants"]["scavenger"]["ready"] = false
		advance(state, 0.0)
		burns = 0
		for line in state["log"]:
			if str(line).begins_with("Burn hits"):
				burns += 1
		if state["combatants"]["scavenger"].get("burn") == null and burns >= 4:
			break
	if burns < 4:
		return "burn ticked %d" % burns
	if state["combatants"]["scavenger"].get("burn") != null:
		return "burn did not end"
	return ""


func _test_polymorph() -> String:
	var seen := {}
	for seed_value in 40:
		var state := new_encounter("DJCB", "witch", [], 100 + seed_value)
		_fill(state)
		var result := act(state, "hero", "polymorph", ["scavenger"], {})
		if not bool(result["ok"]):
			return str(result["error"])
		var form := str(state["combatants"]["scavenger"]["form"])
		if not (data["animals"] as Array).has(form):
			return "animal outside the table"
		seen[form] = true
		if int(state["combatants"]["scavenger"]["hp"]) != int(state["combatants"]["scavenger"]["hp_max"]):
			return "polymorph reset hp"
	if seen.size() < 5:
		return "rolls missed an animal: %d" % seen.size()
	var state := new_encounter("DJCB", "witch", [], 9)
	_fill(state)
	var real_hp := int(state["combatants"]["scavenger"]["hp"])
	act(state, "hero", "polymorph", ["scavenger"], {})
	# Force three basic attacks by readying only the enemy.
	state["combatants"]["hero"]["speed"] = 0
	state["waiting_on"] = ""
	for _i in 3:
		state["combatants"]["scavenger"]["gauge"] = 100.0
		state["combatants"]["scavenger"]["ready"] = false
		advance(state, 0.0)
	if int(state["combatants"]["scavenger"]["hp"]) != real_hp:
		return "basic attacks came off real hp"
	if str(state["combatants"]["scavenger"]["form"]) != "":
		return "form did not end after three fills"
	if int(state["combatants"]["scavenger"]["stun"]) != 0:
		return "timeout form stunned"
	state = new_encounter("DJCB", "witch", [], 12)
	_fill(state)
	act(state, "hero", "polymorph", ["scavenger"], {})
	_apply_hit(state, "hero", "scavenger", 24, false, "", "Fire")
	if str(state["combatants"]["scavenger"]["form"]) == "":
		return "nonlethal hit ended the form"
	if int(state["combatants"]["scavenger"]["hp"]) != int(state["combatants"]["scavenger"]["hp_max"]) - 24:
		return "polymorph hit did not carry onto hp"
	if not bool(state["combatants"]["scavenger"]["alive"]):
		return "nonlethal polymorph hit killed"
	state = new_encounter("DJCB", "witch", [], 13)
	_fill(state)
	state["combatants"]["scavenger"]["polymorph_ok"] = false
	var gauge := float(state["combatants"]["hero"]["gauge"])
	var mp := int(state["combatants"]["hero"]["mp"])
	var refused := act(state, "hero", "polymorph", ["scavenger"], {})
	if bool(refused["ok"]):
		return "boss polymorph was accepted"
	if float(state["combatants"]["hero"]["gauge"]) != gauge or int(state["combatants"]["hero"]["mp"]) != mp:
		return "rejected polymorph spent a cost"
	return ""


func _hp_readout_count(line: String) -> int:
	var count := 0
	var from := 0
	while true:
		var slash := line.find("/", from)
		if slash < 0:
			return count
		count += 1
		from = slash + 1
	return count


func _polymorphed_action_ids(events: Array) -> Array:
	var ids: Array = []
	for event in events:
		if event is Dictionary and (event as Dictionary).has("ability"):
			var ability_id := str((event as Dictionary)["ability"])
			if ability_id != "" and not ids.has(ability_id):
				ids.append(ability_id)
	return ids


func _check_polymorph_target(enemy_id: String, seed_value: int) -> String:
	var foe: Dictionary = data["enemies"][enemy_id]
	if not bool(foe.get("polymorph", false)):
		return "%s is not a polymorph target" % enemy_id
	var basic_id := str(foe.get("basic_attack", ""))
	if basic_id == "" or not data["abilities"].has(basic_id):
		return "%s has no basic attack" % enemy_id
	var state := new_encounter("DJCB", "witch", [], seed_value, -1, -1, enemy_id)
	_fill(state)
	var before_line := fight_status_line(state["combatants"]["scavenger"])
	if _hp_readout_count(before_line) != 1:
		return "%s started with %d HP readouts: %s" % [enemy_id, _hp_readout_count(before_line), before_line]
	var original_hp := int(state["combatants"]["scavenger"]["hp"])
	var original_max := int(state["combatants"]["scavenger"]["hp_max"])
	var result := act(state, "hero", "polymorph", ["scavenger"], {})
	if not bool(result["ok"]):
		return "%s polymorph failed: %s" % [enemy_id, str(result["error"])]
	var enemy: Dictionary = state["combatants"]["scavenger"]
	var form := str(enemy["form"])
	if not (data["animals"] as Array).has(form):
		return "%s rolled %s" % [enemy_id, form]
	if display_sprite(enemy) != form:
		return "%s sprite did not change" % enemy_id
	var shown: Dictionary = displayed_hp(enemy)
	if str(shown["kind"]) != "polymorph" or int(shown["bars"]) != 1:
		return "%s did not switch to one polymorph HP bar" % enemy_id
	if int(shown["current"]) != int(enemy["hp"]) or int(shown["maximum"]) != int(enemy["hp_max"]):
		return "%s polymorph HP is wrong" % enemy_id
	if int(enemy["hp"]) != original_hp:
		return "%s polymorph changed hp from %d to %d" % [enemy_id, original_hp, int(enemy["hp"])]
	var poly_line := fight_status_line(enemy)
	if _hp_readout_count(poly_line) != 1:
		return "%s showed %d HP readouts while polymorphed: %s" % [enemy_id, _hp_readout_count(poly_line), poly_line]
	if poly_line.find("%d/%d" % [int(shown["current"]), int(shown["maximum"])]) < 0:
		return "%s line missed polymorph HP: %s" % [enemy_id, poly_line]
	if not _silenced(enemy):
		return "%s was not silenced" % enemy_id
	state["combatants"]["hero"]["speed"] = 0
	state["waiting_on"] = ""
	var seen_actions: Array = []
	for _i in 3:
		if str(state["combatants"]["scavenger"].get("form", "")) == "":
			return "%s form ended before three fills" % enemy_id
		state["combatants"]["scavenger"]["gauge"] = 100.0
		state["combatants"]["scavenger"]["ready"] = false
		var turn: Array = advance(state, 0.0)
		for ability_id in _polymorphed_action_ids(turn):
			if not seen_actions.has(ability_id):
				seen_actions.append(ability_id)
			if str(ability_id) != basic_id:
				return "%s used %s while polymorphed" % [enemy_id, str(ability_id)]
	if seen_actions.is_empty() or str(seen_actions[0]) != basic_id:
		return "%s did not use basic attack %s" % [enemy_id, basic_id]
	if str(state["combatants"]["scavenger"]["form"]) != "":
		return "%s form did not end after three fills" % enemy_id
	enemy = state["combatants"]["scavenger"]
	shown = displayed_hp(enemy)
	if str(shown["kind"]) != "original" or int(shown["bars"]) != 1:
		return "%s did not restore one original HP bar" % enemy_id
	if int(shown["current"]) != original_hp or int(shown["maximum"]) != original_max:
		return "%s original HP changed across polymorph" % enemy_id
	var restored := fight_status_line(enemy)
	if _hp_readout_count(restored) != 1:
		return "%s restored with %d HP readouts: %s" % [enemy_id, _hp_readout_count(restored), restored]
	if restored.find("%d/%d" % [original_hp, original_max]) < 0:
		return "%s restored line missed original HP: %s" % [enemy_id, restored]
	if _silenced(enemy):
		return "%s stayed silenced after polymorph" % enemy_id
	if display_sprite(enemy) != str(enemy["sprite"]):
		return "%s sprite did not revert" % enemy_id
	return ""


func _test_polymorph_display_and_silence() -> String:
	var rat := _check_polymorph_target("ash_rat", 301)
	if rat != "":
		return rat
	var scavenger := _check_polymorph_target("ash_scavenger", 302)
	if scavenger != "":
		return scavenger
	# A second scavenger seed so the random animal is not the only path.
	return _check_polymorph_target("ash_scavenger", 303)


func _force_form_end(state: Dictionary) -> void:
	state["combatants"]["hero"]["speed"] = 0
	state["waiting_on"] = ""
	for _i in 3:
		if str(state["combatants"]["scavenger"].get("form", "")) == "":
			return
		if not bool(state["combatants"]["scavenger"]["alive"]):
			return
		state["combatants"]["scavenger"]["gauge"] = 100.0
		state["combatants"]["scavenger"]["ready"] = false
		advance(state, 0.0)


func _check_polymorph_hp_carry(enemy_id: String, seed_value: int) -> String:
	var state := new_encounter("DJCB", "witch", [], seed_value, -1, -1, enemy_id)
	_fill(state)
	state["combatants"]["scavenger"]["hp"] = 5
	var result := act(state, "hero", "polymorph", ["scavenger"], {})
	if not bool(result["ok"]):
		return "%s polymorph failed: %s" % [enemy_id, str(result["error"])]
	if int(state["combatants"]["scavenger"]["hp"]) != 5:
		return "%s entered polymorph at %d hp" % [enemy_id, int(state["combatants"]["scavenger"]["hp"])]
	var shown: Dictionary = displayed_hp(state["combatants"]["scavenger"])
	if int(shown["current"]) != 5 or int(shown["bars"]) != 1:
		return "%s polymorph bar was not 5" % enemy_id
	_apply_hit(state, "hero", "scavenger", 0, false, "", "Wait")
	state["combatants"]["scavenger"]["hp"] = 5
	_force_form_end(state)
	if str(state["combatants"]["scavenger"]["form"]) != "":
		return "%s form did not wear off" % enemy_id
	if int(state["combatants"]["scavenger"]["hp"]) != 5:
		return "%s left polymorph at %d hp" % [enemy_id, int(state["combatants"]["scavenger"]["hp"])]
	if not bool(state["combatants"]["scavenger"]["alive"]):
		return "%s died when polymorph wore off at 5 hp" % enemy_id
	shown = displayed_hp(state["combatants"]["scavenger"])
	if int(shown["current"]) != 5 or str(shown["kind"]) != "original":
		return "%s restored bar was not 5" % enemy_id
	state = new_encounter("DJCB", "witch", [], seed_value + 17, -1, -1, enemy_id)
	_fill(state)
	act(state, "hero", "polymorph", ["scavenger"], {})
	_apply_hit(state, "hero", "scavenger", int(state["combatants"]["scavenger"]["hp"]), false, "", "Fire")
	if bool(state["combatants"]["scavenger"]["alive"]) or int(state["combatants"]["scavenger"]["hp"]) != 0:
		return "%s polymorphed kill did not stay dead" % enemy_id
	if str(state["phase"]) != "victory":
		_check_end(state, [])
	if str(state["phase"]) != "victory":
		return "%s polymorphed kill did not end the fight" % enemy_id
	advance(state, 1.0)
	if bool(state["combatants"]["scavenger"]["alive"]) or int(state["combatants"]["scavenger"]["hp"]) != 0:
		return "%s killed polymorphed enemy respawned" % enemy_id
	if str(state["combatants"]["scavenger"].get("form", "")) != "":
		return "%s dead enemy came back polymorphed" % enemy_id
	state = new_encounter("DJCB", "witch", [], seed_value + 31, -1, -1, enemy_id)
	_fill(state)
	_apply_hit(state, "hero", "scavenger", int(state["combatants"]["scavenger"]["hp"]), false, "", "Fire")
	if bool(state["combatants"]["scavenger"]["alive"]) or int(state["combatants"]["scavenger"]["hp"]) != 0:
		return "%s normal kill did not stay dead" % enemy_id
	advance(state, 1.0)
	if bool(state["combatants"]["scavenger"]["alive"]):
		return "%s normal kill respawned" % enemy_id
	return ""


func _test_polymorph_hp_carry() -> String:
	var rat := _check_polymorph_hp_carry("ash_rat", 501)
	if rat != "":
		return rat
	return _check_polymorph_hp_carry("ash_scavenger", 502)


func _test_witch_kit() -> String:
	var state := new_encounter("DJCB", "witch", [], 14)
	_fill(state)
	var result := act(state, "hero", "hex", ["scavenger"], {"hex": "slow"})
	if not bool(result["ok"]):
		return str(result["error"])
	advance(state, 0.0)
	_fill(state)
	result = act(state, "hero", "hex", ["scavenger"], {"hex": "blind"})
	if str(state["combatants"]["scavenger"]["hex"]["kind"]) != "blind":
		return "hex did not replace"
	_fill_past_enemy(state)
	result = act(state, "hero", "dispel", ["scavenger"], {})
	if not bool(result["ok"]):
		return str(result["error"])
	if not (state["combatants"]["scavenger"]["boons"] as Array).is_empty():
		return "dispel left a boon"
	_fill_past_enemy(state)
	act(state, "hero", "glower", ["scavenger"], {})
	# Glower is consumed by the next damage. Use a direct hit so the multiplier is visible.
	var before := int(state["combatants"]["scavenger"]["hp"])
	_apply_hit(state, "hero", "scavenger", amount("fire"), false, "fire", "Fire")
	var dealt := before - int(state["combatants"]["scavenger"]["hp"])
	if dealt != int((float(amount("fire")) * 3.0) / 2.0):
		return "glower dealt %d" % dealt
	_ready_hero(state)
	state["combatants"]["hero"]["mp"] = 10
	state["combatants"]["hero"]["hex"] = {"kind": "slow", "fills": 2, "blind_armed": false}
	var cleared := act(state, "hero", "unhex", ["hero"], {})
	if not bool(cleared["ok"]):
		return str(cleared["error"])
	if state["combatants"]["hero"].get("hex") != null:
		return "unhex failed"
	return ""


func _fill_past_enemy(state: Dictionary) -> void:
	# Spend the enemy's ready gauge if the hero's action left them full, then wait again.
	if str(state["waiting_on"]) == "" and str(state["phase"]) == "fight":
		advance(state, 0.0)
	if str(state["waiting_on"]) == "" and str(state["phase"]) == "fight":
		_fill(state)


func _test_images() -> String:
	var state := new_encounter("DJCB", "illusionist", [], 15)
	state["waiting_on"] = ""
	state["combatants"]["hero"]["image"] = 3
	state["combatants"]["hero"]["gauge"] = 0.0
	state["combatants"]["hero"]["ready"] = false
	state["combatants"]["scavenger"]["opened"] = true
	state["combatants"]["scavenger"]["ai_step"] = 0
	state["combatants"]["scavenger"]["gauge"] = 100.0
	state["combatants"]["scavenger"]["ready"] = false
	advance(state, 0.0)
	if int(state["combatants"]["hero"]["image"]) != 2:
		return "image did not spend a charge on a single hit"
	if int(state["combatants"]["hero"]["hp"]) != int(state["combatants"]["hero"]["hp_max"]):
		return "image let the hit through"
	state["combatants"]["hero"]["image"] = 3
	var hp := int(state["combatants"]["hero"]["hp"])
	state["combatants"]["scavenger"]["ai_step"] = 1
	state["combatants"]["scavenger"]["gauge"] = 100.0
	state["combatants"]["scavenger"]["ready"] = false
	state["waiting_on"] = ""
	advance(state, 0.0)
	if int(state["combatants"]["hero"]["image"]) != 3:
		return "area spent image"
	if int(state["combatants"]["hero"]["hp"]) >= hp:
		return "area did not land"
	state = new_encounter("DJCB", "illusionist", [], 16)
	_fill(state)
	var refused := act(state, "hero", "redirect", ["hero"], {})
	if bool(refused["ok"]):
		return "redirect without a decoy was accepted"
	if float(state["combatants"]["hero"]["gauge"]) < 100.0:
		return "refused redirect spent the gauge"
	var doubled := act(state, "hero", "double", [], {})
	if not bool(doubled["ok"]):
		return str(doubled["error"])
	var sprite_before := str(state["combatants"]["scavenger"]["sprite"])
	_fill_past_enemy(state)
	if str(state["phase"]) != "fight":
		return "fight ended before echo"
	var echoed := act(state, "hero", "echo", ["scavenger"], {})
	if not bool(echoed["ok"]):
		return str(echoed["error"])
	if _decoys_of(state, "hero").size() != 2:
		return "expected two decoys"
	var echo_id := ""
	for decoy_id in _decoys_of(state, "hero"):
		if str(state["combatants"][decoy_id]["sprite"]) == sprite_before:
			echo_id = str(decoy_id)
	if echo_id == "":
		return "echo did not copy the scavenger sprite"
	if int(state["combatants"][echo_id]["hp"]) == int(state["combatants"]["scavenger"]["hp"]):
		return "echo copied hit points"
	if str(state["combatants"][echo_id]["name"]) != "Image":
		return "decoy name is not Image"
	_fill_past_enemy(state)
	if str(state["phase"]) != "fight":
		return "fight ended before the cap"
	var third := act(state, "hero", "double", [], {})
	if bool(third["ok"]):
		return "third decoy was allowed"
	return ""


func _test_steal() -> String:
	var stolen := false
	for seed_value in 12:
		var state := new_encounter("DJCB", "thief", [], 200 + seed_value)
		_fill(state)
		var result := act(state, "hero", "steal", ["scavenger"], {})
		if not bool(result["ok"]):
			return str(result["error"])
		var bag: Array = state["combatants"]["hero"]["inventory"]
		if not bag.is_empty():
			stolen = true
			var item_id := str(bag[0])
			if not data["items"].has(item_id):
				return "stolen id is not in the item data"
			_fill_past_enemy(state)
			if str(state["phase"]) != "fight":
				break
			var before := int(state["combatants"]["scavenger"]["hp"])
			var used := act(state, "hero", "use", ["scavenger"], {"item_index": 0})
			if item_id == "bomb":
				if not bool(used["ok"]):
					return str(used["error"])
				if before - int(state["combatants"]["scavenger"]["hp"]) != amount("bomb"):
					return "bomb damage wrong"
				if not (state["combatants"]["hero"]["inventory"] as Array).is_empty():
					return "bomb was not consumed"
			break
	if not stolen:
		return "steal never succeeded"
	var state := new_encounter("DJCB", "thief", [], 17)
	_fill(state)
	for row in state["combatants"]["scavenger"]["steal_rows"]:
		row["count"] = 0
	act(state, "hero", "steal", ["scavenger"], {})
	if not (state["combatants"]["hero"]["inventory"] as Array).is_empty():
		return "empty table still gave an item"
	state = new_encounter("DJCB", "thief", [], 18)
	_fill(state)
	var before := int(state["combatants"]["scavenger"]["hp"])
	act(state, "hero", "mug", ["scavenger"], {})
	var dealt := before - int(state["combatants"]["scavenger"]["hp"])
	if dealt != amount("mug"):
		return "mug dealt %d" % dealt
	if amount("mug") * 3 > amount("cinder") + 3:
		return "mug is not about a third of cinder"
	return ""


func _test_each_class() -> String:
	for class_id in ["fire_mage", "witch", "illusionist", "thief", "sorceress", "voidling"]:
		var state := new_encounter("DJCB", class_id, [], 30)
		var cls: Dictionary = data["classes"][class_id]
		for ability_id in cls["abilities"]:
			if str(state["phase"]) != "fight":
				break
			if str(state["waiting_on"]) != "hero" and _fill(state) != "":
				return "%s never readied" % class_id
			state["combatants"]["hero"]["hex"] = null
			state["combatants"]["hero"]["mp"] = int(cls["mp"])
			var ability: Dictionary = data["abilities"][ability_id]
			var targets: Array = []
			var extra := {}
			var kind := str(ability["target"])
			if kind == "one_enemy" or kind == "pack" or kind == "other":
				targets = ["scavenger"]
			elif kind == "one_ally" or kind == "self":
				targets = ["hero"]
			if ability_id == "hex":
				extra["hex"] = "slow"
			if ability_id == "use":
				act(state, "hero", "wait", [], {})
				continue
			if ability_id == "redirect":
				act(state, "hero", "wait", [], {})
				continue
			var result := act(state, "hero", ability_id, targets, extra)
			if not bool(result["ok"]) and ability_id != "escape":
				return "%s %s: %s" % [class_id, ability_id, str(result["error"])]
			if str(state["waiting_on"]) == "" and str(state["phase"]) == "fight":
				advance(state, 0.0)
	return ""
