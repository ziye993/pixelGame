from pathlib import Path

path = Path(__file__).with_name("main.gd")
text = path.read_text(encoding="utf-8")

def swap(old, new, label):
    global text
    if old not in text:
        raise SystemExit(f"missing: {label}")
    text = text.replace(old, new, 1)

swap(
    "\t_group_tap_index = index\n\t_group_tap_ms = now\n\nfunc _select_building_blueprint",
    "\t_group_tap_index = index\n\t_group_tap_ms = now\n\n"
    "func _guardian_command_key(key: InputEventKey) -> bool:\n"
    "\tvar activity: Dictionary = _hud._activity_state\n"
    "\tif activity.is_empty() or not _is_local_guardian(activity):\n"
    "\t\treturn false\n"
    "\tif key.keycode == KEY_ESCAPE and _attack_move_armed:\n"
    "\t\t_attack_move_armed = false\n"
    "\t\t_hud.set_status(Locale.tr_key(\"status.attack.advance.canceled.690057\"))\n"
    "\t\treturn true\n"
    "\tif key.keycode == KEY_A and not key.ctrl_pressed and not key.alt_pressed:\n"
    "\t\t_attack_move_armed = not _attack_move_armed\n"
    "\t\tif _attack_move_armed:\n"
    "\t\t\t_hud.set_status(Locale.tr_key(\"status.attack.and.advance.left.click.on.the.groun.6c59df\"))\n"
    "\t\telse:\n"
    "\t\t\t_hud.set_status(Locale.tr_key(\"status.attack.advance.canceled.690057\"))\n"
    "\t\treturn true\n"
    "\tif key.keycode == KEY_S and not key.ctrl_pressed:\n"
    "\t\t_attack_move_armed = false\n"
    "\t\t_issue_guardian_order(\"stop\", get_viewport().get_mouse_position())\n"
    "\t\treturn true\n"
    "\tif key.keycode == KEY_H and not key.ctrl_pressed:\n"
    "\t\t_attack_move_armed = false\n"
    "\t\t_issue_guardian_order(\"hold\", get_viewport().get_mouse_position())\n"
    "\t\treturn true\n"
    "\tif key.keycode >= KEY_1 and key.keycode <= KEY_9:\n"
    "\t\tvar index := int(key.keycode - KEY_1 + 1)\n"
    "\t\tif key.ctrl_pressed:\n"
    "\t\t\t_assign_control_group(index)\n"
    "\t\t\treturn true\n"
    "\t\tif _control_groups.has(index):\n"
    "\t\t\t_recall_control_group(index)\n"
    "\t\t\treturn true\n"
    "\treturn false\n\n"
    "func _select_building_blueprint",
    "hotkey",
)

swap(
    "\t\t\tif event.pressed:\n"
    "\t\t\t\t_guardian_order_start = event.position\n"
    "\t\t\t\tif event.ctrl_pressed:\n"
    "\t\t\t\t\t_issue_guardian_order(\"waypoint\", event.position)\n"
    "\t\t\t\t\t_guardian_order_start = Vector2(-1, -1)\n"
    "\t\t\telse:\n"
    "\t\t\t\tif _guardian_order_start.x >= 0:\n"
    "\t\t\t\t\tif _guardian_order_start.distance_to(event.position) >= 8.0:\n"
    "\t\t\t\t\t\t_issue_guardian_order(\"area\", _guardian_order_start, event.position)\n"
    "\t\t\t\t\telse:\n"
    "\t\t\t\t\t\t_issue_guardian_order(\"move\", _guardian_order_start, event.position)\n"
    "\t\t\t\t_guardian_order_start = Vector2(-1, -1)\n",
    "\t\t\tif event.pressed:\n"
    "\t\t\t\t_attack_move_armed = false\n"
    "\t\t\t\t_guardian_order_start = event.position\n"
    "\t\t\t\tif event.shift_pressed:\n"
    "\t\t\t\t\t_issue_guardian_order(\"waypoint\", event.position)\n"
    "\t\t\t\t\t_guardian_order_start = Vector2(-1, -1)\n"
    "\t\t\telse:\n"
    "\t\t\t\tif _guardian_order_start.x >= 0:\n"
    "\t\t\t\t\tif _guardian_order_start.distance_to(event.position) >= 8.0:\n"
    "\t\t\t\t\t\t_issue_guardian_order(\"area\", _guardian_order_start, event.position)\n"
    "\t\t\t\t\telse:\n"
    "\t\t\t\t\t\t_order_at_cursor(event.position)\n"
    "\t\t\t\t_guardian_order_start = Vector2(-1, -1)\n",
    "right-click",
)

