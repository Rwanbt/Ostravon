extends "res://tests/expedition_test_support.gd"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file("res://world/valley/valley_expedition.tscn")
	await scene_changed
	_lab = current_scene
	for frame in range(15):
		await physics_frame
	await _bind_session()
	for i in range(8):
		_bag.grant_resource_unit("lab_wood", 660000 + i)
	var stand := Vector3(-27.1, 68.15, 302.3)
	await _pose_aim_camera(stand, _merchant.global_position + Vector3(0, 1.1, 0))
	print("TRADE can=", _merchant.can_interact())
	var opened := await _open_merchant()
	print("TRADE opened=", opened, " shop=", _merchant.is_shop_open())
	var panel := _lab.find_child("MerchantPanel", true, false)
	print("TRADE panel visible=", panel.visible, " player_buttons=", (panel.get("_player_buttons") as Dictionary).keys())
	var entry := (panel.get("_player_buttons") as Dictionary).get("lab_wood") as Button
	print("TRADE entry=", entry, " text=", entry.text if entry != null else "-")
	entry.pressed.emit()
	await process_frame
	print("TRADE after entry: sell_id=", panel.get("_sell_id"), " buying=", panel.get("_active_buying"), " qty=", panel.get("_quantity"), " selection=", (panel.get("_selection") as Label).text)
	var plus := _find_button_in(panel.get("_quantity_row") as Node, "+")
	print("TRADE plus=", plus, " text=", plus.text if plus != null else "-")
	if plus != null:
		plus.pressed.emit()
		await process_frame
	print("TRADE after plus: qty=", panel.get("_quantity"), " preview=", (panel.get("_preview") as Label).text)
	var action := _find_button(panel, "VENDRE")
	print("TRADE action=", action, " text=", action.text if action != null else "-")
	if action != null:
		action.pressed.emit()
		await process_frame
	print("TRADE after action: wood=", _count("lab_wood"), " credits=", _merchant.economy().player_credits(), " status=", (panel.get("_status") as Label).text)
	quit(0)
