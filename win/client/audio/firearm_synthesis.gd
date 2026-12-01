extends RefCounted

const MIX_RATE := 48000
const VARIANTS := 3

const WEAPON_PROFILES := {
	"pistol": "pistol",
	"rifle": "rifle",
	"smg": "smg",
	"shotgun": "shotgun",
	"slug_shotgun": "slug",
	"sniper": "sniper",
	"activity_engineer_laser": "laser",
	"activity_heavy_gatling": "gatling",
	"activity_medic_smg": "medic_smg",
	"activity_medic_heal_pistol": "medic_pistol",
	"activity_technician_grenade": "launcher",
	"machineGun": "gatling",
	"closeDefenseGun": "ciws",
	"antiAirGun": "flak",
	"armorPiercingCannon": "cannon",
}

# Duration, body start/end Hz, body and crack gains, crack decay, ring start/end Hz,
# ring gain, mechanism delay, sample peak. The ring carries energy weapon identity.
const PROFILES := {
	"pistol": [0.125, 410.0, 144.0, 0.42, 0.70, 98.0, 1320.0, 932.0, 0.11, 0.044, 0.66],
	"rifle": [0.159, 249.0, 87.0, 0.69, 0.82, 69.0, 962.0, 468.0, 0.12, 0.067, 0.75],
	"smg": [0.120, 630.0, 207.0, 0.32, 0.65, 132.0, 1780.0, 1215.0, 0.10, 0.031, 0.58],
	"shotgun": [0.214, 150.0, 51.0, 0.81, 0.98, 39.0, 478.0, 225.0, 0.10, 0.097, 0.79],
	"slug": [0.185, 280.0, 63.0, 0.83, 0.84, 88.0, 782.0, 255.0, 0.16, 0.092, 0.79],
	"sniper": [0.285, 344.0, 64.0, 0.78, 0.95, 118.0, 708.0, 220.0, 0.19, 0.142, 0.83],
	"laser": [0.146, 1060.0, 258.0, 0.66, 0.20, 85.0, 2460.0, 645.0, 0.47, 0.052, 0.66],
	"gatling": [0.183, 120.0, 62.0, 0.65, 0.72, 75.0, 590.0, 510.0, 0.20, 0.060, 0.72],
	"medic_smg": [0.132, 505.0, 190.0, 0.39, 0.46, 116.0, 1670.0, 1040.0, 0.18, 0.035, 0.59],
	"medic_pistol": [0.128, 640.0, 324.0, 0.48, 0.15, 105.0, 1020.0, 1700.0, 0.32, 0.038, 0.57],
	"launcher": [0.221, 151.0, 49.0, 0.85, 0.39, 45.0, 450.0, 192.0, 0.16, 0.079, 0.75],
	"ciws": [0.125, 372.0, 140.0, 0.62, 0.79, 120.0, 1550.0, 670.0, 0.16, 0.039, 0.65],
	"flak": [0.223, 183.0, 56.0, 0.57, 0.99, 57.0, 1200.0, 511.0, 0.19, 0.106, 0.76],
	"cannon": [0.289, 107.0, 41.0, 0.88, 0.87, 47.0, 380.0, 151.0, 0.15, 0.125, 0.83],
}


static func make_variant(profile: String, variant: int) -> AudioStreamWAV:
	var shape: Array = PROFILES[profile]
	var duration := float(shape[0])
	var body_start := float(shape[1])
	var body_end := float(shape[2])
	var body_gain := float(shape[3])
	var crack_gain := float(shape[4])
	var crack_decay := float(shape[5])
	var ring_start := float(shape[6])
	var ring_end := float(shape[7])
	var ring_gain := float(shape[8])
	var pitch := 1.0 + float(variant - 1) * 0.023
	var mechanism_delay := float(shape[9]) + float(variant - 1) * 0.004
	var count := roundi(duration * MIX_RATE)
	var noise := RandomNumberGenerator.new()
	noise.seed = hash("%s/%d" % [profile, variant])
	var body_phase := 0.0
	var ring_phase := 0.0
	var low_noise := 0.0
	var samples := PackedFloat32Array()
	samples.resize(count)
	var peak := 0.0
	for index in count:
		var time := float(index) / MIX_RATE
		var sweep := time / duration
		var raw_noise := noise.randf_range(-1.0, 1.0)
		low_noise = lerpf(low_noise, raw_noise, 0.14)
		body_phase += TAU * pitch * lerpf(body_start, body_end, sqrt(sweep)) / MIX_RATE
		ring_phase += TAU * pitch * lerpf(ring_start, ring_end, sweep) / MIX_RATE
		var crack := (0.42 * raw_noise + 0.78 * low_noise) * crack_gain * exp(-time * crack_decay)
		var body := sin(body_phase) * body_gain * exp(-sweep * 5.5)
		var ring := sin(ring_phase) * ring_gain * exp(-sweep * 4.8)
		var action_time := time - mechanism_delay
		if action_time >= 0.0:
			ring += 0.16 * (sin(action_time * TAU * ring_end * pitch) + raw_noise * 0.6) * exp(-action_time * 170.0) * minf(action_time * 900.0, 1.0)
		var edge := minf(1.0, minf(time * 1100.0, (duration - time) * 110.0))
		var sample := (body + crack + ring) * edge
		samples[index] = sample
		peak = maxf(peak, absf(sample))

	var stream := AudioStreamWAV.new()
	stream.resource_name = "%s %d" % [profile, variant + 1]
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	var gain := float(shape[10]) * 32767.0 / maxf(peak, 0.001)
	var data := PackedByteArray()
	data.resize(count * 2)
	for index in count:
		data.encode_s16(index * 2, roundi(samples[index] * gain))
	stream.data = data
	return stream
