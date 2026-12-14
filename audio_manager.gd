extends Node

## Autoload: fully procedural sound synthesis, no external audio files.
## Every contract sound is generated once at startup as a 22050 Hz 16-bit
## mono AudioStreamWAV from filtered noise, thumps, clicks and wobbling
## saw tones, using a fixed RNG seed so the game sounds the same each run.
## Registered as the "AudioManager" autoload; no class_name on purpose.

const SAMPLE_RATE: int = 22050
const POOL_SIZE: int = 24
const POOL_3D_SIZE: int = 16
const RNG_SEED: int = 20261213

const WAVE_SINE: int = 0
const WAVE_SAW: int = 1
const WAVE_TRIANGLE: int = 2
const WAVE_SQUARE: int = 3

var _sounds: Dictionary = {}
var _players: Array = []
var _players_3d: Array = []
var _next_player_index: int = 0
var _next_player_3d_index: int = 0
var _wind_player: AudioStreamPlayer = null
var _wind_level: float = 1.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    _generate_all_sounds()
    _create_pools()
    _create_wind_player()


func _process(delta: float) -> void:
    if _wind_player != null and _wind_player.playing:
        var target_db: float = _wind_target_db()
        _wind_player.volume_db = move_toward(_wind_player.volume_db, target_db, delta * 24.0)


