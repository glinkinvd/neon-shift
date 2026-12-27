extends Node

## Root screen manager: swaps between the main menu and the game session.

const MainMenu := preload("res://scripts/ui/main_menu.gd")
const Game := preload("res://scripts/game.gd")
const SettingsStore := preload("res://scripts/settings_store.gd")

var _menu: Node
var _game: Node
var _settings := {}


func _ready() -> void:
	_settings = SettingsStore.read()
	SettingsStore.apply_audio(_settings["volume"])
	SettingsStore.apply_fullscreen(_settings["fullscreen"])
	if "--skip-menu" in OS.get_cmdline_user_args():
		_start_game()
		return
	_show_menu()


func _show_menu() -> void:
	if is_instance_valid(_game):
		_game.queue_free()
		_game = null
	_menu = MainMenu.new()
	_menu.start_campaign.connect(_start_game)
	_menu.quit_requested.connect(func() -> void: get_tree().quit())
	_menu.settings_changed.connect(_on_menu_settings)
	add_child(_menu)


## Volume and fullscreen apply immediately on the menu; parallax is
## only stored — the game session picks it up when it starts.
func _on_menu_settings(volume: float, fullscreen: bool, parallax: float) -> void:
	_settings = {"volume": volume, "fullscreen": fullscreen, "parallax": parallax}
	SettingsStore.apply_audio(volume)
	SettingsStore.apply_fullscreen(fullscreen)
	SettingsStore.write(_settings)


func _start_game() -> void:
	if is_instance_valid(_menu):
		_menu.queue_free()
		_menu = null
	_game = Game.new()
	_game.exit_to_menu.connect(_show_menu)
	add_child(_game)
