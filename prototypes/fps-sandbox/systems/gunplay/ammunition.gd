class_name GunplayAmmunition
extends RefCounted

var loaded: int
var reserve: int


func stock(capacity: int, spare: int) -> void:
	loaded = capacity
	reserve = spare


func reconcile_capacity(capacity: int) -> void:
	if loaded > capacity:
		reserve += loaded - capacity
		loaded = capacity


func consume(infinite: bool) -> bool:
	if infinite:
		return true
	if loaded <= 0:
		return false
	loaded -= 1
	return true


func refill(capacity: int) -> void:
	var count := mini(reserve, capacity - loaded)
	loaded += count
	reserve -= count
