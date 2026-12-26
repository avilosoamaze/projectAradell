extends ScrollContainer

## The battle command list. The fight panel is shorter than a full spell list,
## so this scrolls. Hovering a row writes that command's description into the
## fight window's summary label. Buttons keep the shared theme.

signal activated(index: int)

# Wording from the class-design signature tables. Shown instead of the
# shorter rules summary while that command is selected or under the cursor.
const TEXT := {
	"fire": "One enemy. Immediate. The baseline hit. Other fire numbers are fractions of this.",
	"wildfire": "The selected enemy's pack. About half of Fire each. With no packs, every enemy.",
	"conflagration": "Every enemy. MP stays spent. Lands on the next fill. Damage cancels the wait.",
	"kindle": "Burn. A quarter of Fire each gauge fill, four times. A new Kindle replaces it.",
	"cinder": "The Fire Mage's free basic attack. Snap your fingers. A flame hits one enemy, about a third of Fire. No MP.",
	"cat": "The Witch's free basic attack. Her cat moves to one enemy and attacks. No MP.",
	"clone": "The Illusionist's free basic attack. A clone hits one enemy. No MP.",
	"knife": "The Thief's free basic attack. He blinks to one enemy, strikes with a dagger, and returns. No MP.",
	"spark": "The Sorceress's free basic attack. She launches an ice spike, lightning bolt, flame, rock, or tornado at one enemy. No MP.",
	"bolt": "Placeholder spell. One enemy. Costs MP.",
	"surge": "Placeholder spell. The selected enemy's pack. With no packs, every enemy.",
	"glint": "Placeholder attack. One enemy. No MP. Not her basic attack.",
	"wisp": "The Voidling's free basic attack. His armor extends with spikes and hits one enemy. No MP.",
	"hollow": "Placeholder spell. One enemy. Costs MP.",
	"maw": "Placeholder spell. The selected enemy's pack. With no packs, every enemy.",
	"nick": "Placeholder attack. One enemy. No MP. Not the basic attack.",
	"hex": "Slow, Silence, or Blind. A new hex replaces the old. Three gauge fills.",
	"slow": "Stretches that enemy's gauge for three fills. A new hex replaces this.",
	"silence": "Blocks that enemy's spells for three fills. A new hex replaces this.",
	"blind": "That enemy's next single-target action misses. Lasts three of its gauge fills.",
	"dispel": "Removes one boon from an enemy. Encounter flags are not boons and stay.",
	"polymorph": "Visual only. Rolls toad, sheep, chicken, rat, or crab. Silences the enemy to basic attacks. HP carries in and out. Bosses are refused.",
	"glower": "The next damaging hit deals half again. One mark at a time.",
	"unhex": "Removes one hex from an ally. Hit points stay where they are.",
	"image": "Three charges. The next single-target hit on you misses. Area spells ignore it.",
	"double": "A decoy of yourself. Appearance only. Two decoys at most. It only braces.",
	"echo": "A decoy in another combatant's sprite, snapped now. Appearance only. Named Image.",
	"redirect": "That ally's next single-target hit goes to a decoy, or the gauge is not spent.",
	"steal": "Roll that enemy's steal table. Success or fail, the gauge is spent.",
	"mug": "A weak hit, about a ninth of Fire, plus a steal at a lower chance than Steal.",
	"use": "One carried item and a legal target. The item is consumed and its effect runs.",
	"escape": "A high chance the party leaves. Stolen items stay stolen. No corpse loot.",
	"run": "Walk out before the gauge fills. After you leave, HP restores to full.",
}

var rows: VBoxContainer

var summary: Label
var entries: Array = []
var selected := 0
var hovered := -1


func _ready() -> void:
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	vertical_scroll_mode = SCROLL_MODE_AUTO
	size_flags_vertical = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_STOP
	clip_contents = true
	get_v_scroll_bar().allow_greater = true
	_ensure_rows()


func _ensure_rows() -> void:
	if rows != null:
		return
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(rows)


func clear() -> void:
	_ensure_rows()
	entries = []
	selected = 0
	hovered = -1
	for child in rows.get_children():
		child.queue_free()
	scroll_vertical = 0


func present(next_rows: Array, index: int) -> void:
	_ensure_rows()
	entries = next_rows.duplicate()
	selected = index
	hovered = -1
	for child in rows.get_children():
		child.queue_free()
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var button := Button.new()
		button.text = str(entry["label"])
		button.disabled = not bool(entry["enabled"])
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		# A disabled spell still takes the pointer, so its line can be read.
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		if i == selected and bool(entry["enabled"]):
			button.modulate = Color("f0c36a")
		button.pressed.connect(_on_pressed.bind(i))
		button.mouse_entered.connect(_on_hover_begin.bind(i))
		button.mouse_exited.connect(_on_hover_end.bind(i))
		rows.add_child(button)
	_show(selected)
	call_deferred("_scroll_to_selected")


func _buttons() -> Array:
	var live: Array = []
	if rows == null:
		return live
	for child in rows.get_children():
		if not child.is_queued_for_deletion():
			live.append(child)
	return live


func _scroll_to_selected() -> void:
	if not is_inside_tree():
		return
	# The fight panel settles the menu height a frame after the rows exist.
	for _attempt in 4:
		await get_tree().process_frame
		_apply_scroll()


func _apply_scroll() -> void:
	var buttons := _buttons()
	if selected < 0 or selected >= buttons.size():
		return
	var button: Control = buttons[selected]
	var view_h := size.y
	var height := maxf(button.size.y, button.get_combined_minimum_size().y)
	if view_h <= 1.0 or height <= 1.0:
		return
	var top := button.position.y
	var bottom := top + height
	get_v_scroll_bar().allow_greater = true
	if bottom > float(scroll_vertical) + view_h:
		scroll_vertical = int(ceil(bottom - view_h))
	elif top < float(scroll_vertical):
		scroll_vertical = int(floor(top))


func _on_pressed(index: int) -> void:
	activated.emit(index)


func _on_hover_begin(index: int) -> void:
	hovered = index
	_show(index)


func _on_hover_end(index: int) -> void:
	if hovered == index:
		hovered = -1
		call_deferred("_show_selected_if_idle")


func _show_selected_if_idle() -> void:
	if hovered == -1:
		_show(selected)


func _show(index: int) -> void:
	if summary == null or index < 0 or index >= entries.size():
		return
	summary.text = line_for(entries[index])


static func line_for(entry: Dictionary) -> String:
	var id := str(entry.get("id", ""))
	if TEXT.has(id):
		return str(TEXT[id])
	return str(entry.get("summary", ""))
