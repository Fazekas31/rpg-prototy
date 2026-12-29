class_name DialogueUI
extends Control

## Interface de diálogo sombria orientada a eventos (`dialogue-systems`, `godot-ui-control`, `game-ui-ux`).
## Foca automaticamente o primeiro botão para navegação por teclado/controle e bloqueia
## o input do jogador enquanto a conversa está aberta.

var _player: Node = null
var _can_continue: bool = false
var _choice_count: int = 0

@onready var dialogue_panel: PanelContainer = %DialoguePanel
@onready var speaker_label: Label = %SpeakerLabel
@onready var body_label: Label = %BodyLabel
@onready var choices_container: VBoxContainer = %ChoicesContainer
@onready var continue_button: Button = %ContinueButton


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_button(continue_button)
	continue_button.pressed.connect(_on_continue_pressed)

	DialogueManager.dialogue_started.connect(_on_dialogue_started)
	DialogueManager.line_presented.connect(_on_line_presented)
	DialogueManager.dialogue_ended.connect(_on_dialogue_ended)


func _exit_tree() -> void:
	if DialogueManager.dialogue_started.is_connected(_on_dialogue_started):
		DialogueManager.dialogue_started.disconnect(_on_dialogue_started)
	if DialogueManager.line_presented.is_connected(_on_line_presented):
		DialogueManager.line_presented.disconnect(_on_line_presented)
	if DialogueManager.dialogue_ended.is_connected(_on_dialogue_ended):
		DialogueManager.dialogue_ended.disconnect(_on_dialogue_ended)
	if is_instance_valid(_player):
		_player.set("input_enabled", true)


func bind_player(player: Node) -> void:
	_player = player
	if is_instance_valid(_player):
		_player.set("input_enabled", not DialogueManager.is_active())


func _unhandled_input(event: InputEvent) -> void:
	if not visible or not DialogueManager.is_active():
		return
	if event.is_action_pressed("interact") and _choice_count == 0 and _can_continue:
		get_viewport().set_input_as_handled()
		DialogueManager.advance()
		return
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo:
			var idx: int = -1
			if key_ev.physical_keycode == KEY_1:
				idx = 0
			elif key_ev.physical_keycode == KEY_2:
				idx = 1
			elif key_ev.physical_keycode == KEY_3:
				idx = 2
			if idx >= 0 and idx < _choice_count:
				get_viewport().set_input_as_handled()
				DialogueManager.select_choice(idx)


func _on_dialogue_started(_dialogue_id: String) -> void:
	visible = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_player):
		_player.set("input_enabled", false)


func _on_line_presented(
	speaker: String,
	text: String,
	choices: Array[Dictionary],
	can_continue: bool,
	is_end: bool
) -> void:
	visible = true
	speaker_label.text = speaker
	body_label.text = text
	_can_continue = can_continue
	_choice_count = choices.size()

	for child: Node in choices_container.get_children():
		choices_container.remove_child(child)
		child.queue_free()

	if not choices.is_empty():
		choices_container.visible = true
		continue_button.visible = false
		var first_btn: Button = null
		for idx: int in range(choices.size()):
			var choice: Dictionary = choices[idx]
			var btn: Button = Button.new()
			btn.text = "%d. %s" % [idx + 1, str(choice.get("label", "..."))]
			btn.focus_mode = Control.FOCUS_ALL
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_style_button(btn)
			btn.pressed.connect(_on_choice_pressed.bind(idx))
			choices_container.add_child(btn)
			if first_btn == null:
				first_btn = btn
		if first_btn != null:
			first_btn.grab_focus()
	else:
		choices_container.visible = false
		continue_button.visible = can_continue
		continue_button.text = "[E / Enter] Encerrar" if is_end else "[E / Enter] Continuar"
		if can_continue:
			continue_button.grab_focus()


func _on_dialogue_ended(_dialogue_id: String) -> void:
	visible = false
	_can_continue = false
	_choice_count = 0
	for child: Node in choices_container.get_children():
		choices_container.remove_child(child)
		child.queue_free()
	if is_instance_valid(_player):
		_player.set("input_enabled", true)


func _on_choice_pressed(choice_index: int) -> void:
	DialogueManager.select_choice(choice_index)


func _on_continue_pressed() -> void:
	DialogueManager.advance()


func _style_button(btn: Button) -> void:
	var normal: StyleBoxFlat = StyleBoxFlat.new()
	normal.bg_color = Color("#1B1F23E6")
	normal.border_color = Color("#454C4F")
	normal.set_border_width_all(1)
	normal.content_margin_left = 10.0
	normal.content_margin_top = 6.0
	normal.content_margin_right = 10.0
	normal.content_margin_bottom = 6.0

	var hover: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color("#262B30F2")
	hover.border_color = Color("#7E8487")

	var focused: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	focused.bg_color = Color("#2A261FF5")
	focused.border_color = Color("#D8B67A")
	focused.set_border_width_all(2)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("focus", focused)
	btn.add_theme_stylebox_override("pressed", focused)
	btn.add_theme_color_override("font_color", Color("#E0DBD0"))
	btn.add_theme_color_override("font_hover_color", Color("#F3EAD8"))
	btn.add_theme_color_override("font_focus_color", Color("#F3D9A4"))
	btn.add_theme_font_size_override("font_size", 14)
