extends RefCounted
## Files live alongside the local project, outside Git and the import cache.
const Profile=preload("res://labs/shader_light_weather_lab/lab_profile.gd")
const DEFAULT_DIR:="res://.local_profiles/shader-light-weather"
const DIRECTORY_ENV:="OSTRAVON_SHADER_LAB_PROFILE_DIR"
const MAX_BYTES:=65536
var directory:String
var last_error:=""

func _init(path:String="")->void:
	if not path.is_empty():
		directory=path
		return
	var configured:=OS.get_environment(DIRECTORY_ENV)
	directory=configured if configured.is_absolute_path() and not configured.begins_with("user://") else DEFAULT_DIR

static func valid_name(name:String)->bool:
	return RegEx.create_from_string("^[A-Za-z0-9][A-Za-z0-9 _-]{0,47}$").search(name)!=null and name==name.strip_edges()

func names()->Array[String]:
	var result:Array[String]=[]
	var dir:=DirAccess.open(directory)
	if dir==null: return result
	for file in dir.get_files():
		if file.ends_with(".json") and valid_name(file.get_basename()): result.append(file.get_basename())
	result.sort()
	return result

func save(name:String,data:Dictionary,overwrite:bool=false)->bool:
	last_error=""
	var checked:=Profile.normalized(data)
	if not valid_name(name) or checked.is_empty(): return _fail("Nom ou profil invalide.")
	if DirAccess.make_dir_recursive_absolute(directory)!=OK: return _fail("Dossier de profils inaccessible.")
	var path:=directory.path_join(name+".json")
	if FileAccess.file_exists(path) and not overwrite: return _fail("Ce profil existe déjà.")
	var temporary:=path+".tmp"
	var file:=FileAccess.open(temporary,FileAccess.WRITE)
	if file==null: return _fail("Écriture impossible.")
	file.store_string(JSON.stringify({"version":Profile.VERSION,"settings":checked},"\t"))
	var error:=file.get_error()
	file.close()
	if error!=OK or DirAccess.rename_absolute(temporary,path)!=OK:
		DirAccess.remove_absolute(temporary)
		return _fail("Enregistrement impossible, profil précédent conservé.")
	return true

func load_profile(name:String)->Dictionary:
	last_error=""
	if not valid_name(name):
		_fail("Nom de profil invalide.")
		return {}
	var path:=directory.path_join(name+".json")
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()>MAX_BYTES:
		_fail("Profil absent ou fichier trop volumineux.")
		return {}
	var document:Variant=JSON.parse_string(file.get_as_text())
	file.close()
	if not document is Dictionary or (document.get("version")!=1 and document.get("version")!=2 and document.get("version")!=3 and document.get("version")!=4 and document.get("version")!=5 and document.get("version")!=6 and document.get("version")!=7 and document.get("version")!=8 and document.get("version")!=9 and document.get("version")!=10 and document.get("version")!=11 and document.get("version")!=12 and document.get("version")!=13 and document.get("version")!=Profile.VERSION):
		_fail("Version de profil non prise en charge.")
		return {}
	var result:Dictionary
	match int(document.version):
		1: result=Profile.migrate_v1(document.get("settings"))
		2: result=Profile.migrate_v2(document.get("settings"))
		3: result=Profile.migrate_v3(document.get("settings"))
		4: result=Profile.migrate_v4(document.get("settings"))
		5: result=Profile.migrate_v5(document.get("settings"))
		6: result=Profile.migrate_v6(document.get("settings"))
		7: result=Profile.migrate_v7(document.get("settings"))
		8: result=Profile.migrate_v8(document.get("settings"))
		9: result=Profile.migrate_v9(document.get("settings"))
		10: result=Profile.migrate_v10(document.get("settings"))
		11: result=Profile.migrate_v11(document.get("settings"))
		12: result=Profile.migrate_v12(document.get("settings"))
		13: result=Profile.migrate_v13(document.get("settings"))
		_: result=Profile.normalized(document.get("settings"))
	if result.is_empty(): _fail("Paramètres de profil invalides.")
	return result

func remove(name:String)->bool:
	last_error=""
	if not valid_name(name) or DirAccess.remove_absolute(directory.path_join(name+".json"))!=OK: return _fail("Suppression impossible.")
	return true

func _fail(message:String)->bool:
	last_error=message
	return false
