extends Node

const LOBBY := preload("res://audio/music/bgm_lobby.ogg")
const RACE := preload("res://audio/music/bgm_race.ogg")
const RUSH := preload("res://audio/music/bgm_rush.ogg")
const RESULTS := preload("res://audio/music/bgm_results.ogg")
const EFFECTS := {
	"dash": preload("res://audio/dash.wav"),
	"knockdown": preload("res://audio/bonk.wav"),
	"detach": preload("res://audio/clatter.wav"),
	"combo": preload("res://audio/crash.wav"),
	"cart": preload("res://audio/cart.wav"),
	"pick": preload("res://audio/pickup.wav"),
	"scan": preload("res://audio/scan.wav"),
	"return": preload("res://audio/returned.wav"),
	"checkout": preload("res://audio/checkout.wav"),
}
var music := AudioStreamPlayer.new()
var _previous := AudioStreamPlayer.new()
var _fade: Tween
var voices := {}


func _ready() -> void:
	add_child(music)
	add_child(_previous)
	for key in EFFECTS:
		var player := AudioStreamPlayer.new()
		player.stream = EFFECTS[key]
		player.volume_db = -7
		player.max_polyphony = 3
		add_child(player)
		voices[key] = player


func soundtrack(phase: String, remaining: int) -> void:
	if phase == "reconnecting": return
	var track := LOBBY
	if phase in ["countdown", "playing"]:
		track = RUSH if remaining <= 20 else RACE
	elif phase == "results":
		track = RESULTS
	if music.stream == track: return
	if _fade: _fade.kill()
	var next := _previous
	_previous = music
	music = next
	music.stream = track
	music.volume_linear = 0.0
	music.play()
	_fade = create_tween().set_parallel()
	_fade.tween_property(_previous,"volume_linear",0.0,0.35)
	_fade.tween_property(music,"volume_linear",db_to_linear(-17.0),0.4)
	_fade.chain().tween_callback(_previous.stop)


func effect(key: String) -> void:
	var player: AudioStreamPlayer = voices[key]
	if key == "pick":
		player.pitch_scale = randf_range(0.95,1.07)
	player.play()
