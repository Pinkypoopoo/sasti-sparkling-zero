extends RefCounted

# The bell in his head. No recording: a struck bell is a handful of tones that do not fit together, the low ones ringing longest.
const TONES: Array = [[0.5, 0.55, 3.6], [1.0, 0.8, 2.6], [1.19, 0.6, 2.2], [1.5, 0.35, 1.6], [2.0, 0.5, 1.4], [2.51, 0.28, 0.9], [2.66, 0.22, 0.8], [3.01, 0.2, 0.6], [4.17, 0.16, 0.35], [5.43, 0.12, 0.22]]
const RATE: int = 22050
const LONG_S: float = 5.0

static func ring(hz: float) -> AudioStreamWAV:
	var n: int = int(RATE * LONG_S)
	var sum := PackedFloat32Array()
	sum.resize(n)
	for tone: Array in TONES:
		for beat in [0.9985, 1.0015]: # two halves that are never quite in tune: the slow wavering
			var step: float = TAU * hz * float(tone[0]) * beat / RATE
			var k: float = 2.0 * cos(step)
			var a: float = 0.0
			var b: float = -sin(step)
			var loud: float = float(tone[1]) * 0.5
			var fade: float = exp(-1.0 / (RATE * float(tone[2]) * 0.55))
			var length: int = mini(n, int(RATE * float(tone[2]) * 3.2))
			for i in range(length):
				sum[i] += a * loud
				var c: float = k * a - b
				b = a
				a = c
				loud *= fade
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var edge: float = minf(1.0, float(i) / 40.0) * minf(1.0, float(n - i) / 4000.0)
		data.encode_s16(i * 2, int(clampf(sum[i] * edge * 0.42, -1.0, 1.0) * 32000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = data
	return out
