class_name StoryProgress
extends RefCounted
## 劇情的已讀紀錄與選擇結果。

## 讀過的節點 ID。
var read: Dictionary[String, bool] = {}
## 有選項的節點對應最近一次選擇的選項 ID。
var choices: Dictionary[String, String] = {}


func copy() -> StoryProgress:
	var other: StoryProgress = StoryProgress.new()
	other.read = read.duplicate()
	other.choices = choices.duplicate()
	return other
