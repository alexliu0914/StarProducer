class_name StoryProgress
extends RefCounted
## 劇情的已讀紀錄與選擇結果。

## 讀過的節點 ID，對應讀到那天是準備期第幾天。
var read: Dictionary[String, int] = {}
## 有選項的節點對應最近一次選擇的選項 ID。
var choices: Dictionary[String, String] = {}
## 會留下記憶的場景中，當時因條件不符而略過的節點 ID。重看時仍然略過。
var skipped: Dictionary[String, bool] = {}


func copy() -> StoryProgress:
	var other: StoryProgress = StoryProgress.new()
	other.read = read.duplicate()
	other.choices = choices.duplicate()
	other.skipped = skipped.duplicate()
	return other
