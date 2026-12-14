#+build darwin:default
//*******************************************************************
//  Copyright (c) 2026 Matthew Winter
//  SPDX-License-Identifier: MIT
//*******************************************************************

package main

import "core:math"
import "core:math/rand"
import "skadi:skadi"

ARENA_W :: 1280.0
ARENA_H :: 720.0
ARENA_MARGIN :: 48.0

MAX_BULLETS :: 96
MAX_ENEMIES :: 48
MAX_CRYSTALS :: 64
MAX_PARTICLES :: 320
MAX_SHOCKWAVES :: 4
MAX_RINGS :: 16
TRAIL_LEN :: 14
STAR_COUNT :: 90

Game_Mode :: enum {
	Title,
	Playing,
	Paused,
	Game_Over,
}

Enemy_Kind :: enum {
	Chaser,
	Orbiter,
	Brute,
}

Player :: struct {
	pos:         skadi.Vec2,
	vel:         skadi.Vec2,
	angle:       f64,
	radius:      f64,
	hp:          int,
	max_hp:      int,
	fire_cd:     f64,
	dash_cd:     f64,
	dash_time:   f64,
	invuln_time: f64,
	nova_charge: f64, // 0..1; >= 1 enables Nova Shockwave Pulse.
	trail:       [TRAIL_LEN]skadi.Vec2,
	trail_timer: f64,
}

Bullet :: struct {
	active: bool,
	pos:    skadi.Vec2,
	prev:   skadi.Vec2,
	vel:    skadi.Vec2,
	angle:  f64,
	life:   f64,
}

Enemy :: struct {
	active:     bool,
	kind:       Enemy_Kind,
	pos:        skadi.Vec2,
	vel:        skadi.Vec2,
	angle:      f64,
	radius:     f64,
	hp:         int,
	spawn_time: f64, // > 0 while telegraph portal opens before becoming solid.
	hit_flash:  f64,
	orbit_dir:  f64,
}

Crystal :: struct {
	active: bool,
	pos:    skadi.Vec2,
	vel:    skadi.Vec2,
	age:    f64,
	life:   f64,
	value:  int,
}

Particle :: struct {
	active: bool,
	pos:    skadi.Vec2,
	vel:    skadi.Vec2,
	size:   f64,
	age:    f64,
	life:   f64,
	color:  skadi.Color,
}

Shockwave :: struct {
	active:     bool,
	pos:        skadi.Vec2,
	age:        f64,
	duration:   f64,
	max_radius: f64,
	strength:   f64,
}

Pulse_Ring :: struct {
	active:     bool,
	pos:        skadi.Vec2,
	age:        f64,
	duration:   f64,
	max_radius: f64,
	color:      skadi.Color,
}

Star :: struct {
	pos:   skadi.Vec2,
	depth: f64,
	size:  f64,
	phase: f64,
}

Control_Input :: struct {
	move:         skadi.Vec2,
	aim_dir:      skadi.Vec2,
	has_aim_dir:  bool,
	aim_pos:      skadi.Vec2,
	has_aim_pos:  bool,
	firing:       bool,
	dash_pressed: bool,
	nova_pressed: bool,
}

Game_Hooks :: struct {
	on_sfx:    proc(kind: Sfx_Kind, world_x: f64, volume: f32, semitones: f32, ud: rawptr),
	on_rumble: proc(intensity: f32, sharpness: f32, duration: f64, ud: rawptr),
	user_data: rawptr,
}

Game_State :: struct {
	mode:        Game_Mode,
	time:        f64,
	player:      Player,
	bullets:     [MAX_BULLETS]Bullet,
	enemies:     [MAX_ENEMIES]Enemy,
	crystals:    [MAX_CRYSTALS]Crystal,
	particles:   [MAX_PARTICLES]Particle,
	waves:       [MAX_SHOCKWAVES]Shockwave,
	rings:       [MAX_RINGS]Pulse_Ring,
	stars:       [STAR_COUNT]Star,
	score:       int,
	best_score:  int,
	multiplier:  int,
	combo_timer: f64,
	wave:        int,
	wave_left:   int,
	spawn_timer: f64,
	shake:       f64,
	shake_vec:   skadi.Vec2,
	hit_stop:    f64,
	hooks:       Game_Hooks,
}

