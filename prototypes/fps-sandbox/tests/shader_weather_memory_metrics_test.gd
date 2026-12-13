extends SceneTree
const NvidiaMemory=preload("res://tests/shader_weather_nvidia_memory.gd")
const Metrics=preload("res://labs/shader_light_weather_lab/memory_metrics.gd")
func _initialize()->void:
	var xml:="<nvidia_smi_log><gpu><processes><process_info><pid>7</pid><used_memory>123 MiB</used_memory></process_info><process_info><pid>8</pid><used_memory>999 MiB</used_memory></process_info></processes></gpu><gpu><processes><process_info><pid>7</pid><used_memory>12 MiB</used_memory></process_info></processes></gpu></nvidia_smi_log>"
	var result:=NvidiaMemory.parse_for_pid(xml,7)
	var checks:Array[bool]=[result.get("driver_reported_mib",0)==135,result.get("gpu_entries",0)==2,NvidiaMemory.parse_for_pid(xml,9).is_empty(),NvidiaMemory.parse_for_pid("<bad>",7).is_empty(),Metrics.display_mib(1048576)=="1.0 Mio",Metrics.display_mib(0)=="—"]
	print("Memory metrics: %d passed, %d failed." % [checks.count(true), checks.count(false)])
	quit(0 if checks.count(true)==checks.size() else 1)
