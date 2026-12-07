class_name ServerLaunchConfig
extends RefCounted

## Launch settings shared by the dedicated server and the health probe.
## Command-line arguments override the environment, which systemd fills from
## /etc/ostravon/<channel>.env. See docs/adr/0001-pull-deployment.md.

const PORT_VARIABLE := "OSTRAVON_PORT"
const CHANNEL_VARIABLE := "OSTRAVON_CHANNEL"
const RELEASE_VARIABLE := "OSTRAVON_RELEASE"
const DEFAULT_CHANNEL := "local"
const PROBE_FLAG := "--probe"

var port := ArenaNetworkSession.DEFAULT_PORT
var channel := DEFAULT_CHANNEL
## Release identifier written by the deploy script, for logs only: compatibility
## always uses the version compiled into the build.
var release := ""
var probe_address := ""
var probe_port := 0
var error := ""


func is_probe() -> bool:
	return not probe_address.is_empty()


static func parse(arguments: PackedStringArray, environment: Dictionary) -> ServerLaunchConfig:
	var config := ServerLaunchConfig.new()
	config._apply_port(str(environment.get(PORT_VARIABLE, "")))
	config.channel = _non_empty(str(environment.get(CHANNEL_VARIABLE, "")), DEFAULT_CHANNEL)
	config.release = str(environment.get(RELEASE_VARIABLE, ""))
	for index in arguments.size():
		var argument := arguments[index]
		if argument.begins_with("--port="):
			config._apply_port(argument.trim_prefix("--port="))
		elif argument.begins_with("--channel="):
			config.channel = _non_empty(argument.trim_prefix("--channel="), DEFAULT_CHANNEL)
		elif argument.begins_with("--release="):
			config.release = argument.trim_prefix("--release=")
		elif is_probe_argument(argument) and argument != PROBE_FLAG:
			config._apply_probe(argument.trim_prefix(PROBE_FLAG + "="))
		elif argument == PROBE_FLAG:
			config._apply_probe(arguments[index + 1] if index + 1 < arguments.size() else "")
	return config


## True for "--probe host:port" and "--probe=host:port". The network test
## probes pass --probe=<role> without a colon and must not match.
static func is_probe_argument(argument: String) -> bool:
	return argument == PROBE_FLAG or (argument.begins_with(PROBE_FLAG + "=") and argument.contains(":"))


## Reads the process environment for the variables parse() understands.
static func process_environment() -> Dictionary:
	var environment := {}
	for variable in [PORT_VARIABLE, CHANNEL_VARIABLE, RELEASE_VARIABLE]:
		if OS.has_environment(variable):
			environment[variable] = OS.get_environment(variable)
	return environment


static func _non_empty(value: String, fallback: String) -> String:
	return fallback if value.strip_edges().is_empty() else value.strip_edges()


static func _valid_port(text: String) -> bool:
	return text.is_valid_int() and int(text) >= 1 and int(text) <= 65535


func _apply_port(text: String) -> void:
	if text.is_empty():
		return
	if _valid_port(text):
		port = int(text)
	else:
		error = "Port UDP invalide : %s." % text


func _apply_probe(target: String) -> void:
	var separator := target.rfind(":")
	var host := target.left(separator) if separator > 0 else ""
	var port_text := target.substr(separator + 1) if separator > 0 else ""
	if host.is_empty() or not _valid_port(port_text):
		error = "Cible de sonde invalide : %s (attendu hôte:port)." % target
		return
	probe_address = host
	probe_port = int(port_text)