game_init :: proc(g: ^Game_State, hooks: Game_Hooks) {
	g.hooks = hooks
	g.mode = .Title
	// Scatter background starfield across full-bleed space beyond the 16:9 arena.
	for &s in g.stars {
		s = Star {
			pos   = {
				rand.float64_range(-420, ARENA_W + 420),
				rand.float64_range(-240, ARENA_H + 240),
			},
			depth = rand.float64_range(0.2, 1.0),
			size  = rand.float64_range(3.0, 9.0),
			phase = rand.float64_range(0, math.TAU),
		}
	}
	game_reset_run(g, start_playing = false)
}

game_reset_run :: proc(g: ^Game_State, start_playing: bool) {
	g.bullets = {}
	g.enemies = {}
	g.crystals = {}
	g.particles = {}
	g.waves = {}
	g.rings = {}

	center := skadi.Vec2{ARENA_W * 0.5, ARENA_H * 0.5}
	g.player = Player {
		pos         = center,
		radius      = 17.0,
		hp          = 3,
		max_hp      = 3,
		nova_charge = 0.5,
	}
	for &tp in g.player.trail {
		tp = center
	}

	g.score = 0
	g.multiplier = 1
	g.combo_timer = 0
	g.wave = 1
	g.wave_left = 7
	g.spawn_timer = 0.4
	g.shake = 0
	g.shake_vec = {}
	g.hit_stop = 0
	g.mode = .Playing if start_playing else .Title
}

@(private = "file")
emit_sfx :: proc(g: ^Game_State, kind: Sfx_Kind, x: f64, vol: f32 = 0.8, semi: f32 = 0) {
	if g.hooks.on_sfx != nil {
		g.hooks.on_sfx(kind, x, vol, semi, g.hooks.user_data)
	}
}

@(private = "file")
emit_rumble :: proc(g: ^Game_State, intensity: f32, sharpness: f32, duration: f64) {
	if g.hooks.on_rumble != nil {
		g.hooks.on_rumble(intensity, sharpness, duration, g.hooks.user_data)
	}
}

spawn_particles :: proc(
	g: ^Game_State,
	pos: skadi.Vec2,
	count: int,
	speed_min, speed_max: f64,
	size_min, size_max: f64,
	life_min, life_max: f64,
	color: skadi.Color,
) {
	spawned := 0
	for &p in g.particles {
		if p.active {
			continue
		}
		ang := rand.float64_range(0, math.TAU)
		spd := rand.float64_range(speed_min, speed_max)
		p = Particle {
			active = true,
			pos    = pos,
			vel    = {math.cos(ang) * spd, math.sin(ang) * spd},
			size   = rand.float64_range(size_min, size_max),
			life   = rand.float64_range(life_min, life_max),
			color  = color,
		}
		spawned += 1
		if spawned >= count {
			break
		}
	}
}

spawn_shockwave :: proc(g: ^Game_State, pos: skadi.Vec2, max_radius, strength, duration: f64) {
	oldest := 0
	oldest_age := -1.0
	for &w, i in g.waves {
		if !w.active {
			oldest = i
			break
		}
		if w.age > oldest_age {
			oldest_age = w.age
			oldest = i
		}
	}
	g.waves[oldest] = Shockwave {
		active     = true,
		pos        = pos,
		duration   = duration,
		max_radius = max_radius,
		strength   = strength,
	}
}

spawn_ring :: proc(
	g: ^Game_State,
	pos: skadi.Vec2,
	max_radius, duration: f64,
	color: skadi.Color,
) {
	for &r in g.rings {
		if !r.active {
			r = Pulse_Ring {
				active     = true,
				pos        = pos,
				duration   = duration,
				max_radius = max_radius,
				color      = color,
			}
			return
		}
	}
}

@(private = "file")
spawn_crystal :: proc(g: ^Game_State, pos: skadi.Vec2, value: int) {
	for &c in g.crystals {
		if !c.active {
			ang := rand.float64_range(0, math.TAU)
			spd := rand.float64_range(40, 120)
			c = Crystal {
				active = true,
				pos    = pos,
				vel    = {math.cos(ang) * spd, math.sin(ang) * spd},
				life   = 9.0,
				value  = value,
			}
			return
		}
	}
}

@(private = "file")
spawn_enemy :: proc(g: ^Game_State, kind: Enemy_Kind, pos: skadi.Vec2, telegraph: f64) {
	for &e in g.enemies {
		if !e.active {
			rad := 18.0
			hp := 1
			switch kind {
			case .Chaser:
				rad, hp = 18.0, 1
			case .Orbiter:
				rad, hp = 19.0, 2
			case .Brute:
				rad, hp = 27.0, 4
			}
			e = Enemy {
				active     = true,
				kind       = kind,
				pos        = pos,
				radius     = rad,
				hp         = hp,
				spawn_time = telegraph,
				orbit_dir  = 1.0 if rand.int_max(2) == 0 else -1.0,
			}
			return
		}
	}
}

