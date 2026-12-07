class_name SettingsValues
extends RefCounted

## Type checks shared by every settings owner that reads untrusted values.


static func is_finite_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(float(value))
