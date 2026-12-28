extends SceneTree
## 把匯入後的貼圖還原成 PNG。只供壓縮實驗使用。
## Basis Universal 由執行環境決定解成哪種格式，桌面為 BC7，手機會是 ASTC 或 ETC2，結果可能不同。
## 用法：godot --headless --path 實驗專案 --script dump_textures.gd -- 清單.json
## 清單為 {"輸入 ctex": "輸出 png"}。


func _initialize() -> void:
	var jobs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	for source: String in jobs:
		var texture: CompressedTexture2D = CompressedTexture2D.new()
		if texture.load(source) != OK:
			push_error("無法讀取 %s" % source)
			quit(1)
			return
		var image: Image = texture.get_image()
		var bytes: int = image.get_data_size()
		# 先移除 mipmap。Godot 4.7.2 解壓最小幾層的 ASTC 會報錯。
		image.clear_mipmaps()
		if image.is_compressed():
			image.decompress()
		image.save_png(jobs[source])
		print("DUMP\t%s\t%d" % [source, bytes])
	quit(0)
