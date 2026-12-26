class_name SaveEnvelope
extends RefCounted
## 存檔的外層格式：固定檔頭、校驗碼與 JSON 內容。整個檔案仍是合法 JSON。
##
## 檔頭 {"schema":數字, 永久不變。新版遊戲改動其他任何部分，舊版仍能認出「這是新版存檔」。

const HEADER_LENGTH: int = 128

var status: LoadResult.Status = LoadResult.Status.DAMAGED
var error: String
var schema: int
var body: Dictionary


static func pack(schema_version: int, content: Dictionary) -> PackedByteArray:
	var prefix: String = _prefix(schema_version)
	var rest: String = JSON.stringify(content).substr(1)
	return (prefix + _checksum_field((prefix + rest).sha256_text()) + rest).to_utf8_buffer()


static func unpack(bytes: PackedByteArray, supported_schema: int) -> SaveEnvelope:
	var envelope: SaveEnvelope = SaveEnvelope.new()
	envelope._read(bytes, supported_schema)
	return envelope


func _read(bytes: PackedByteArray, supported_schema: int) -> void:
	var header: String = bytes.slice(0, HEADER_LENGTH).get_string_from_ascii()
	var found: RegExMatch = RegEx.create_from_string("^\\{\"schema\":(\\d{1,9}),").search(header)
	if found == null:
		error = "檔頭不正確"
		return
	schema = found.get_string(1).to_int()
	# 新版的校驗方式可能不同，因此先看版本再驗證內容。
	if schema > supported_schema:
		status = LoadResult.Status.NEWER_SCHEMA
		error = "存檔格式 %d 較新，目前只支援到 %d" % [schema, supported_schema]
		return

	var prefix: PackedByteArray = _prefix(schema).to_ascii_buffer()
	var rest: PackedByteArray = bytes.slice(prefix.size() + _checksum_field("0".repeat(64)).length())
	var hashing: HashingContext = HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(prefix + rest)
	var expected: String = _prefix(schema) + _checksum_field(hashing.finish().hex_encode())
	if not header.begins_with(expected):
		error = "校驗碼不符"
		return
	var json: JSON = JSON.new()
	if json.parse("{" + rest.get_string_from_utf8()) != OK or not json.data is Dictionary:
		error = "JSON 內容不正確"
		return
	body = json.data
	status = LoadResult.Status.LOADED


static func _prefix(schema_version: int) -> String:
	return "{\"schema\":%d," % schema_version


static func _checksum_field(checksum: String) -> String:
	return "\"checksum\":\"%s\"," % checksum
