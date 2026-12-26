class_name PrototypeState
extends RefCounted
## 畫面原型的暫時進度。只存在記憶體，不屬於 GameState，也不會寫入存檔。

## 已交談過的地點 ID。
var talked: Dictionary[String, bool] = {}
