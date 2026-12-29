class_name GameHUD
extends Control

## HUD minimalista e sombrio orientado a eventos (`godot-ui-control`, `game-ui-ux`).
## Zero polling em `_process()` e `MOUSE_FILTER_IGNORE` em todo o layout.

const OBJECTIVE_LABELS: Dictionary = {
	"investigar_carroca": "Seguir a estrada e investigar a carroça emboscada",
	"escoltar_ate_pedravale": "Escoltar Rurik e Maren até Pedravale",
	"reerguer_pedravale": "Reerguer a Forja, a Paliçada e cultivar o canteiro",
	"defender_pedravale": "Repelir a investida noturna nos limites de Pedravale",
	"falar_com_corwin": "Conversar com Corwin junto à fogueira central",
	"buscar_elfos_mata_batedores": "Seguir para a Mata dos Batedores atrás dos elfos",
}

var _player: Node = null
var _grid_system: Node = null
var _grid_mode: String = "none"
var _grid_slot: int = 1
var _grid_prompt: String = ""
var _player_prompt: String = ""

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
@onready var resources_panel: PanelContainer = %ResourcesPanel
@onready var resources_label: Label = %ResourcesLabel
@onready var mode_label: Label = %ModeLabel


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_enforce_mouse_passthrough(self)
	_apply_bar_styles()

	GameState.stats_changed.connect(_on_stats_changed)
	GameState.objective_updated.connect(_on_objective_updated)
	GameState.village_state_changed.connect(_on_village_state_changed)
	InventoryManager.inventory_changed.connect(_on_inventory_changed)

	_on_stats_changed(GameState.get_stats_snapshot())
	_refresh_objective()
	_refresh_resources()
	_refresh_mode_label()
	_on_lantern_toggled(GameState.lantern_lit)
	_on_interactable_changed("", null)


func _exit_tree() -> void:
	if GameState.stats_changed.is_connected(_on_stats_changed):
		GameState.stats_changed.disconnect(_on_stats_changed)
	if GameState.objective_updated.is_connected(_on_objective_updated):
		GameState.objective_updated.disconnect(_on_objective_updated)
	if GameState.village_state_changed.is_connected(_on_village_state_changed):
		GameState.village_state_changed.disconnect(_on_village_state_changed)
	if InventoryManager.inventory_changed.is_connected(_on_inventory_changed):
		InventoryManager.inventory_changed.disconnect(_on_inventory_changed)
	_unbind_player()
	_unbind_grid_system()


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


func bind_grid_system(grid: Node) -> void:
	_unbind_grid_system()
	_grid_system = grid
	if _grid_system == null:
		_grid_mode = "none"
		_grid_slot = 1
		_grid_prompt = ""
		_refresh_mode_label()
		_refresh_prompt()
		return
	if _grid_system.has_signal("mode_changed"):
		_grid_system.connect("mode_changed", _on_grid_mode_changed)
	if _grid_system.has_signal("cursor_changed"):
		_grid_system.connect("cursor_changed", _on_grid_cursor_changed)
	if _grid_system.has_method("get_mode_name"):
		_grid_mode = str(_grid_system.call("get_mode_name"))
	if _grid_system.has_method("get_selected_slot"):
		_grid_slot = int(_grid_system.call("get_selected_slot"))
	if _grid_system.has_method("get_cursor_prompt"):
		_grid_prompt = str(_grid_system.call("get_cursor_prompt"))
	_refresh_mode_label()
	_refresh_prompt()


func _unbind_player() -> void:
	if not is_instance_valid(_player):
		_player = null
		return
	if _player.is_connected("lantern_toggled", _on_lantern_toggled):
		_player.disconnect("lantern_toggled", _on_lantern_toggled)
	if _player.is_connected("interactable_changed", _on_interactable_changed):
		_player.disconnect("interactable_changed", _on_interactable_changed)
	_player = null


func _unbind_grid_system() -> void:
	if not is_instance_valid(_grid_system):
		_grid_system = null
		return
	if _grid_system.is_connected("mode_changed", _on_grid_mode_changed):
		_grid_system.disconnect("mode_changed", _on_grid_mode_changed)
	if _grid_system.is_connected("cursor_changed", _on_grid_cursor_changed):
		_grid_system.disconnect("cursor_changed", _on_grid_cursor_changed)
	_grid_system = null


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


func _on_inventory_changed(_item_id: String, _new_amount: int) -> void:
	_refresh_resources()
	if _grid_mode == "farm":
		_refresh_mode_label()


func _on_village_state_changed() -> void:
	_refresh_resources()


func _on_grid_mode_changed(mode_name: String, selected_slot: int) -> void:
	_grid_mode = mode_name
	_grid_slot = selected_slot
	_refresh_mode_label()
	_refresh_prompt()


func _on_grid_cursor_changed(_cell: Vector2i, _valid: bool, prompt_text: String) -> void:
	_grid_prompt = prompt_text
	_refresh_prompt()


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


func _refresh_resources() -> void:
	var wood: int = InventoryManager.get_resource_count("wood")
	var stone: int = InventoryManager.get_resource_count("stone")
	var iron: int = InventoryManager.get_resource_count("iron")
	var wheat_seeds: int = InventoryManager.get_item_count("item_trigo_semente")
	var herb_seeds: int = InventoryManager.get_item_count("item_erva_prata")
	resources_label.text = "Mad: %d  Ped: %d  Fer: %d  |  Trigo: %d  Prata: %d" % [
		wood, stone, iron, wheat_seeds, herb_seeds
	]


func _refresh_mode_label() -> void:
	if not is_instance_valid(_grid_system):
		mode_label.text = "Modo: Exploração"
		return
	var build_enabled: bool = false
	if _grid_system.has_method("is_build_mode_enabled"):
		build_enabled = bool(_grid_system.call("is_build_mode_enabled"))
	match _grid_mode:
		"farm":
			var wheat_seeds: int = InventoryManager.get_item_count("item_trigo_semente")
			var herb_seeds: int = InventoryManager.get_item_count("item_erva_prata")
			var m1: String = ">" if _grid_slot == 1 else ""
			var m2: String = ">" if _grid_slot == 2 else ""
			mode_label.text = "Agricultura [F]: %s[1] Trigo (%d)  %s[2] Prata (%d)" % [
				m1, wheat_seeds, m2, herb_seeds
			]
		"build":
			var b1: String = ">" if _grid_slot == 1 else ""
			var b2: String = ">" if _grid_slot == 2 else ""
			mode_label.text = "Construção [B]: %s[1] Forja  %s[2] Paliçada" % [b1, b2]
		_:
			if build_enabled:
				mode_label.text = "Modo: Normal  [F] Agricultura  [B] Construção"
			else:
				mode_label.text = "Modo: Exploração  [F] Agricultura"


func _on_lantern_toggled(is_lit: bool) -> void:
	lantern_label.text = "Lampião: Aceso [L]" if is_lit else "Lampião: Apagado [L]"
	lantern_label.modulate = Color("#E8C48A") if is_lit else Color("#8A8F94")


func _on_interactable_changed(prompt: String, _target: Node) -> void:
	_player_prompt = prompt
	_refresh_prompt()


func _refresh_prompt() -> void:
	if _grid_mode != "none" and not _grid_prompt.is_empty():
		prompt_label.text = _grid_prompt
		prompt_panel.visible = true
	elif not _player_prompt.is_empty():
		prompt_label.text = "[E] %s" % _player_prompt
		prompt_panel.visible = true
	else:
		prompt_label.text = ""
		prompt_panel.visible = false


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
