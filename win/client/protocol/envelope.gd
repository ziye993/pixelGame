extends RefCounted
class_name Envelope

## The client may display these. It does not decide their outcome.
const SERVER_OWNS := [
	"damageEvent",
	"dropSpawned",
	"dropRemoved",
	"shopBuy",
	"shopPhase",
	"resourceBombWarning",
	"projectileSpawned",
	"meleeSwing",
]

static func server_owns(message_type: String) -> bool:
	return SERVER_OWNS.has(message_type)

static func actor_for(vision: Dictionary, player_id: String) -> Dictionary:
	for actor in vision.get("actors", []):
		if str(actor.get("id", "")) == player_id:
			return actor
	return {}
