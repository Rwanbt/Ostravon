extends RefCounted
## Optional diagnostic outside timed sections. Do not retain other processes' data.
static func parse_for_pid(xml:String,pid:int)->Dictionary:
	var parser:=XMLParser.new()
	if parser.open_buffer(xml.to_utf8_buffer())!=OK: return {}
	var inside:=false
	var field:=""
	var item:Dictionary={}
	var matches:Array[int]=[]
	while parser.read()==OK:
		match parser.get_node_type():
			XMLParser.NODE_ELEMENT:
				var name:=parser.get_node_name()
				if name=="process_info":
					inside=true
					item={}
				elif inside and name in ["pid","used_memory"]: field=name
			XMLParser.NODE_TEXT:
				if inside and not field.is_empty(): item[field]=parser.get_node_data().strip_edges()
			XMLParser.NODE_ELEMENT_END:
				if parser.get_node_name()=="process_info" and inside:
					if str(item.get("pid",""))==str(pid):
						var parts:=str(item.get("used_memory","")).split(" ",false)
						if parts.size()==2 and parts[0].is_valid_int() and parts[1]=="MiB": matches.append(int(parts[0]))
					inside=false
				field=""
	if matches.is_empty(): return {}
	var total:=0
	for value in matches: total+=value
	return {"driver_reported_mib":total,"gpu_entries":matches.size()}

static func sample()->Dictionary:
	if OS.get_name()!="Linux": return {}
	var lines:Array=[]
	if OS.execute("nvidia-smi",["-q","-x"],lines,false)!=0 or lines.is_empty(): return {}
	return parse_for_pid(str(lines[0]),OS.get_process_id())
