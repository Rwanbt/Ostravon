extends SceneTree
const HdrOutput=preload("res://systems/lighting/cinematic_hdr_output.gd")

func _initialize()->void:
	_run.call_deferred()

func _run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1 or RegEx.create_from_string("^res://[.]godot/cinematic-hdr-[a-zA-Z0-9_-]+[.]json$").search(args[0])==null or FileAccess.file_exists(args[0]) or DisplayServer.get_name()=="headless":
		quit(1)
		return
	var controller:=HdrOutput.new()
	var before:=HdrOutput.capabilities(root)
	if not controller.apply(root,true):
		quit(1)
		return
	for i in 12: await RenderingServer.frame_post_draw
	var requested:=HdrOutput.capabilities(root)
	controller.restore()
	for i in 12: await RenderingServer.frame_post_draw
	var restored:=HdrOutput.capabilities(root)
	var checks:Dictionary={"request_applied":requested.requested,"state_restored":restored.requested==before.requested and restored.hdr_2d==before.hdr_2d,
		"sdr_fallback":requested.enabled or is_equal_approx(float(requested.output_max_linear),1.0)}
	var report:=FileAccess.open(args[0],FileAccess.WRITE)
	if report==null:
		quit(1)
		return
	report.store_string(JSON.stringify({"before":before,"requested":requested,"restored":restored,"checks":checks},"\t"))
	report.close()
	print("HDR OUTPUT ",requested," ",checks)
	quit(0 if not checks.values().has(false) else 1)
