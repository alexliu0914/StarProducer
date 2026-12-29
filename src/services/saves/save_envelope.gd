class_name SaveEnvelope
extends RefCounted
## 存檔的外層格式：固定檔頭、校驗碼與 JSON 內容。整個檔案仍是合法 JSON。
##
## 檔頭 {"schema":數字, 永久不變。新版遊戲改動其他任何部分，舊版仍能認出「這是新版存檔」。

const HEADER_LENGTH: int = 128
## JSON 數字能精確表示的最大整數。存檔的整數都不超過它。
const MAX_INT: int = 9007199254740991

var status: LoadResult.Status = LoadResult.Status.DAMAGED
var error: String
var schema: int
var body: Dictionary


static func pack(schema_version: int, content: Dictionary) -> PackedByteArray:
	var rest: PackedByteArray = JSON.stringify(content).substr(1).to_utf8_buffer()
	var header: String = _prefix(schema_version) + "\"checksum\":\"%s\"," % _checksum(schema_version, rest)
	return header.to_ascii_buffer() + rest


static func unpack(bytes: PackedByteArray, supported_schema: int) -> SaveEnvelope:
	var envelope: SaveEnvelope = SaveEnvelope.new()
	envelope._read(bytes, supported_schema)
	return envelope


func _read(bytes: PackedByteArray, supported_schema: int) -> void:
	var header: RegExMatch = RegEx.create_from_string("^\\{\"schema\":(0|[1-9]\\d{0,8}),(?:\"checksum\":\"([0-9a-f]{64})\",)?") \
		.search(bytes.slice(0, HEADER_LENGTH).get_string_from_ascii())
	if header == null:
		error = "檔頭不正確"
		return
	schema = header.get_string(1).to_int()
	var checksum: String = header.get_string(2)
	var rest: PackedByteArray = bytes.slice(header.get_end())
	if schema > supported_schema:
		# 新版的校驗方式可能不同，因此不驗證內容。但若換成支援的版本號就完全吻合，代表損壞的是版本號本身。
		for supported: int in supported_schema + 1:
			if checksum == _checksum(supported, rest):
				error = "檔頭的版本號損壞"
				return
		status = LoadResult.Status.NEWER_SCHEMA
		error = "存檔格式 %d 較新，目前只支援到 %d" % [schema, supported_schema]
		return
	if checksum != _checksum(schema, rest):
		error = "校驗碼不符"
		return
	var json: JSON = JSON.new()
	if json.parse("{" + rest.get_string_from_utf8()) != OK or not json.data is Dictionary:
		# 校驗碼正確，代表檔案就是這樣寫入的，不是寫到一半或位元損壞。
		status = LoadResult.Status.REJECTED
		error = "JSON 內容不正確"
		return
	body = json.data
	status = LoadResult.Status.LOADED


static func _checksum(schema_version: int, rest: PackedByteArray) -> String:
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(_prefix(schema_version).to_ascii_buffer() + rest)
	return hashing.finish().hex_encode()


static func _prefix(schema_version: int) -> String:
	return "{\"schema\":%d," % schema_version
