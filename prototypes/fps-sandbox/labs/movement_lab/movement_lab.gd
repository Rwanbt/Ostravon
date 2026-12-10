extends Node3D

@onready var _player: FpsController = $Player
@onready var _spawn: Marker3D = $Zones/Spawn/PlayerSpawn
@onready var _local_input: LocalFpsInput = $Player/LocalInput


func _ready() -> void:
	_player.set_spawn_transform(_spawn.global_transform)
	_local_input.activate()
	_player.surface_motion_enabled = true
	$Terrain.set_meta(CombatSurface.META, &"concrete")
	var footsteps := LabFootsteps.new()
	footsteps.name = "SurfaceFootsteps"
	_player.add_child(footsteps)
	# The combined lab is a sandbox: the reserve starts unlimited so weapon tests
	# never stop on a supply run, while the magazine still empties and reloads.
	# The F1 switch can turn it off for the session.
	var weapon := _player.get_node_or_null("GunplayWeapon") as GunplayWeapon
	if weapon != null:
		# The legacy preview already puts the sniper in slot 2.
		weapon.arena_sniper = weapon.experimental_secondary == null
		weapon.infinite_ammo = 1.0
		var projectiles := LabProjectileManager.new()
		projectiles.name = "LabProjectiles"
		add_child(projectiles)
		weapon.attach_lab_projectiles(projectiles)
		projectiles.enabled = "--projectiles" in OS.get_cmdline_user_args()
	var pause := PauseMenu.new()
	pause.setup(_local_input, get_node_or_null("FpsSettingsPanel") as FpsSettingsPanel)
	add_child(pause)
	var hud := PlayerHud.new()
	hud.player = _player
	hud.map_world = self
	hud.weapon = weapon
	add_child(hud)
