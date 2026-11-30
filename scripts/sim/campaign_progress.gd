class_name CampaignProgress
extends RefCounted
## Campaign completion outlives individual matches and save slots.

const PATH := "user://campaign.json"


static func read(path: String = PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if raw is Dictionary and raw.get("completed") is Dictionary:
		return raw["completed"]
	return {}


static func unlocked(id: String, completed: Dictionary) -> bool:
	var previous: String = ""
	for entry: Dictionary in Campaign.missions():
		if String(entry["id"]) == id:
			return previous == "" or completed.has(previous)
		previous = String(entry["id"])
	return false


## Reads the latest completion before merging, so an older match save or a
## replay with fewer bonus stars cannot overwrite a better result.
static func record(id: String, stars: int, path: String = PATH) -> Error:
	var mission: Dictionary = Campaign.mission(id)
	if mission.is_empty():
		return ERR_INVALID_PARAMETER
	var completed: Dictionary = read(path)
	var best: int = clampi(stars, 0, (mission.get("bonus", []) as Array).size())
	if int(completed.get(id, -1)) >= best:
		return OK
	completed[id] = best
	var temporary: String = path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"completed": completed}, "\t"))
	var err: Error = file.get_error()
	file.close()
	if err != OK:
		return err
	err = DirAccess.rename_absolute(temporary, path)
	if err == OK and OS.has_feature("web"):
		JavaScriptBridge.eval("if (window.FS && FS.syncfs) { FS.syncfs(false, function(){}); }", true)
	return err
