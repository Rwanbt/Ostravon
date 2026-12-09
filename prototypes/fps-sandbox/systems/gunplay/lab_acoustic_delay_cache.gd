class_name LabAcousticDelayCache
extends RefCounted
## Exact delayed PCM variants. No geometry, audio-thread work or pitch
## quantization: the key uses the already rounded integer prefix length.
## Compare the original bytes so edits to a WAV resource invalidate reuse.

const MAX_ENTRIES := 12
const MAX_BYTES := 262144
const MAX_DELAY_S := 0.25
var enabled := true
var hits := 0
var misses := 0
var bytes_retained := 0
var _entries: Array[Dictionary] = []


func get_delayed(clip: AudioStream, seconds: float, pitch: float) -> AudioStreamWAV:
	var prefix := prefix_size(clip, seconds, pitch)
	if prefix < 0:
		return null
	var wav := clip as AudioStreamWAV
	var original := wav.data
	if original.is_empty() or original.size() + prefix > MAX_BYTES:
		return null
	if enabled:
		for i in range(_entries.size() - 1, -1, -1):
			var entry := _entries[i]
			if entry.clip.get_ref() != wav or entry.prefix != prefix:
				continue
			if entry.rate == wav.mix_rate and entry.stereo == wav.stereo and entry.original == original:
				_entries.remove_at(i)
				_entries.append(entry)
				hits += 1
				return entry.delayed
			_remove(i)
	misses += 1
	var delayed := _build(wav, original, prefix)
	if enabled:
		while _entries.size() >= MAX_ENTRIES:
			_remove(0)
		var retained := original.size() * 2 + prefix
		_entries.append({"clip": weakref(wav), "prefix": prefix, "rate": wav.mix_rate,
			"stereo": wav.stereo, "original": original, "delayed": delayed, "bytes": retained})
		bytes_retained += retained
	return delayed


static func prefix_size(clip: AudioStream, seconds: float, pitch: float) -> int:
	if not clip is AudioStreamWAV or clip.loop_mode != AudioStreamWAV.LOOP_DISABLED:
		return -1
	if clip.format != AudioStreamWAV.FORMAT_16_BITS:
		return -1
	if not is_finite(seconds) or not is_finite(pitch) or seconds < 0.0 or seconds > MAX_DELAY_S or pitch <= 0.0 or pitch > 4.0:
		return -1
	var frame_bytes := 4 if clip.stereo else 2
	return roundi(seconds * clip.mix_rate * pitch) * frame_bytes


static func uncached(clip: AudioStream, seconds: float, pitch: float) -> AudioStreamWAV:
	var prefix := prefix_size(clip, seconds, pitch)
	if prefix < 0:
		return null
	var wav := clip as AudioStreamWAV
	var original := wav.data
	if original.is_empty() or original.size() + prefix > MAX_BYTES:
		return null
	return _build(wav, original, prefix)


static func _build(clip: AudioStreamWAV, original: PackedByteArray, prefix: int) -> AudioStreamWAV:
	var pcm := PackedByteArray()
	pcm.resize(prefix)
	pcm.fill(0)
	pcm.append_array(original)
	var delayed := AudioStreamWAV.new()
	delayed.format = clip.format
	delayed.mix_rate = clip.mix_rate
	delayed.stereo = clip.stereo
	delayed.data = pcm
	return delayed


func _remove(index: int) -> void:
	bytes_retained -= int(_entries[index].bytes)
	_entries.remove_at(index)


func clear() -> void:
	_entries.clear()
	bytes_retained = 0


func size() -> int:
	return _entries.size()