swap(
    "\t\t# A guardian is also given a profession weapon in small rooms. Left click\n"
    "\t\t# must fire that weapon; monster selection stays on the knife and on\n"
    "\t\t# right-click orders.\n"
    "\t\tif _hp > 0 and not activity.is_empty() and _is_local_guardian(activity) and not _has_engineer_build_mode() and not _is_activity_primary_weapon():\n"
    "\t\t\tif event.pressed:\n"
    "\t\t\t\t_guardian_selection_start = event.position\n"
    "\t\t\t\t_guardian_route_edit = _route_point_at(event.position)\n"
    "\t\t\t\tif not _guardian_route_edit.is_empty():\n"
    "\t\t\t\t\t_hud.set_status(Locale.tr_key(\"status.selected.waypoint.drag.to.move.pageup.page.50e0a3\"))\n"
    "\t\t\telse:\n"
    "\t\t\t\tif _guardian_selection_start.x >= 0:\n"
    "\t\t\t\t\tif not _guardian_route_edit.is_empty():\n"
    "\t\t\t\t\t\tif _guardian_selection_start.distance_to(event.position) >= 8.0:\n"
    "\t\t\t\t\t\t\t_update_selected_route_point(event.position)\n"
    "\t\t\t\t\telse:\n"
    "\t\t\t\t\t\t_select_guardian_monsters(_guardian_selection_start, event.position)\n"
    "\t\t\t\t_guardian_selection_start = Vector2(-1, -1)\n"
    "\t\t\tget_viewport().set_input_as_handled()\n"
    "\t\t\treturn\n",
    "\t\t# Guardians select with the left button even while holding a profession\n"
    "\t\t# gun. A click that hits no monster still fires that gun.\n"
    "\t\tif _hp > 0 and not activity.is_empty() and _is_local_guardian(activity) and not _has_engineer_build_mode():\n"
    "\t\t\tif event.pressed:\n"
    "\t\t\t\t_guardian_selection_start = event.position\n"
    "\t\t\t\t_guardian_route_edit = {} if _attack_move_armed else _route_point_at(event.position)\n"
    "\t\t\t\tif not _guardian_route_edit.is_empty():\n"
    "\t\t\t\t\t_hud.set_status(Locale.tr_key(\"status.selected.waypoint.drag.to.move.pageup.page.50e0a3\"))\n"
    "\t\t\telse:\n"
    "\t\t\t\tif _guardian_selection_start.x >= 0:\n"
    "\t\t\t\t\tif _attack_move_armed:\n"
    "\t\t\t\t\t\tvar attack_tile: Vector2i = _view.tile_at(event.position)\n"
    "\t\t\t\t\t\tvar attack_enemy := _enemy_at(attack_tile)\n"
    "\t\t\t\t\t\tvar attack_structure := _structure_at(attack_tile)\n"
    "\t\t\t\t\t\tif attack_enemy != \"\":\n"
    "\t\t\t\t\t\t\t_issue_guardian_order(\"attackPlayer\", event.position, event.position, attack_enemy)\n"
    "\t\t\t\t\t\telif attack_structure >= 0:\n"
    "\t\t\t\t\t\t\t_issue_guardian_order(\"attackStructure\", event.position, event.position, \"\", attack_structure)\n"
    "\t\t\t\t\t\telse:\n"
    "\t\t\t\t\t\t\t_issue_guardian_order(\"attackMove\", _guardian_selection_start, event.position)\n"
    "\t\t\t\t\t\t_attack_move_armed = false\n"
    "\t\t\t\t\telif not _guardian_route_edit.is_empty():\n"
    "\t\t\t\t\t\tif _guardian_selection_start.distance_to(event.position) >= 8.0:\n"
    "\t\t\t\t\t\t\t_update_selected_route_point(event.position)\n"
    "\t\t\t\t\telif not _apply_guardian_click(_guardian_selection_start, event.position, event.shift_pressed):\n"
    "\t\t\t\t\t\t_send_attack()\n"
    "\t\t\t\t_guardian_selection_start = Vector2(-1, -1)\n"
    "\t\t\tget_viewport().set_input_as_handled()\n"
    "\t\t\treturn\n",
    "left-click",
)

swap(
    "\telif key.keycode == KEY_F:",
    "\telif _guardian_command_key(key):\n"
    "\t\tget_viewport().set_input_as_handled()\n"
    "\telif key.keycode == KEY_F:",
    "key-dispatch",
)

tmp = path.with_name("main.gd.tmp")
tmp.write_bytes(text.encode("utf-8"))
print("wrote", tmp, "bytes", tmp.stat().st_size)
