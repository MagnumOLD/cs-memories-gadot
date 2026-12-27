extends RefCounted
class_name CS16GameInputContext
## Typed dependencies for local gameplay input; no GameSession reference.

var player: CharacterBody3D
var player_camera: Camera3D
var weapon_controller: CS16WeaponController
var match_state: CS16MatchState
var buy_system: CS16BuySystem
var buy_menu: CS16BuyMenu
var bomb_controller: CS16BombController
var grenade_controller: CS16GrenadeController
var main_menu: CS16MainMenu
var radio_controller: CS16RadioController
var player_team_controller: CS16PlayerTeamController
var inventory_controller: CS16WeaponSelectionController
var debug_camera_controller: CS16DebugCameraController
var world_item_manager: CS16WorldItemManager
var escape_handler: Callable
var nightvision_refresh: Callable

var command_processor: CS16PlayerCommandProcessor
