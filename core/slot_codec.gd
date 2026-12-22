extends RefCounted

# Keep the first Variant readable by v2. New fields live in indexed sections
# after it. Offsets are relative to the first byte following that Variant.
const SECTIONS = {
	"resources":["balances"],
	"progress":["levels_by_id","bag_by_id","placed_by_id"],
	"time":["pending_time","random_state","pending_debug"],
	"desktop":["window_ids"]
}
const DIGEST_SIZE = 32
const MAX_SECTION_SIZE = 64*1024*1024

static func digest(bytes):
	var context = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(bytes)
	return context.finish()

static func encode(state,created,unknown):
	var header = state.duplicate()
	header.data = state.data.duplicate()
	header.created_at = created if created>0 else state.at
	header.game_version = ProjectSettings.get_setting("application/config/version")
	header.block_index = {}
	var body = PackedByteArray()
	for key in SECTIONS:
		var source = header.data if key in ["resources","progress"] else header
		var section = {}
		for field in SECTIONS[key]:
			if source.has(field):
				section[field] = source[field]
				source.erase(field)
		if section.is_empty():
			continue
		var raw = var_to_bytes(section)
		if raw.size()>MAX_SECTION_SIZE:
			return PackedByteArray()
		var compressed = raw.compress(FileAccess.COMPRESSION_ZSTD)
		var bytes = compressed if compressed.size()>0 and compressed.size()<raw.size() else raw
		header.block_index[key] = {"offset":body.size(),"size":bytes.size(),"raw":raw.size(),"version":1}
		body.append_array(bytes)
	for key in unknown:
		var block = unknown[key]
		var metadata = block.metadata.duplicate()
		metadata.offset = body.size()
		header.block_index[key] = metadata
		body.append_array(block.bytes)
	var payload = var_to_bytes(header)
	var result = PackedByteArray()
	result.resize(4)
	result.encode_u32(0,payload.size())
	result.append_array(payload)
	result.append_array(body)
	result.append_array(digest(result))
	return result

static func decode(bytes,unknown):
	if bytes.size()<8:
		return null
	var start = 4+bytes.decode_u32(0)
	if start>bytes.size() or start<8:
		return null
	# Verify the complete indexed file before decoding any of its Variants.
	var end = bytes.size()-DIGEST_SIZE
	if start!=bytes.size() and (start>end or digest(bytes.slice(0,end))!=bytes.slice(end)):
		return null
	var header = bytes_to_var(bytes.slice(4,start))
	if not header is Dictionary or header.get("version") not in [1,2]:
		return null
	if not header.has("block_index"):
		return header if start==bytes.size() else null
	if start>end or not header.block_index is Dictionary or not header.get("data") is Dictionary:
		return null
	var cursor = start
	for key in header.block_index:
		var info = header.block_index[key]
		if not info is Dictionary or not info.get("size") is int or info.size<=0 or info.get("offset")!=cursor-start:
			return null
		if info.size>end-cursor:
			return null
		var part = bytes.slice(cursor,cursor+info.size)
		cursor += info.size
		if not SECTIONS.has(key):
			unknown[key] = {"metadata":info,"bytes":part}
			continue
		if info.get("version")!=1 or not info.get("raw") is int or info.raw<=0 or info.raw>MAX_SECTION_SIZE:
			return null
		if info.raw!=info.size:
			part = part.decompress(info.raw,FileAccess.COMPRESSION_ZSTD)
		if part.size()!=info.raw:
			return null
		var section = bytes_to_var(part)
		if not section is Dictionary:
			return null
		var target = header.data if key in ["resources","progress"] else header
		for field in section:
			if field not in SECTIONS[key] or target.has(field):
				return null
			target[field] = section[field]
	header.erase("block_index")
	return header if cursor==end else null
