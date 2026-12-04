extends Camera2D
## 投影实验的相机仅影响视图，不修改逻辑网格。

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo: return
	match event.keycode:
		KEY_LEFT: position.x -= 64.0
		KEY_RIGHT: position.x += 64.0
		KEY_UP: position.y -= 32.0
		KEY_DOWN: position.y += 32.0
		KEY_EQUAL, KEY_KP_ADD: zoom = (zoom * 1.25).clamp(Vector2(0.25, 0.25), Vector2(4.0, 4.0))
		KEY_MINUS, KEY_KP_SUBTRACT: zoom = (zoom / 1.25).clamp(Vector2(0.25, 0.25), Vector2(4.0, 4.0))
