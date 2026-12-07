class_name RTWorldSnapshotChunker
extends RefCounted

const MAX_DECODED_PAYLOAD_BYTES: int = 512 * 1024
## Bit alto do cabecalho: corpo em ZSTD em vez de FastLZ. Tamanhos reais nunca
## passam de MAX_DECODED_PAYLOAD_BYTES, entao o bit e livre. No snapshot de 120
## inimigos o ZSTD gera 12,8 KB contra 19,8 KB do FastLZ, com o mesmo custo de
## CPU; um decodificador antigo le tamanho invalido e descarta o pacote.
const ZSTD_FLAG: int = 0x80000000
const SIZE_MASK: int = 0x7fffffff


static func encode(enemies_data, boss_data, bullets_data) -> PackedByteArray:
	return _wrap(var_to_bytes([enemies_data, boss_data, bullets_data]))


static func decode(payload: PackedByteArray) -> Array:
	var raw_payload: PackedByteArray = _unwrap(payload)
	if raw_payload.is_empty():
		return []
	var decoded = bytes_to_var(raw_payload)
	if not decoded is Array or decoded.size() != 3:
		return []
	return decoded


static func encode_variant(value: Variant) -> PackedByteArray:
	return _wrap(var_to_bytes(value))


static func decode_variant(payload: PackedByteArray) -> Variant:
	var raw_payload: PackedByteArray = _unwrap(payload)
	if raw_payload.is_empty():
		return null
	return bytes_to_var(raw_payload)


static func _wrap(raw_payload: PackedByteArray) -> PackedByteArray:
	var payload: = PackedByteArray()
	payload.resize(4)
	payload.encode_u32(0, raw_payload.size() | ZSTD_FLAG)
	payload.append_array(raw_payload.compress(FileAccess.COMPRESSION_ZSTD))
	return payload


## Aceita o formato novo (ZSTD) e o antigo (FastLZ, sem o bit).
static func _unwrap(payload: PackedByteArray) -> PackedByteArray:
	if payload.size() <= 4:
		return PackedByteArray()
	var header: int = payload.decode_u32(0)
	var decoded_size: int = header & SIZE_MASK
	if decoded_size <= 0 or decoded_size > MAX_DECODED_PAYLOAD_BYTES:
		return PackedByteArray()
	var mode: int = FileAccess.COMPRESSION_ZSTD if (header & ZSTD_FLAG) != 0 else FileAccess.COMPRESSION_FASTLZ
	return payload.slice(4).decompress(decoded_size, mode)


static func split(payload: PackedByteArray, chunk_payload_bytes: int) -> Array:
	var chunks: Array = []
	var safe_size: int = maxi(1, chunk_payload_bytes)
	for offset in range(0, payload.size(), safe_size):
		chunks.append(payload.slice(offset, mini(payload.size(), offset + safe_size)))
	if chunks.is_empty():
		chunks.append(PackedByteArray())
	return chunks


static func join(chunks_by_index: Dictionary, chunk_count: int, max_chunk_count: int) -> PackedByteArray:
	if chunk_count <= 0 or chunk_count > max_chunk_count or chunks_by_index.size() != chunk_count:
		return PackedByteArray()
	var payload: = PackedByteArray()
	for chunk_index in range(chunk_count):
		if not chunks_by_index.has(chunk_index):
			return PackedByteArray()
		var chunk = chunks_by_index[chunk_index]
		if not chunk is PackedByteArray:
			return PackedByteArray()
		payload.append_array(chunk)
	return payload
