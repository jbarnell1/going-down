# HN1: one step's world as text, for every player at once.
#
# Nearly all of the world is the same for everybody. It is encoded and written once, cut at the places where a player's
# own blocks go (net/host.gd _own_blocks: the nerve, and exposure with the false sights), and each player's text is put
# together from the cut pieces and their own blocks. The text is, byte for byte, what Protocol.world_json writes for that
# player's own world (tests/test_host_texts.gd compares it for every player and step of real rooms).
#
# A block this file does not know (OWN) is still written right: that player's whole world is then written on its own, as
# every player's was before. To make a new private block quick, give Protocol.enc_own its encoding and add its key here.
extends RefCounted

const Protocol = preload("res://net/protocol.gd")
const JsJson = preload("res://net/jsjson.gd")

## The private blocks that can be put into the cut text, each with something in its shape, only to find its place.
const OWN := {
	"split": {"e": 0.0, "calm": false, "sights": []},
	"nerve": [0.0],
}

var _shared: Dictionary
## Everything before the extensions, up to and with the opening brace; empty until the first text is asked for.
var _head := ""
## The extensions in their order: a run of the shared ones as text, or the key of a private one (a StringName).
var _pieces: Array = []
var _any_shared := false
var _whole := ""

func _init(shared: Dictionary) -> void:
	_shared = shared

## The world's text for a player with these blocks of their own ({} for none: a spectator, or a run without any).
func text(own: Dictionary) -> String:
	for k: String in own:
		if not OWN.has(k) or _shared.has(k):
			var w := _shared.duplicate()
			w.merge(own, true)
			return Protocol.world_json(w)
	if own.is_empty() and not _whole.is_empty():
		return _whole
	if _head.is_empty():
		_cut()
	if own.is_empty():
		# Without an extension the world ends earlier (Protocol.enc_world fills up to them only when there is one).
		_whole = _joined(own) if _any_shared else Protocol.world_json(_shared)
		return _whole
	return _joined(own)

func _joined(own: Dictionary) -> String:
	var parts := PackedStringArray()
	for piece: Variant in _pieces:
		if piece is String:
			parts.append(piece)
		elif own.has(String(piece)):
			var k := String(piece)
			parts.append(JsJson.quote(k) + ":" + JsJson.stringify(Protocol.enc_own(k, own[k])))
	return _head + ",".join(parts) + "}]"

func _cut() -> void:
	var w := _shared.duplicate()
	w.merge(OWN, true)
	var enc := Protocol.enc_world(w)
	var extensions: Dictionary = enc.pop_back()
	_head = JsJson.stringify(enc)
	_head = _head.left(_head.length() - 1) + ",{"
	var together := PackedStringArray()
	for k: String in extensions:
		if OWN.has(k):
			if not together.is_empty():
				_pieces.append(",".join(together))
				together = PackedStringArray()
			_pieces.append(StringName(k))
		else:
			together.append(JsJson.quote(k) + ":" + JsJson.stringify(extensions[k]))
			_any_shared = true
	if not together.is_empty():
		_pieces.append(",".join(together))