@(private = "file")
pick_spawn_pos :: proc(player_pos: skadi.Vec2) -> skadi.Vec2 {
	for _ in 0 ..< 16 {
		p := skadi.Vec2 {
			rand.float64_range(ARENA_MARGIN + 30, ARENA_W - ARENA_MARGIN - 30),
			rand.float64_range(ARENA_MARGIN + 30, ARENA_H - ARENA_MARGIN - 30),
		}
		d := p - player_pos
		if d.x * d.x + d.y * d.y > 240 * 240 {
			return p
		}
	}
	return {ARENA_MARGIN + 40, ARENA_MARGIN + 40}
}

@(private = "file")
fire_bullet :: proc(g: ^Game_State) {
	p := &g.player
	dir := skadi.Vec2{math.cos(p.angle), math.sin(p.angle)}
	spread := rand.float64_range(-0.04, 0.04)
	ang := p.angle + spread
	bdir := skadi.Vec2{math.cos(ang), math.sin(ang)}
	muzzle := p.pos + dir * 24.0

	for &b in g.bullets {
		if !b.active {
			b = Bullet {
				active = true,
				pos    = muzzle,
				prev   = muzzle,
				vel    = bdir * 920.0,
				angle  = ang,
				life   = 1.2,
			}
			break
		}
	}
	p.fire_cd = 0.115
	spawn_particles(
		g,
		muzzle,
		3,
		90,
		210,
		6,
		12,
		0.08,
		0.16,
		skadi.color_rgba(0.45, 0.9, 1.0, 0.9),
	)
	emit_sfx(g, .Shot, muzzle.x, 0.45, f32(rand.float64_range(-1.2, 1.2)))
}

@(private = "file")
trigger_nova :: proc(g: ^Game_State) {
	p := &g.player
	p.nova_charge = 0
	p.invuln_time = max(p.invuln_time, 0.6)
	g.shake = max(g.shake, 18.0)
	g.hit_stop = 0.045

	spawn_shockwave(g, p.pos, 720.0, 34.0, 0.75)
	spawn_ring(g, p.pos, 360.0, 0.45, skadi.color_rgba(0.4, 0.95, 1.0, 1.0))
	spawn_ring(g, p.pos, 260.0, 0.35, skadi.color_rgba(1.0, 0.45, 0.85, 0.9))
	spawn_particles(
		g,
		p.pos,
		48,
		220,
		680,
		10,
		24,
		0.3,
		0.7,
		skadi.color_rgba(0.45, 0.95, 1.0, 1.0),
	)
	emit_sfx(g, .Nova, p.pos.x, 0.95, 0)
	emit_rumble(g, 1.0, 0.6, 0.35)

	// Vaporize enemies within Nova blast radius.
	NOVA_RADIUS :: 360.0
	for &e in g.enemies {
		if !e.active || e.spawn_time > 0 {
			continue
		}
		d := e.pos - p.pos
		if d.x * d.x + d.y * d.y <= NOVA_RADIUS * NOVA_RADIUS {
			kill_enemy(g, &e, split = false)
		}
	}
}

@(private = "file")
kill_enemy :: proc(g: ^Game_State, e: ^Enemy, split: bool) {
	// Snapshot enemy fields before clearing/spawning so splitting cannot alias e^.
	pos := e.pos
	kind := e.kind
	radius := e.radius
	e.active = false

	pts := 100
	col := skadi.color_rgba(1.0, 0.35, 0.55, 1.0)
	crystals := 1
	switch kind {
	case .Chaser:
		pts = 100
		col = skadi.color_rgba(1.0, 0.35, 0.55, 1.0)
	case .Orbiter:
		pts = 175
		col = skadi.color_rgba(0.3, 1.0, 0.85, 1.0)
		crystals = 2
	case .Brute:
		pts = 350
		col = skadi.color_rgba(1.0, 0.72, 0.25, 1.0)
		crystals = 3
	}

	g.score += pts * g.multiplier
	g.best_score = max(g.best_score, g.score)
	g.combo_timer = 3.2
	for _ in 0 ..< crystals {
		spawn_crystal(g, pos, 50)
	}

	spawn_particles(g, pos, 20, 120, 440, 8, 22, 0.22, 0.55, col)
	spawn_ring(g, pos, radius * 3.0, 0.28, col)
	if kind == .Brute {
		spawn_shockwave(g, pos, 260.0, 18.0, 0.45)
		g.shake = max(g.shake, 11.0)
		g.hit_stop = max(g.hit_stop, 0.03)
		emit_rumble(g, 0.75, 0.5, 0.2)
		if split {
			spawn_enemy(g, .Chaser, pos + {-20, 0}, 0.2)
			spawn_enemy(g, .Chaser, pos + {20, 0}, 0.2)
		}
	} else {
		g.shake = max(g.shake, 5.0)
		emit_rumble(g, 0.35, 0.7, 0.08)
	}
	pitch := clamp(f32(g.multiplier - 1) * 0.6, -2, 8)
	emit_sfx(g, .Kill, pos.x, 0.75, pitch)
}

