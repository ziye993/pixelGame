from pathlib import Path

path = Path("main.gd")
text = path.read_text(encoding="utf-8")

def swap(old, new, label):
    global text
    if old not in text:
        raise SystemExit("missing: " + label)
    text = text.replace(old, new, 1)

swap(
    'const HudScript = preload("res://ui/temporary_hud.gd")\n',
    'const HudScript = preload("res://ui/temporary_hud.gd")\n'
    'const HealthBarsScript = preload("res://ui/health_bars.gd")\n',
    "preload",
)
swap(
    "var _hud: CanvasLayer\n",
    "var _hud: CanvasLayer\n"
    "var _health_bars: Control\n",
    "var",
)
swap(
    "\t_hud = HudScript.new()\n"
    "\tadd_child(_hud)\n"
    "\t_hud.build()\n",
    "\t_hud = HudScript.new()\n"
    "\tadd_child(_hud)\n"
    "\t_health_bars = HealthBarsScript.new()\n"
    "\t_hud.add_child(_health_bars)\n"
    "\t_health_bars.build(_view)\n"
    "\t_hud.build()\n",
    "ready",
)
swap(
    "\t_last_hp = next_hp\n"
    "\t_hp = next_hp\n"
    "\t_view.marker.visible = showing_player\n",
    "\t_last_hp = next_hp\n"
    "\t_hp = next_hp\n"
    "\t_view.marker.visible = showing_player\n"
    "\t_sync_health_bars(activity_state)\n",
    "sync-call",
)
swap(
    "func _draw_point(x: float, y: float) -> Vector3:\n",
    "func _sync_health_bars(activity_state) -> void:\n"
    "\tvar activity: Dictionary = activity_state if activity_state is Dictionary else {}\n"
    "\tvar caps: Dictionary = activity.get(\"playerMaxHp\", {})\n"
    "\tvar actors := {}\n"
    "\tfor actor_id in _actors.keys():\n"
    "\t\tvar actor: Dictionary = _actors[actor_id]\n"
    "\t\tvar hp := int(actor.get(\"hp\", 0))\n"
    "\t\tvar max_hp := int(caps.get(str(actor_id), 100))\n"
    "\t\tactors[str(actor_id)] = {\"hp\": hp, \"max\": maxi(max_hp, hp)}\n"
    "\t_view.set_health_roster(_player_id, _hp, actors, activity)\n\n"
    "func _draw_point(x: float, y: float) -> Vector3:\n",
    "sync-fn",
)
swap(
    '\t_player_id = ""\n'
    "\t_view.marker.hide()\n",
    '\t_player_id = ""\n'
    "\t_view.marker.hide()\n"
    "\t_view.set_health_roster(\"\", 0, {}, {})\n",
    "disconnect",
)

tmp = Path("main.gd.tmp")
tmp.write_bytes(text.encode("utf-8"))
print("wrote", tmp.stat().st_size)
