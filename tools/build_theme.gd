extends SceneTree
## 依 UiTokens 產生 assets/theme.tres。改動顏色或字級後重新執行。
## 用法：godot --headless --path . --script res://tools/build_theme.gd

const OUTPUT: String = "res://assets/theme.tres"


func _initialize() -> void:
	quit(0 if ResourceSaver.save(ThemeBuilder.build(), OUTPUT) == OK else 1)