game_step :: proc(g: ^Game_State, dt: f64, ctrl: Control_Input) {
	g.time += dt

	// Gentle star drift in all modes.
	for &s in g.stars {
		s.pos.x -= (10.0 + 24.0 * s.depth) * dt
		if s.pos.x < -420 {
			s.pos.x = ARENA_W + 420
		}
	}

	if g.mode != .Playing {
		update_fx(g, dt)
		return
	}

	if g.hit_stop > 0 {
		g.hit_stop = max(g.hit_stop - dt, 0)
		update_shake(g, dt)
		return
	}

	p := &g.player
	p.fire_cd = max(p.fire_cd - dt, 0)
	p.dash_cd = max(p.dash_cd - dt, 0)
	p.dash_time = max(p.dash_time - dt, 0)
	p.invuln_time = max(p.invuln_time - dt, 0)

	// Aiming (twin-stick or mouse).
	if ctrl.has_aim_dir && (ctrl.aim_dir.x != 0 || ctrl.aim_dir.y != 0) {
		p.angle = math.atan2(ctrl.aim_dir.y, ctrl.aim_dir.x)
	} else if ctrl.has_aim_pos {
		d := ctrl.aim_pos - p.pos
		if d.x * d.x + d.y * d.y > 4.0 {
			p.angle = math.atan2(d.y, d.x)
		}
	}

	// Movement & Dash.
	move := ctrl.move
	if ml := math.sqrt(move.x * move.x + move.y * move.y); ml > 1.0 {
		move /= ml
	}

	if ctrl.dash_pressed && p.dash_cd <= 0 {
		dash_dir :=
			move if (move.x != 0 || move.y != 0) else skadi.Vec2{math.cos(p.angle), math.sin(p.angle)}
		if dl := math.sqrt(dash_dir.x * dash_dir.x + dash_dir.y * dash_dir.y); dl > 0 {
			dash_dir /= dl
		}
		p.vel = dash_dir * 980.0
		p.dash_time = 0.16
		p.invuln_time = max(p.invuln_time, 0.24)
		p.dash_cd = 0.85
		spawn_ring(g, p.pos, 72.0, 0.25, skadi.color_rgba(0.35, 0.95, 1.0, 0.85))
		spawn_particles(
			g,
			p.pos,
			14,
			100,
			320,
			8,
			16,
			0.16,
			0.35,
			skadi.color_rgba(0.35, 0.95, 1.0, 1.0),
		)
		emit_sfx(g, .Dash, p.pos.x, 0.65, 0)
		emit_rumble(g, 0.45, 0.8, 0.1)
	}

	if p.dash_time > 0 {
		p.vel *= math.exp(-dt * 4.0)
	} else {
		target_vel := move * 390.0
		p.vel += (target_vel - p.vel) * min(dt * 14.0, 1.0)
	}

	p.pos += p.vel * dt
	p.pos.x = clamp(p.pos.x, ARENA_MARGIN + p.radius, ARENA_W - ARENA_MARGIN - p.radius)
	p.pos.y = clamp(p.pos.y, ARENA_MARGIN + p.radius, ARENA_H - ARENA_MARGIN - p.radius)

	// Record thruster trail history.
	p.trail_timer += dt
	if p.trail_timer >= 0.016 {
		p.trail_timer = 0
		for i := TRAIL_LEN - 1; i > 0; i -= 1 {
			p.trail[i] = p.trail[i - 1]
		}
		p.trail[0] = p.pos - skadi.Vec2{math.cos(p.angle), math.sin(p.angle)} * 15.0
	}

	if ctrl.firing && p.fire_cd <= 0 {
		fire_bullet(g)
	}
	if ctrl.nova_pressed && p.nova_charge >= 1.0 {
		trigger_nova(g)
	}

	// Combo timer decay.
	if g.combo_timer > 0 {
		g.combo_timer = max(g.combo_timer - dt, 0)
		if g.combo_timer == 0 {
			g.multiplier = 1
		}
	}

	// Update bullets.
	for &b in g.bullets {
		if !b.active {
			continue
		}
		b.prev = b.pos
		b.pos += b.vel * dt
		b.life -= dt
		if b.life <= 0 ||
		   b.pos.x < ARENA_MARGIN ||
		   b.pos.x > ARENA_W - ARENA_MARGIN ||
		   b.pos.y < ARENA_MARGIN ||
		   b.pos.y > ARENA_H - ARENA_MARGIN {
			b.active = false
			spawn_particles(
				g,
				b.pos,
				4,
				60,
				180,
				5,
				10,
				0.1,
				0.2,
				skadi.color_rgba(0.4, 0.9, 1.0, 0.8),
			)
		}
	}

	// Wave spawning.
	active_enemies := 0
	for &e in g.enemies {
		if e.active {
			active_enemies += 1
		}
	}
	if g.wave_left > 0 {
		g.spawn_timer -= dt
		if g.spawn_timer <= 0 && active_enemies < min(6 + g.wave * 2, MAX_ENEMIES - 4) {
			kind := Enemy_Kind.Chaser
			roll := rand.float64()
			if g.wave >= 3 && roll < 0.22 {
				kind = .Brute
			} else if g.wave >= 2 && roll < 0.55 {
				kind = .Orbiter
			}
			spawn_enemy(g, kind, pick_spawn_pos(p.pos), 0.75)
			g.wave_left -= 1
			g.spawn_timer = max(0.32, 1.05 - f64(g.wave) * 0.08)
		}
	} else if active_enemies == 0 {
		g.wave += 1
		g.wave_left = 6 + g.wave * 3
		g.spawn_timer = 1.1
		spawn_ring(g, p.pos, 240.0, 0.4, skadi.color_rgba(0.95, 0.85, 0.35, 0.75))
	}

	// Update enemies & collisions.
	for &e in g.enemies {
		if !e.active {
			continue
		}
		e.hit_flash = max(e.hit_flash - dt, 0)
		if e.spawn_time > 0 {
			e.spawn_time = max(e.spawn_time - dt, 0)
			e.angle += dt * 4.0
			continue
		}

		to_p := p.pos - e.pos
		dist := math.sqrt(to_p.x * to_p.x + to_p.y * to_p.y)
		dir := to_p / max(dist, 0.001)
		speed_scale := 1.0 + f64(min(g.wave - 1, 10)) * 0.06

		switch e.kind {
		case .Chaser:
			desired := dir * (225.0 * speed_scale)
			e.vel += (desired - e.vel) * min(dt * 6.0, 1.0)
			e.angle = math.atan2(e.vel.y, e.vel.x)
		case .Orbiter:
			tangent := skadi.Vec2{-dir.y * e.orbit_dir, dir.x * e.orbit_dir}
			radial_bias := clamp((dist - 190.0) / 140.0, -0.5, 1.0)
			desired := (tangent * 0.85 + dir * radial_bias) * (240.0 * speed_scale)
			e.vel += (desired - e.vel) * min(dt * 5.0, 1.0)
			e.angle += dt * 3.8 * e.orbit_dir
		case .Brute:
			desired := dir * (135.0 * speed_scale)
			e.vel += (desired - e.vel) * min(dt * 3.5, 1.0)
			e.angle += dt * 1.4
		}

		e.pos += e.vel * dt
		e.pos.x = clamp(e.pos.x, ARENA_MARGIN + e.radius, ARENA_W - ARENA_MARGIN - e.radius)
		e.pos.y = clamp(e.pos.y, ARENA_MARGIN + e.radius, ARENA_H - ARENA_MARGIN - e.radius)

		// Bullet vs Enemy.
		killed := false
		for &b in g.bullets {
			if !b.active {
				continue
			}
			bd := b.pos - e.pos
			hit_r := e.radius + 9.0
			if bd.x * bd.x + bd.y * bd.y <= hit_r * hit_r {
				b.active = false
				e.hp -= 1
				e.hit_flash = 0.1
				e.vel += b.vel * 0.12
				if e.hp <= 0 {
					kill_enemy(g, &e, split = true)
					killed = true
					break
				} else {
					spawn_particles(
						g,
						b.pos,
						6,
						80,
						240,
						6,
						12,
						0.12,
						0.25,
						skadi.color_rgba(1, 0.9, 0.6, 1),
					)
					emit_sfx(g, .Hit, e.pos.x, 0.6, 0)
				}
			}
		}
		if killed || !e.active {
			continue
		}

		// Enemy vs Player.
		pd := e.pos - p.pos
		touch_r := e.radius + p.radius - 3.0
		if p.invuln_time <= 0 && pd.x * pd.x + pd.y * pd.y <= touch_r * touch_r {
			p.hp -= 1
			p.invuln_time = 1.4
			g.multiplier = 1
			g.combo_timer = 0
			g.shake = 16.0
			g.hit_stop = 0.06
			spawn_shockwave(g, p.pos, 420.0, 26.0, 0.55)
			spawn_particles(
				g,
				p.pos,
				32,
				160,
				520,
				8,
				20,
				0.25,
				0.6,
				skadi.color_rgba(1.0, 0.3, 0.45, 1.0),
			)
			emit_sfx(g, .Hurt, p.pos.x, 0.9, 0)
			emit_rumble(g, 0.95, 0.4, 0.3)

			// Knock nearby enemies back on hit so the player gets breathing room.
			for &other in g.enemies {
				if !other.active {
					continue
				}
				od := other.pos - p.pos
				ol := math.sqrt(od.x * od.x + od.y * od.y)
				if ol < 200.0 && ol > 0.001 {
					other.vel = (od / ol) * 460.0
				}
			}

			if p.hp <= 0 {
				g.mode = .Game_Over
				return
			}
		}
	}

	// Update crystals with magnetic attraction near the player.
	for &c in g.crystals {
		if !c.active {
			continue
		}
		c.age += dt
		if c.age >= c.life {
			c.active = false
			continue
		}
		d := p.pos - c.pos
		dist := math.sqrt(d.x * d.x + d.y * d.y)
		if dist < 210.0 && dist > 0.001 {
			pull := (1.0 - dist / 210.0) * 1400.0
			c.vel += (d / dist) * pull * dt
		}
		c.vel *= math.exp(-dt * 4.5)
		c.pos += c.vel * dt
		c.pos.x = clamp(c.pos.x, ARENA_MARGIN + 10, ARENA_W - ARENA_MARGIN - 10)
		c.pos.y = clamp(c.pos.y, ARENA_MARGIN + 10, ARENA_H - ARENA_MARGIN - 10)

		if dist <= p.radius + 16.0 {
			c.active = false
			g.multiplier = min(g.multiplier + 1, 12)
			g.combo_timer = 3.5
			g.score += c.value * g.multiplier
			g.best_score = max(g.best_score, g.score)
			p.nova_charge = min(p.nova_charge + 0.09, 1.0)
			spawn_particles(
				g,
				c.pos,
				7,
				80,
				220,
				6,
				12,
				0.15,
				0.3,
				skadi.color_rgba(1.0, 0.88, 0.35, 1.0),
			)
			emit_sfx(g, .Pickup, c.pos.x, 0.55, f32(g.multiplier - 1) * 0.7)
		}
	}

	update_fx(g, dt)
}

@(private = "file")
update_fx :: proc(g: ^Game_State, dt: f64) {
	for &pt in g.particles {
		if !pt.active {
			continue
		}
		pt.age += dt
		if pt.age >= pt.life {
			pt.active = false
			continue
		}
		pt.vel *= math.exp(-dt * 3.8)
		pt.pos += pt.vel * dt
	}
	for &w in g.waves {
		if !w.active {
			continue
		}
		w.age += dt
		if w.age >= w.duration {
			w.active = false
		}
	}
	for &r in g.rings {
		if !r.active {
			continue
		}
		r.age += dt
		if r.age >= r.duration {
			r.active = false
		}
	}
	update_shake(g, dt)
}

@(private = "file")
update_shake :: proc(g: ^Game_State, dt: f64) {
	g.shake = max(g.shake - dt * 36.0, 0)
	if g.shake > 0.1 {
		ang := rand.float64_range(0, math.TAU)
		g.shake_vec = {math.cos(ang) * g.shake, math.sin(ang) * g.shake}
	} else {
		g.shake_vec = {}
	}
}
