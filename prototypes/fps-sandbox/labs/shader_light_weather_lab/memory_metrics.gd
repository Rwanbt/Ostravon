extends RefCounted
## Renderer accounting is process-local engine allocation, not resident VRAM.
## OS RSS is optional and sampled only at explicit review checkpoints.
static func engine()->Dictionary:
	return {
		"video_bytes":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),
		"texture_bytes":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),
		"buffer_bytes":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED),
		"static_bytes":OS.get_static_memory_usage(),
		"static_peak_bytes":OS.get_static_memory_peak_usage(),
		"resources":int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans":int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))}

static func linux_rss()->Dictionary:
	var result:Dictionary={}
	if OS.get_name()!="Linux": return result
	var file:=FileAccess.open("/proc/self/status",FileAccess.READ)
	if file==null: return result
	# procfs reports zero file length, so use bounded line reads.
	for i in 128:
		var line:=file.get_line()
		if line.is_empty(): break
		for key in ["VmRSS","VmHWM","RssAnon","RssFile","RssShmem"]:
			if line.begins_with(key+":"):
				var fields:=line.get_slice(":",1).strip_edges().split(" ",false)
				if fields.size()==2 and fields[0].is_valid_int() and fields[1]=="kB": result[key]=int(fields[0])*1024
	return result

static func display_mib(bytes:int)->String:
	return "%.1f Mio"%(float(bytes)/1048576.0) if bytes>0 else "—"