func play(sound: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
    if not _sounds.has(sound) or _players.is_empty():
        return
    var player: AudioStreamPlayer = _claim_player()
    if player == null:
        return
    player.stream = _sounds[sound] as AudioStream
    player.volume_db = clampf(volume_db, -40.0, 6.0)
    player.pitch_scale = clampf(pitch, 0.1, 4.0)
    player.play()


func play_3d(sound: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
    if not _sounds.has(sound) or _players_3d.is_empty():
        return
    var player: AudioStreamPlayer3D = _claim_player_3d()
    if player == null:
        return
    player.global_position = pos
    player.stream = _sounds[sound] as AudioStream
    player.volume_db = clampf(volume_db, -40.0, 6.0)
    player.pitch_scale = clampf(pitch, 0.1, 4.0)
    player.play()


func start_wind() -> void:
    if _wind_player == null:
        return
    if not _wind_player.playing:
        _wind_player.volume_db = -60.0
        _wind_player.play()


func stop_wind() -> void:
    if _wind_player != null and _wind_player.playing:
        _wind_player.stop()


func set_wind_level(v: float) -> void:
    _wind_level = clampf(v, 0.0, 1.25)


func _wind_target_db() -> float:
    var ambience: float = 0.7
    var game_state: Node = get_node_or_null("/root/GameState")
    if game_state != null and game_state.has_method("get_setting"):
        ambience = clampf(float(game_state.call("get_setting", "ambience", 0.7)), 0.0, 1.0)
    var linear_level: float = _wind_level * ambience
    if linear_level <= 0.001:
        return -60.0
    return -14.0 + linear_to_db(linear_level)


func _claim_player() -> AudioStreamPlayer:
    for offset in range(_players.size()):
        var index: int = (_next_player_index + offset) % _players.size()
        var candidate: AudioStreamPlayer = _players[index] as AudioStreamPlayer
        if candidate != null and not candidate.playing:
            _next_player_index = (index + 1) % _players.size()
            return candidate
    var stolen: AudioStreamPlayer = _players[_next_player_index] as AudioStreamPlayer
    _next_player_index = (_next_player_index + 1) % _players.size()
    if stolen != null:
        stolen.stop()
    return stolen


func _claim_player_3d() -> AudioStreamPlayer3D:
    for offset in range(_players_3d.size()):
        var index: int = (_next_player_3d_index + offset) % _players_3d.size()
        var candidate: AudioStreamPlayer3D = _players_3d[index] as AudioStreamPlayer3D
        if candidate != null and not candidate.playing:
            _next_player_3d_index = (index + 1) % _players_3d.size()
            return candidate
    var stolen: AudioStreamPlayer3D = _players_3d[_next_player_3d_index] as AudioStreamPlayer3D
    _next_player_3d_index = (_next_player_3d_index + 1) % _players_3d.size()
    if stolen != null:
        stolen.stop()
    return stolen


func _create_pools() -> void:
    for i in range(POOL_SIZE):
        var player: AudioStreamPlayer = AudioStreamPlayer.new()
        player.name = "Player%d" % i
        player.bus = "Master"
        player.process_mode = Node.PROCESS_MODE_ALWAYS
        add_child(player)
        _players.append(player)
    for i in range(POOL_3D_SIZE):
        var player_3d: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
        player_3d.name = "Player3D%d" % i
        player_3d.bus = "Master"
        player_3d.process_mode = Node.PROCESS_MODE_ALWAYS
        player_3d.unit_size = 3.0
        player_3d.max_distance = 90.0
        player_3d.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
        player_3d.panning_strength = 1.0
        add_child(player_3d)
        _players_3d.append(player_3d)


func _create_wind_player() -> void:
    _wind_player = AudioStreamPlayer.new()
    _wind_player.name = "WindPlayer"
    _wind_player.bus = "Master"
    _wind_player.process_mode = Node.PROCESS_MODE_ALWAYS
    _wind_player.stream = _make_wind_stream()
    _wind_player.volume_db = -60.0
    add_child(_wind_player)


# ---------------------------------------------------------------------------
# Synthesis primitives. Buffers are PackedFloat32Array sample data in the
# range roughly -1..1; helpers return the modified buffer because packed
# arrays use copy-on-write semantics.
# ---------------------------------------------------------------------------

func _new_buffer(duration: float) -> PackedFloat32Array:
    var buffer: PackedFloat32Array = PackedFloat32Array()
    buffer.resize(maxi(int(duration * float(SAMPLE_RATE)), 1))
    return buffer


func _envelope(t: float, attack_fraction: float, decay_exponent: float) -> float:
    var attack: float = clampf(attack_fraction, 0.0, 0.95)
    if t < attack:
        if attack <= 0.0001:
            return 1.0
        return t / attack
    var decay_t: float = (t - attack) / maxf(1.0 - attack, 0.0001)
    return pow(maxf(1.0 - decay_t, 0.0), maxf(decay_exponent, 0.05))


func _add_noise(buffer: PackedFloat32Array, start: float, duration: float, volume: float, alpha_start: float, alpha_end: float, decay_exponent: float = 2.0, attack_fraction: float = 0.01) -> PackedFloat32Array:
    var start_index: int = maxi(int(start * float(SAMPLE_RATE)), 0)
    var count: int = maxi(int(duration * float(SAMPLE_RATE)), 1)
    if start_index + count > buffer.size():
        buffer.resize(start_index + count)
    var state: float = 0.0
    for i in range(count):
        var t: float = float(i) / float(count)
        var alpha: float = clampf(lerpf(alpha_start, alpha_end, t), 0.001, 1.0)
        state += alpha * (_rng.randf_range(-1.0, 1.0) - state)
        buffer[start_index + i] += state * volume * _envelope(t, attack_fraction, decay_exponent)
    return buffer


func _add_tone(buffer: PackedFloat32Array, start: float, duration: float, freq_start: float, freq_end: float, waveform: int, volume: float, decay_exponent: float = 2.0, attack_fraction: float = 0.01, wobble_depth: float = 0.0, wobble_rate: float = 0.0) -> PackedFloat32Array:
    var start_index: int = maxi(int(start * float(SAMPLE_RATE)), 0)
    var count: int = maxi(int(duration * float(SAMPLE_RATE)), 1)
    if start_index + count > buffer.size():
        buffer.resize(start_index + count)
    var phase: float = 0.0
    for i in range(count):
        var t: float = float(i) / float(count)
        var freq: float = lerpf(freq_start, freq_end, t)
        if wobble_depth > 0.0 and wobble_rate > 0.0:
            freq += sin(TAU * wobble_rate * float(i) / float(SAMPLE_RATE)) * wobble_depth
        phase += maxf(freq, 1.0) / float(SAMPLE_RATE)
        var frac: float = phase - floorf(phase)
        var sample: float = 0.0
        match waveform:
            WAVE_SAW:
                sample = frac * 2.0 - 1.0
            WAVE_TRIANGLE:
                sample = 2.0 * absf(frac * 2.0 - 1.0) - 1.0
            WAVE_SQUARE:
                sample = 1.0 if frac < 0.5 else -1.0
            _:
                sample = sin(TAU * phase)
        buffer[start_index + i] += sample * volume * _envelope(t, attack_fraction, decay_exponent)
    return buffer


func _add_click(buffer: PackedFloat32Array, start: float, volume: float, freq: float = 1600.0) -> PackedFloat32Array:
    buffer = _add_noise(buffer, start, 0.018, volume * 0.8, 1.0, 0.7, 2.5, 0.0)
    buffer = _add_tone(buffer, start, 0.035, freq, freq * 0.55, WAVE_TRIANGLE, volume * 0.55, 2.5, 0.0)
    return buffer


func _apply_lowpass(buffer: PackedFloat32Array, alpha: float) -> PackedFloat32Array:
    var state: float = 0.0
    var clamped_alpha: float = clampf(alpha, 0.001, 1.0)
    for i in range(buffer.size()):
        state += clamped_alpha * (buffer[i] - state)
        buffer[i] = state
    return buffer


func _finish_buffer(buffer: PackedFloat32Array) -> PackedFloat32Array:
    var peak: float = 0.0
    for i in range(buffer.size()):
        peak = maxf(peak, absf(buffer[i]))
    if peak > 0.98:
        var scale: float = 0.98 / peak
        for i in range(buffer.size()):
            buffer[i] *= scale
    var fade_count: int = mini(int(0.005 * float(SAMPLE_RATE)), buffer.size())
    for i in range(fade_count):
        var index: int = buffer.size() - fade_count + i
        buffer[index] *= 1.0 - float(i) / float(maxi(fade_count, 1))
    return buffer


func _make_stream(buffer: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
    var stream: AudioStreamWAV = AudioStreamWAV.new()
    stream.format = AudioStreamWAV.FORMAT_16_BITS
    stream.mix_rate = SAMPLE_RATE
    stream.stereo = false
    var data: PackedByteArray = PackedByteArray()
    data.resize(buffer.size() * 2)
    for i in range(buffer.size()):
        var value: float = clampf(buffer[i], -1.0, 1.0)
        data.encode_s16(i * 2, int(roundf(value * 32767.0)))
    stream.data = data
    if loop:
        stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
        stream.loop_begin = 0
        stream.loop_end = buffer.size()
    return stream


func _register(sound_name: String, buffer: PackedFloat32Array) -> void:
    _sounds[sound_name] = _make_stream(_finish_buffer(buffer), false)


func _make_wind_stream() -> AudioStreamWAV:
    _rng.seed = RNG_SEED + 777
    var duration: float = 4.0
    var fade_duration: float = 0.5
    var count: int = int(duration * float(SAMPLE_RATE))
    var fade_count: int = int(fade_duration * float(SAMPLE_RATE))
    var buffer: PackedFloat32Array = PackedFloat32Array()
    buffer.resize(count + fade_count)
    var low_state: float = 0.0
    var hiss_state: float = 0.0
    for i in range(buffer.size()):
        var seconds: float = float(i) / float(SAMPLE_RATE)
        # Two full LFO cycles over the loop keeps the swell seamless.
        var swell: float = 0.72 + 0.28 * sin(TAU * 2.0 * seconds / duration - PI * 0.5)
        var white: float = _rng.randf_range(-1.0, 1.0)
        low_state += 0.018 * (white - low_state)
        hiss_state += 0.16 * (white - hiss_state)
        buffer[i] = (low_state * 2.4 + hiss_state * 0.32) * swell
    # Blend the generated continuation over the head, then truncate: the
    # last sample now flows naturally into the first when looped.
    for i in range(fade_count):
        var t: float = float(i) / float(fade_count)
        buffer[i] = buffer[i] * t + buffer[count + i] * (1.0 - t)
    buffer.resize(count)
    var mean: float = 0.0
    for i in range(buffer.size()):
        mean += buffer[i]
    mean /= float(maxi(buffer.size(), 1))
    var peak: float = 0.0
    for i in range(buffer.size()):
        buffer[i] -= mean
        peak = maxf(peak, absf(buffer[i]))
    if peak > 0.0001:
        var scale: float = 0.8 / peak
        for i in range(buffer.size()):
            buffer[i] *= scale
    return _make_stream(buffer, true)


# ---------------------------------------------------------------------------
# Individual sounds.
# ---------------------------------------------------------------------------

func _generate_all_sounds() -> void:
    _rng.seed = RNG_SEED
    var buf: PackedFloat32Array

    # Rifle: sharp crack over a chest thump.
    buf = _new_buffer(0.19)
    buf = _add_noise(buf, 0.0, 0.16, 0.95, 0.95, 0.22, 2.6)
    buf = _add_tone(buf, 0.0, 0.17, 165.0, 46.0, WAVE_SINE, 0.75, 3.0)
    buf = _add_click(buf, 0.0, 0.35, 2400.0)
    _register("shoot_ar", buf)

    # SMG: shorter, brighter, less body.
    buf = _new_buffer(0.12)
    buf = _add_noise(buf, 0.0, 0.1, 0.8, 1.0, 0.4, 2.8)
    buf = _add_tone(buf, 0.0, 0.1, 230.0, 72.0, WAVE_SINE, 0.45, 3.0)
    buf = _add_click(buf, 0.0, 0.3, 3000.0)
    _register("shoot_smg", buf)

    # Shotgun: broad low blast.
    buf = _new_buffer(0.46)
    buf = _add_noise(buf, 0.0, 0.42, 1.05, 0.55, 0.07, 1.8)
    buf = _add_noise(buf, 0.0, 0.07, 0.7, 1.0, 0.5, 2.5)
    buf = _add_tone(buf, 0.0, 0.4, 112.0, 34.0, WAVE_SINE, 0.95, 2.2)
    _register("shoot_shotgun", buf)

    # Sniper: crack, deep boom, long dusty tail.
    buf = _new_buffer(0.72)
    buf = _add_noise(buf, 0.0, 0.1, 1.0, 1.0, 0.45, 2.4)
    buf = _add_noise(buf, 0.0, 0.65, 0.55, 0.3, 0.035, 1.7)
    buf = _add_tone(buf, 0.0, 0.6, 92.0, 29.0, WAVE_SINE, 1.0, 2.0)
    _register("shoot_sniper", buf)

    buf = _new_buffer(0.08)
    buf = _add_click(buf, 0.0, 0.55, 1900.0)
    buf = _add_tone(buf, 0.0, 0.05, 950.0, 620.0, WAVE_SQUARE, 0.12, 3.0)
    _register("dry_fire", buf)

    buf = _new_buffer(0.06)
    buf = _add_click(buf, 0.0, 0.45, 1250.0)
    _register("empty_click", buf)

    # Reload stages: mechanical clicks and magazine handling.
    buf = _new_buffer(0.2)
    buf = _add_click(buf, 0.0, 0.5, 1100.0)
    buf = _add_noise(buf, 0.03, 0.07, 0.22, 0.35, 0.15, 1.6, 0.25)
    buf = _add_click(buf, 0.11, 0.6, 850.0)
    _register("reload_start", buf)

    buf = _new_buffer(0.28)
    buf = _add_click(buf, 0.0, 0.45, 750.0)
    buf = _add_tone(buf, 0.13, 0.1, 185.0, 92.0, WAVE_SINE, 0.5, 2.6)
    buf = _add_click(buf, 0.13, 0.65, 1000.0)
    buf = _add_click(buf, 0.21, 0.35, 1400.0)
    _register("reload_mag", buf)

    buf = _new_buffer(0.32)
    buf = _add_noise(buf, 0.0, 0.13, 0.32, 0.5, 0.22, 1.2, 0.2)
    buf = _add_click(buf, 0.02, 0.45, 1300.0)
    buf = _add_click(buf, 0.14, 0.75, 1700.0)
    buf = _add_tone(buf, 0.14, 0.08, 240.0, 120.0, WAVE_SINE, 0.35, 2.8)
    _register("reload_end", buf)

    buf = _new_buffer(0.18)
    buf = _add_noise(buf, 0.0, 0.12, 0.2, 0.25, 0.55, 1.3, 0.3)
    buf = _add_click(buf, 0.01, 0.4, 1200.0)
    buf = _add_click(buf, 0.1, 0.5, 1550.0)
    _register("weapon_switch", buf)

    buf = _new_buffer(0.06)
    buf = _add_tone(buf, 0.0, 0.055, 1450.0, 1350.0, WAVE_TRIANGLE, 0.38, 2.2)
    _register("hitmarker", buf)

    buf = _new_buffer(0.2)
    buf = _add_tone(buf, 0.0, 0.18, 1900.0, 1850.0, WAVE_SINE, 0.42, 2.0)
    buf = _add_tone(buf, 0.0, 0.12, 2850.0, 2780.0, WAVE_SINE, 0.2, 2.6)
    buf = _add_click(buf, 0.0, 0.25, 2600.0)
    _register("headshot", buf)

    buf = _new_buffer(0.13)
    buf = _add_noise(buf, 0.0, 0.11, 0.5, 0.32, 0.12, 2.4)
    buf = _add_tone(buf, 0.0, 0.12, 145.0, 68.0, WAVE_SINE, 0.55, 2.6)
    _register("enemy_hit", buf)

    buf = _new_buffer(0.58)
    buf = _add_tone(buf, 0.0, 0.55, 145.0, 44.0, WAVE_SAW, 0.42, 1.5, 0.04, 16.0, 13.0)
    buf = _add_tone(buf, 0.0, 0.5, 72.0, 36.0, WAVE_SINE, 0.4, 1.8, 0.04)
    buf = _add_noise(buf, 0.0, 0.4, 0.2, 0.18, 0.05, 1.8, 0.05)
    buf = _apply_lowpass(buf, 0.42)
    _register("enemy_die", buf)

    buf = _new_buffer(0.85)
    buf = _add_tone(buf, 0.0, 0.82, 78.0, 58.0, WAVE_SAW, 0.4, 0.9, 0.22, 11.0, 11.0)
    buf = _add_tone(buf, 0.0, 0.82, 52.0, 41.0, WAVE_SINE, 0.38, 0.9, 0.22)
    buf = _apply_lowpass(buf, 0.3)
    _register("growl", buf)

    buf = _new_buffer(0.72)
    buf = _add_tone(buf, 0.0, 0.36, 720.0, 1520.0, WAVE_SAW, 0.24, 0.7, 0.12, 90.0, 27.0)
    buf = _add_tone(buf, 0.34, 0.36, 1500.0, 760.0, WAVE_SAW, 0.24, 1.3, 0.05, 80.0, 31.0)
    buf = _add_tone(buf, 0.0, 0.7, 1180.0, 980.0, WAVE_SINE, 0.12, 1.0, 0.15, 140.0, 23.0)
    buf = _apply_lowpass(buf, 0.72)
    _register("screech", buf)

    buf = _new_buffer(1.25)
    buf = _add_tone(buf, 0.0, 0.55, 54.0, 86.0, WAVE_SAW, 0.5, 0.55, 0.18, 7.0, 8.0)
    buf = _add_tone(buf, 0.5, 0.7, 84.0, 42.0, WAVE_SAW, 0.5, 1.2, 0.04, 8.0, 9.0)
    buf = _add_tone(buf, 0.0, 1.18, 38.0, 30.0, WAVE_SINE, 0.55, 0.9, 0.15)
    buf = _add_noise(buf, 0.0, 1.0, 0.16, 0.12, 0.04, 1.1, 0.18)
    buf = _apply_lowpass(buf, 0.34)
    _register("brute_roar", buf)

    buf = _new_buffer(0.27)
    buf = _add_tone(buf, 0.0, 0.24, 225.0, 108.0, WAVE_TRIANGLE, 0.5, 1.7, 0.03, 18.0, 17.0)
    buf = _add_noise(buf, 0.0, 0.14, 0.3, 0.3, 0.1, 2.2)
    buf = _add_tone(buf, 0.0, 0.16, 120.0, 60.0, WAVE_SINE, 0.45, 2.4)
    _register("player_hurt", buf)

    buf = _new_buffer(1.05)
    buf = _add_tone(buf, 0.0, 0.95, 295.0, 48.0, WAVE_SAW, 0.34, 1.2, 0.05, 12.0, 7.0)
    buf = _add_tone(buf, 0.0, 0.9, 110.0, 34.0, WAVE_SINE, 0.5, 1.4, 0.05)
    buf = _add_noise(buf, 0.05, 0.7, 0.14, 0.14, 0.04, 1.5, 0.2)
    buf = _apply_lowpass(buf, 0.4)
    _register("player_die", buf)

    # Dodge whoosh: filtered noise swelling up then away.
    buf = _new_buffer(0.3)
    buf = _add_noise(buf, 0.0, 0.16, 0.5, 0.07, 0.62, 0.7, 0.55)
    buf = _add_noise(buf, 0.14, 0.16, 0.5, 0.62, 0.08, 1.8, 0.08)
    _register("dodge", buf)

    # Sandy footstep: soft crunch over a muted thud.
    buf = _new_buffer(0.1)
    buf = _add_noise(buf, 0.0, 0.09, 0.42, 0.22, 0.08, 2.2, 0.04)
    buf = _add_noise(buf, 0.0, 0.03, 0.16, 0.85, 0.4, 2.6)
    buf = _add_tone(buf, 0.0, 0.08, 82.0, 50.0, WAVE_SINE, 0.28, 2.8)
    _register("footstep", buf)

    buf = _new_buffer(0.38)
    buf = _add_tone(buf, 0.0, 0.2, 660.0, 660.0, WAVE_SINE, 0.36, 1.8, 0.02)
    buf = _add_tone(buf, 0.11, 0.26, 990.0, 990.0, WAVE_SINE, 0.36, 1.8, 0.02)
    _register("pickup", buf)

    buf = _new_buffer(1.45)
    buf = _add_noise(buf, 0.0, 0.09, 0.9, 1.0, 0.5, 2.4)
    buf = _add_noise(buf, 0.0, 1.35, 1.05, 0.36, 0.025, 1.55)
    buf = _add_noise(buf, 0.04, 1.25, 0.5, 0.055, 0.02, 1.3, 0.04)
    buf = _add_tone(buf, 0.0, 1.2, 72.0, 27.0, WAVE_SINE, 1.0, 1.7)
    _register("explosion", buf)

    buf = _new_buffer(0.07)
    buf = _add_tone(buf, 0.0, 0.06, 920.0, 720.0, WAVE_TRIANGLE, 0.32, 2.4)
    buf = _add_click(buf, 0.0, 0.18, 2100.0)
    _register("ui_click", buf)

    buf = _new_buffer(0.45)
    buf = _add_tone(buf, 0.0, 0.16, 523.25, 523.25, WAVE_TRIANGLE, 0.34, 1.7, 0.02)
    buf = _add_tone(buf, 0.08, 0.16, 659.25, 659.25, WAVE_TRIANGLE, 0.34, 1.7, 0.02)
    buf = _add_tone(buf, 0.16, 0.16, 783.99, 783.99, WAVE_TRIANGLE, 0.34, 1.7, 0.02)
    buf = _add_tone(buf, 0.24, 0.2, 1046.5, 1046.5, WAVE_TRIANGLE, 0.38, 1.7, 0.02)
    _register("combo_up", buf)

    # Supply drop: crate thock plus a lower confirmation chime.
    buf = _new_buffer(0.65)
    buf = _add_tone(buf, 0.0, 0.16, 150.0, 78.0, WAVE_SINE, 0.55, 2.4)
    buf = _add_noise(buf, 0.0, 0.12, 0.3, 0.3, 0.1, 2.2)
    buf = _add_tone(buf, 0.14, 0.24, 440.0, 440.0, WAVE_SINE, 0.32, 1.8, 0.02)
    buf = _add_tone(buf, 0.26, 0.34, 659.25, 659.25, WAVE_SINE, 0.34, 1.8, 0.02)
    _register("supply", buf)
