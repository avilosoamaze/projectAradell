extends VBoxContainer

## The battle command list. Hovering a row writes that command's description
## into the fight window's summary label. Buttons keep the shared theme.

signal activated(index: int)

# Wording from the class-design signature tables. Shown instead of the
# shorter rules summary while that command is selected or under the cursor.
const TEXT := {
	"fire": "One enemy. Immediate. The baseline hit. Other fire numbers are fractions of this.",
	"wildfire": "The selected enemy's pack. About half of Fire each. With no packs, every enemy.",
	"conflagration": "Every enemy. MP stays spent. Lands on the next fill. Damage cancels the wait.",
	"kindle": "Burn. A quarter of Fire each gauge fill, four times. A new Kindle replaces it.",
	"cinder": "Snap your fingers. A flame hits one enemy, about a third of Fire. No MP.",
	"hex": "Slow, Silence, or Blind. A new hex replaces the old. Three gauge fills.",
	"slow": "Stretches that enemy's gauge for three fills. A new hex replaces this.",
	"silence": "Blocks that enemy's spells for three fills. A new hex replaces this.",
	"blind": "That enemy's next single-target action misses. Lasts three of its gauge fills.",
	"dispel": "Removes one boon from an enemy. Encounter flags are not boons and stay.",
	"polymorph": "Rolls toad, sheep, chicken, rat, or crab. You do not pick it. Bosses are refused.",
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
}

var summary: Label
var entries: Array = []
var selected := 0
var hovered := -1


func clear() -> void:
	entries = []
	selected = 0
	hovered = -1
	for child in get_children():
		child.queue_free()


func present(rows: Array, index: int) -> void:
	entries = rows.duplicate()
	selected = index
	hovered = -1
	for child in get_children():
		child.queue_free()
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var button := Button.new()
		button.text = str(entry["label"])
		button.disabled = not bool(entry["enabled"])
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		# A disabled spell still takes the pointer, so its line can be read.
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		if i == selected and bool(entry["enabled"]):
			button.modulate = Color("f0c36a")
		button.pressed.connect(_on_pressed.bind(i))
		button.mouse_entered.connect(_on_hover_begin.bind(i))
		button.mouse_exited.connect(_on_hover_end.bind(i))
		add_child(button)
	_show(selected)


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
