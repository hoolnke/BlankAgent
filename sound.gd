extends Node

var sounds = {}
var enabled = true

func _ready():
	for pair in [["落点",440],["连线",660],["升级",880],["思考",988],["代码优化",740],["无限递归",1175],["幻觉",1320],["故障0",230],["故障1",315],["故障2",490]]:
		var wave = AudioStreamWAV.new()
		wave.mix_rate = 22050
		wave.format = AudioStreamWAV.FORMAT_16_BITS
		var bytes = PackedByteArray()
		var count = 1800 if pair[1] < 700 else 3600
		bytes.resize(count * 2)
		for i in count:
			var t = float(i) / wave.mix_rate
			var envelope = minf(1.0, i/56.0) * pow(1.0 - float(i)/count, 3)
			var phase = TAU * pair[1] * t
			if pair[0].begins_with("故障"):
				phase = snappedf(phase*(1.0+0.38*sin(floorf(t*94)*27)),0.65)
				envelope *= 0.3 if i%540>365 else 1.0
			bytes.encode_s16(i*2,int(4100 * envelope * (sin(phase)+0.32*sin(phase*2.01))))
		wave.data = bytes
		var player = AudioStreamPlayer.new()
		player.stream = wave
		player.max_polyphony = 12
		add_child(player)
		sounds[pair[0]] = player

func play(key):
	if enabled and sounds.has(key):
		sounds[key].play()
func fault(count):
	var key = "故障"+str(Time.get_ticks_msec()%3)
	sounds[key].volume_db = minf(5,1.8*(count-1))
	play(key)
