extends Node
## 音效與配樂（自動載入單例 Sfx）。素材由 scripts/build_audio.py 合成。

const SFX_DIR := "res://assets/audio/sfx/"
const MUSIC_DIR := "res://assets/audio/music/"
const NAMES := [
	"ui_click", "ui_hover", "ui_back", "error", "card_draw", "card_play", "summon", "attack",
	"hit", "hit_heavy", "death", "heal", "shield", "fire", "water", "nature", "wind", "earth",
	"dark", "holy", "arcane", "plague", "counter", "turn", "victory", "defeat", "pack_open",
	"reveal_rare", "reveal_legendary", "coin", "sacrifice", "plague_pass", "device", "quest", "rps",
	"steal", "bluff", "dream", "soul", "crack", "march",
]
const POOL_SIZE := 14
## 各音效的音量修正（分貝）。素材都合成到接近滿音量，直接播放會太大聲而且互相疊到爆音，
## 所以在這裡壓到差不多的響度：重擊、召喚、勝負稍大，常出現的短音較小，介面音最小
const TRIM := {
	"ui_click": -6, "ui_hover": -5, "ui_back": -6, "error": -13, "card_draw": -11, "card_play": -14,
	"summon": -13, "attack": -12, "hit": -10, "hit_heavy": -14, "death": -13, "heal": -13, "shield": -11,
	"fire": -13, "water": -13, "nature": -11, "wind": -14, "earth": -17, "dark": -13, "holy": -11, "arcane": -13,
	"plague": -11, "counter": -13, "turn": -13, "victory": -12, "defeat": -10, "pack_open": -12,
	"reveal_rare": -14, "reveal_legendary": -12, "coin": -15, "sacrifice": -14, "plague_pass": -14,
	"device": -14, "quest": -13, "rps": -11, "steal": -11, "bluff": -9, "dream": -13, "soul": -12, "crack": -9,
	"march": -13, "summon_rise": -12, "summon_land": -9,
}
const MUSIC_TRIM := {"menu": -6, "battle": -7}
const CEILING_DB := -6.0             # 主輸出的上限，很多音效同時響也不會超過

var streams := {}
var pool: Array[AudioStreamPlayer] = []
var music_a: AudioStreamPlayer
var music_b: AudioStreamPlayer
var current_music := ""
var _last_played := {}
var _music_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus("Music")
	_ensure_bus("SFX")
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = CEILING_DB
	AudioServer.add_bus_effect(0, limiter)
	for n in NAMES:
		var path: String = SFX_DIR + n + ".wav"
		if ResourceLoader.exists(path):
			streams[n] = load(path)
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		pool.append(p)
	music_a = AudioStreamPlayer.new()
	music_a.bus = "Music"
	add_child(music_a)
	music_b = AudioStreamPlayer.new()
	music_b.bus = "Music"
	add_child(music_b)
	apply_volumes()
	get_tree().node_added.connect(_on_node_added)


func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) < 0:
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Master")


func apply_volumes() -> void:
	var prof = get_node_or_null("/root/Profile")
	var mv := 0.55
	var sv := 0.8
	if prof != null:
		mv = float(prof.setting("music", 0.55))
		sv = float(prof.setting("sfx", 0.8))
	_set_bus_linear("Music", mv)
	_set_bus_linear("SFX", sv)


func _set_bus_linear(bus_name: String, v: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, v <= 0.001)
	# 取平方，拉桿的刻度才接近耳朵聽到的大小（一半約是一半大聲）
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v * v, 0.0001)))


## 播放音效。同名音效在 40 毫秒內只播一次（避免大量事件同時觸發時爆音）。
func play(sound: String, volume_db := 0.0, pitch := 1.0, pitch_jitter := 0.05) -> void:
	if not streams.has(sound):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(sound, -1000)) < 40:
		return
	_last_played[sound] = now
	var player: AudioStreamPlayer = null
	for p in pool:
		if not p.playing:
			player = p
			break
	if player == null:
		player = pool[0]
		pool.push_back(pool.pop_front())
	player.stream = streams[sound]
	player.volume_db = volume_db + float(TRIM.get(sound, 0))
	player.pitch_scale = maxf(0.05, pitch + randf_range(-pitch_jitter, pitch_jitter))
	player.play()


## 播放配樂（兩軌交叉淡入淡出）。name 為空字串時停止。
func play_music(track: String, fade_time := 1.2) -> void:
	if track == current_music:
		return
	current_music = track
	var stream: AudioStream = null
	if track != "":
		for ext in [".mp3", ".ogg", ".wav"]:
			var path: String = MUSIC_DIR + track + ext
			if ResourceLoader.exists(path):
				stream = load(path)
				break
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	elif stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = true
	elif stream is AudioStreamWAV:
		var w := stream as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = int(w.get_length() * w.mix_rate)
	var old := music_a
	var new := music_b
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = create_tween().set_parallel(true)
	if old.playing:
		_music_tween.tween_property(old, "volume_db", -40.0, fade_time)
		_music_tween.chain().tween_callback(old.stop)
	if stream != null:
		new.stream = stream
		new.volume_db = -40.0
		new.play()
		_music_tween.tween_property(new, "volume_db", float(MUSIC_TRIM.get(track, 0)), fade_time)
	music_a = new
	music_b = old


func _on_node_added(node: Node) -> void:
	if node is BaseButton and not node.has_meta("silent"):
		var b := node as BaseButton
		b.pressed.connect(func(): play("ui_click", -4.0))
		b.mouse_entered.connect(func():
			if not b.disabled:
				play("ui_hover", -14.0))
