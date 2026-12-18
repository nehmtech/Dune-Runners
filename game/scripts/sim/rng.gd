class_name Rng
extends RefCounted
## Deterministic splitmix64 generator. Identical on every platform (integer math only).

var state: int = 0


func _init(seed_value: int = 1) -> void:
	state = seed_value


func next_u31() -> int:
	state += -7046029254386353131  # 0x9E3779B97F4A7C15
	var z: int = state
	z = (z ^ ((z >> 30) & 0x3FFFFFFFF)) * -4658895280553007687  # 0xBF58476D1CE4E5B9
	z = (z ^ ((z >> 27) & 0x1FFFFFFFFF)) * -7723592293110705685  # 0x94D049BB133111EB
	z = z ^ ((z >> 31) & 0x1FFFFFFFF)
	return z & 0x7FFFFFFF


func randf() -> float:
	return float(next_u31()) / 2147483648.0


func randi_range(lo: int, hi: int) -> int:
	return lo + next_u31() % (hi - lo + 1)
