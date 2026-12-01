extends SceneTree

const Models = preload("res://presentation/minecraft_style_models.gd")

func _init() -> void:
	call_deferred("run")

func run() -> void:
	var player := Models.player(0)
	if player.find_child("VoxelHead", true, false) == null:
		fail("player head missing")
		return
	var hand_socket := player.find_child("RightHandWeaponSocket", true, false) as Node3D
	if hand_socket == null or hand_socket.get_parent().name != "ArmRight":
		fail("player right-hand weapon socket missing")
		return
	var animator := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if animator == null or animator.get_animation(&"idle") == null or animator.get_animation(&"run") == null or animator.get_animation(&"back_run") == null or animator.get_animation(&"climb") == null:
		fail("player motion animations missing")
		return
	var first_person_arm := Models.first_person_arm()
	if first_person_arm.get_node_or_null("FirstPersonRightShoulder/FirstPersonWeaponSocket") == null:
		fail("first-person hand weapon socket missing")
		return
	Models.set_local_head_visible(player, false)
	if (player.find_child("VoxelHead", true, false) as Node3D).visible:
		fail("first-person head was not hidden")
		return
	var bot := Models.player(-1)
	var bot_body := bot.find_child("Body", true, false) as MeshInstance3D
	var bot_material := bot_body.material_override as StandardMaterial3D
	if bot_material == null or bot_material.albedo_color != Color("607d8b"):
		fail("bot did not use the neutral default skin")
		return
	for kind in ["flying", "heavy", "dog"]:
		var creature := Models.monster(kind)
		if creature.find_child("AnimationPlayer", true, false) == null:
			fail("%s creature animation missing" % kind)
			return
		creature.queue_free()
	bot.queue_free()
	player.queue_free()
	first_person_arm.queue_free()
	print("MINECRAFT_STYLE_MODEL_CHECK_OK")
	quit()

func fail(message: String) -> void:
	push_error(message)
	quit(1)
