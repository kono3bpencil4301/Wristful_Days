class_name GridPathfinder
extends RefCounted
## 固定次序 A*；曼哈顿启发一致。线性开放表 O(V² + E)，适合原型小地图。
func find_path(grid: GridModel, start: Vector2i, goal: Vector2i) -> Dictionary:
	if not grid.is_walkable(start):
		return _failure(&"invalid_start")
	if not grid.is_walkable(goal):
		return _failure(&"invalid_goal")
	var open: Array[Vector2i] = [start]
	var came: Dictionary = {}
	var scores: Dictionary = {start: 0}
	var closed: Dictionary = {}
	while not open.is_empty():
		var best := 0
		for i in range(1, open.size()):
			if _less(open[i], open[best], scores, goal): best = i
		var current := open[best]
		open.remove_at(best)
		if current == goal:
			var path: Array[Vector2i] = [current]
			while came.has(current):
				current = came[current]
				path.push_front(current)
			return {"ok": true, "cells": path, "cost": path.size() - 1, "reason": &""}
		closed[current] = true
		for next in grid.get_neighbors(current):
			if closed.has(next): continue
			var tentative: int = scores[current] + 1
			if not scores.has(next) or tentative < scores[next]:
				came[next] = current
				scores[next] = tentative
				if not open.has(next): open.append(next)
	return _failure(&"unreachable")

func _less(a: Vector2i, b: Vector2i, scores: Dictionary, goal: Vector2i) -> bool:
	var ha: int = absi(a.x - goal.x) + absi(a.y - goal.y)
	var hb: int = absi(b.x - goal.x) + absi(b.y - goal.y)
	var fa: int = scores[a] + ha
	var fb: int = scores[b] + hb
	if fa != fb: return fa < fb
	if ha != hb: return ha < hb
	if a.y != b.y: return a.y < b.y
	return a.x < b.x

func _failure(reason: StringName) -> Dictionary:
	return {"ok": false, "cells": [], "cost": -1, "reason": reason}
