extends Node

## Root screen manager: swaps between the main menu and the game session.

const MainMenu := preload("res://scripts/ui/main_menu.gd")
const Game := preload("res://scripts/game.gd")

var _menu: Node
var _game: Node


func _ready() -> void:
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
	add_child(_menu)


func _start_game() -> void:
	if is_instance_valid(_menu):
		_menu.queue_free()
		_menu = null
	_game = Game.new()
	_game.exit_to_menu.connect(_show_menu)
	add_child(_game)
