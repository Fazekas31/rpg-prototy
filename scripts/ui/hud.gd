class_name GameHUD
extends Control

## HUD minimalista e sombrio orientado a eventos (`godot-ui-control`, `game-ui-ux`).
## Zero polling em `_process()` e `MOUSE_FILTER_IGNORE` em todo o layout.

const OBJECTIVE_LABELS: Dictionary = {
	"investigar_carroca": "Seguir a estrada e investigar a carroça emboscada",
	"escoltar_ate_pedravale": "Escoltar Rurik e Maren até Pedravale",
	"reerguer_pedravale": "Reerguer a Forja, a Paliçada e cultivar o canteiro",
	"buscar_elfos_mata_batedores": "Seguir para a Mata dos Batedores atrás dos elfos",
}

var _player: Node = null

@onready var hp_bar: ProgressBar = %HPBar
@onready var hp_label: Label = %HPLabel
@onready var stamina_bar: ProgressBar = %StaminaBar
@onready var stamina_label: Label = %StaminaLabel
@onready var morale_bar: ProgressBar = %MoraleBar
@onready var morale_label: Label = %MoraleLabel
@onready var lantern_label: Label = %LanternLabel
@onready var objective_panel: PanelContainer = %ObjectivePanel
@onready var objective_label: Label = %ObjectiveLabel
@onready var prompt_panel: PanelContainer = %PromptPanel
@onready var prompt_label: Label = %PromptLabel


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_enforce_mouse_passthrough(self)
	_apply_bar_styles()

	GameState.stats_changed.connect(_on_stats_changed)
	GameState.objective_updated.connect(_on_objective_updated)
	_on_stats_changed(GameState.get_stats_snapshot())
	_refresh_objective()
	_on_lantern_toggled(GameState.lantern_lit)
	_on_interactable_changed("", null)


func _exit_tree() -> void:
	if GameState.stats_changed.is_connected(_on_stats_changed):
		GameState.stats_changed.disconnect(_on_stats_changed)
	if GameState.objective_updated.is_connected(_on_objective_updated):
		GameState.objective_updated.disconnect(_on_objective_updated)
	_unbind_player()


func bind_player(player: Node) -> void:
	_unbind_player()
	_player = player
	if _player == null:
		return
	if _player.has_signal("lantern_toggled"):
		_player.connect("lantern_toggled", _on_lantern_toggled)
	if _player.has_signal("interactable_changed"):
		_player.connect("interactable_changed", _on_interactable_changed)
	if _player.has_method("is_lantern_lit"):
		_on_lantern_toggled(bool(_player.call("is_lantern_lit")))
	if _player.has_method("get_current_prompt"):
		var cur_prompt: String = str(_player.call("get_current_prompt"))
		_on_interactable_changed(cur_prompt, _player.call("get_current_interactable"))


func _unbind_player() -> void:
	if not is_instance_valid(_player):
		_player = null
		return
	if _player.is_connected("lantern_toggled", _on_lantern_toggled):
		_player.disconnect("lantern_toggled", _on_lantern_toggled)
	if _player.is_connected("interactable_changed", _on_interactable_changed):
		_player.disconnect("interactable_changed", _on_interactable_changed)
	_player = null


func _on_stats_changed(stats: Dictionary) -> void:
	var hp_val: int = int(stats.get("hp", 0))
	var hp_max: int = maxi(1, int(stats.get("max_hp", 100)))
	var stam_val: int = int(stats.get("stamina", 0))
	var stam_max: int = maxi(1, int(stats.get("max_stamina", 100)))
	var mor_val: int = int(stats.get("morale", 0))
	var mor_max: int = maxi(1, int(stats.get("max_morale", 100)))

	hp_bar.ratio = clampf(float(hp_val) / float(hp_max), 0.0, 1.0)
	hp_label.text = "HP %d/%d" % [hp_val, hp_max]

	stamina_bar.ratio = clampf(float(stam_val) / float(stam_max), 0.0, 1.0)
	stamina_label.text = "Vigor %d/%d" % [stam_val, stam_max]

	morale_bar.ratio = clampf(float(mor_val) / float(mor_max), 0.0, 1.0)
	morale_label.text = "Vontade %d/%d" % [mor_val, mor_max]


func _on_objective_updated(_objective_id: String, _status: String) -> void:
	_refresh_objective()


func _refresh_objective() -> void:
	var active_text: String = ""
	for obj_id_var: Variant in GameState.objectives.keys():
		var obj_id: String = str(obj_id_var)
		var obj_var: Variant = GameState.objectives[obj_id_var]
		if obj_var is Dictionary and str((obj_var as Dictionary).get("status", "")) == "active":
			active_text = str(OBJECTIVE_LABELS.get(obj_id, obj_id))
			break
	if active_text.is_empty():
		objective_label.text = "Sem objetivo ativo"
		objective_panel.visible = false
	else:
		objective_label.text = active_text
		objective_panel.visible = true


func _on_lantern_toggled(is_lit: bool) -> void:
	lantern_label.text = "Lampião: Aceso [L]" if is_lit else "Lampião: Apagado [L]"
	lantern_label.modulate = Color("#E8C48A") if is_lit else Color("#8A8F94")


func _on_interactable_changed(prompt: String, _target: Node) -> void:
	if prompt.is_empty():
		prompt_label.text = ""
		prompt_panel.visible = false
	else:
		prompt_label.text = "[E] %s" % prompt
		prompt_panel.visible = true


func _apply_bar_styles() -> void:
	_style_bar(hp_bar, Color("#8C2D2D"))
	_style_bar(stamina_bar, Color("#6D7A3F"))
	_style_bar(morale_bar, Color("#B88A44"))


func _style_bar(bar: ProgressBar, fill_color: Color) -> void:
	var bg: StyleBoxFlat = StyleBoxFlat.new()
	bg.bg_color = Color("#1B1F22")
	bg.border_color = Color("#3F4547")
	bg.set_border_width_all(1)
	bar.add_theme_stylebox_override("background", bg)

	var fill: StyleBoxFlat = StyleBoxFlat.new()
	fill.bg_color = fill_color
	bar.add_theme_stylebox_override("fill", fill)


func _enforce_mouse_passthrough(node: Node) -> void:
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child: Node in node.get_children():
		_enforce_mouse_passthrough(child)
