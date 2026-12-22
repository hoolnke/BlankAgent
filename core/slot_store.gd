extends RefCounted

# Only a successfully read revision may be replaced. Missing and unreadable
# files have different meanings, including when another process writes a slot.
const Codec = preload("res://core/slot_codec.gd")
var created = 0.0
var unknown = {}
var path: String
var revision: String
var writable := false

func _init(slot_path: String):
	path = ProjectSettings.globalize_path(slot_path)

func read():
	writable = false
	if not FileAccess.file_exists(path):
		if DirAccess.dir_exists_absolute(path):
			return null
		revision = ""
		return {}
	var bytes = FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	revision = Codec.digest(bytes).hex_encode()
	unknown.clear()
	var state = Codec.decode(bytes,unknown)
	if state == null:
		return null
	created = state.get("created_at",0.0)
	if not (created is int or created is float) or not is_finite(created):
		return null
	return state

func write(state: Dictionary, reset = false) -> bool:
	if not writable:
		return false
	var payload = Codec.encode(state,0.0 if reset else created,{} if reset else unknown)
	if payload.is_empty():
		return false
	var temp = path + ".%d.tmp" % OS.get_process_id()
	var file = FileAccess.open(temp,FileAccess.WRITE)
	if not file:
		return false
	file.store_buffer(payload)
	file.flush()
	var ok = file.get_error() == OK
	file.close()
	if ok:
		ok = FileAccess.get_file_as_bytes(temp) == payload
	if not ok or not matches_disk():
		DirAccess.remove_absolute(temp)
		return false
	if DirAccess.rename_absolute(temp,path) != OK:
		DirAccess.remove_absolute(temp)
		return false
	if reset:
		unknown.clear()
	if reset or created<=0:
		created = state.at
	revision = Codec.digest(payload).hex_encode()
	return true

func matches_disk() -> bool:
	if revision.is_empty():
		return not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path)
	return FileAccess.get_sha256(path) == revision
