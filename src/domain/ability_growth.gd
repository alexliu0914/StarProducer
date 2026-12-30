class_name AbilityGrowth
extends RefCounted
## 一項能力在一週內的變化，供預覽與週報顯示。只列出這週上過課的能力。

var ability: String
var before: int
var after: int
var grade_before: String
var grade_after: String
## 因為這週的成長而達到門檻的課程，由低到高。內容是副本。
var unlocked: Array[Courses.Course] = []


func gain() -> int:
	return after - before


func is_promoted() -> bool:
	return grade_before != grade_after
