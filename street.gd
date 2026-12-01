extends Node2D

const MAPS := ["Sacred Gate", "Athletics Yard", "Town Central", "Leonine Gate", "Commercial District", "Main Building"]
const PALETTES := ["344c59","484458","59474c","3d4358","42415b","514053"]
const JOBS := ["Fighter", "Swordsman", "Archer", "Sorcerer"]
const ARCHER_WALK := preload("res://art/archer_walk.png")
const ARCHER_ATTACK := preload("res://art/archer_attack.png")
const SIDE_VIEW := [preload("res://art/brawler_actions.png"), preload("res://art/swordsman_actions.png"), null, preload("res://art/sorcerer_actions.png")]
var running := false
const SIGNATURES := ["Triple Fisted Strike", "X Strike", "Triple Shot", "Fire Charm"]
var action := ""
var contacts: Array = []
var budget := 0

func begin_attack(power: int, equipped: String, rank: int) -> void:
	combo += 1
	action = equipped
	impact = 0.64
	budget = power * (1 + rank)
	match action:
		"Triple Fisted Strike": contacts = [1,3,5]
		"Triple Shot": contacts = [2,4,6]
		"X Strike": contacts = [3,5]
		"Fire Charm": contacts = [3,6]
		_: contacts = [2,5] if job == 0 else [4]

var combo := 0
var normal_sheet: Texture2D
var span := 220
var elapsed := 0.0
var impact := 0.0
var enemy_attack := 0.0
const BOSS_SHEETS := [
	preload("res://art/thug_actions.png"),
	preload("res://art/lame_quarterback_actions.png"),
	preload("res://art/death_flame_actions.png"),
	preload("res://art/mummy_actions.png"),
	preload("res://art/blue_boozo_actions.png"),
	preload("res://art/gas_technician_actions.png"),
]
const BOSS_MOVES := ["Pavement Slam","Blitz Tackle","Cinder Wave","Binding Sand","Jester Burst","Toxic Vent"]
const BOSS_COLORS := ["#e4af73","#8ebce0","#fd783e","#dac491","#8483f7","#8ad769"]
var monster_hits := 0
var recoil := 0.0
var cast_speed := 1.0

const SPECIAL_SECONDS := [0.96,0.78,1.10,1.16,1.00,1.24]
const CONTACT_PHASE := [0.54,0.58,0.68,0.60,0.72,0.58]
var enemy_duration := 0.6
var enemy_special := false
var enemy_contact_pending := false
var stride_phase := 0.0

func monster_strike() -> bool:
	monster_hits += 1
	enemy_special = boss and monster_hits % 3 == 0
	enemy_duration = SPECIAL_SECONDS[band] if enemy_special else 0.60
	enemy_attack = enemy_duration
	enemy_contact_pending = true
	return enemy_special

func strike_phase() -> float:
	return clampf(1.0-enemy_attack/enemy_duration,0,1)

func consume_enemy_contact() -> bool:
	var contact: float = CONTACT_PHASE[band] if enemy_special else 0.50
	if enemy_contact_pending and strike_phase() >= contact:
		enemy_contact_pending = false
		return true
	return false

var hero_x := 20.0
var enemy_x := 170.0
var direction := 1
var hero_walk := true
var enemy_walk := true
var job := 0
var band := 0
var row := 0
var boss := false
var health_ratio := 1.0
var damage := 0

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func select_monster(roster_key: String) -> void:
	normal_sheet = null if boss else load("res://art/normal_monsters/%s.png" % roster_key)

func next_encounter() -> void:
	direction = 1 if hero_x < span * 0.5 else -1
	enemy_x = span - 18 if direction == 1 else 18
	impact = 0
	enemy_attack = 0
	monster_hits=0
	enemy_special=false
	enemy_contact_pending=false
	recoil=0

func approach(delta: float, move_rate: float=1.0) -> bool:
	var reach := 46.0 if job >= 2 else 18.0
	var gap := absf(enemy_x - hero_x)
	running = gap > reach + 34
	var advance := minf(maxf(0, gap - reach), delta * (70 if running else 40) * (0.65*move_rate+0.35))
	hero_walk = advance > 0.01
	hero_x += advance * (0.65*move_rate)/(0.65*move_rate+0.35) * direction
	enemy_x -= advance * 0.35/(0.65*move_rate+0.35) * direction
	# Ranged enemies close the remaining ground while the player fires.
	var pursuit := minf(maxf(0, absf(enemy_x - hero_x) - 20), delta * 8) if job >= 2 and not hero_walk else 0.0
	enemy_x -= pursuit * direction
	enemy_walk = hero_walk or pursuit > 0.01
	return not hero_walk

func _process(delta: float) -> void:
	elapsed += delta
	if enemy_walk: stride_phase += delta*(12 if running else 7)
	recoil=maxf(0,recoil-delta)
	impact = maxf(0, impact - delta*cast_speed)
	enemy_attack = maxf(0, enemy_attack - delta)
	queue_redraw()

func box(x: float,y: float,w: float,h: float,color: Color) -> void:
	draw_rect(Rect2(roundf(x),roundf(y),w,h), color)

func draw_monster() -> void:
	var motion := 1 if running else 0
	var key := int(stride_phase)%8 if enemy_walk else 0
	var offset := Vector2.ZERO
	var phase := strike_phase()
	var forward := -direction
	if enemy_attack > 0:
		motion = 3 if enemy_special else 2
		key = clampi(int(phase*8),0,7)
		var pulse := sin(phase*PI)
		offset.x = forward*4*pulse
		if enemy_special:
			match band:
				0: offset.y = -6*sin(minf(phase/0.54,1)*PI)
				1: offset.x = forward*absf(hero_x-enemy_x)*clampf(1-absf(phase-0.58)*3,0,1)
				2: offset.y = -3*pulse
				3: offset.x = -forward*2*pulse
				4: offset.y = -9*pulse
				5: offset.x = -forward*3*pulse
	var factor := 1.08 if boss else 0.94
	draw_set_transform(Vector2(roundf(enemy_x+offset.x-forward*recoil*12),42+roundf(offset.y)),0,Vector2(forward*factor,factor))
	if boss:
		var pose:=floori(key/2.0)
		draw_texture_rect_region(BOSS_SHEETS[band],Rect2(-22,-42,44,44),Rect2(pose*320,motion*320,320,320))
	else:
		var pose := floori(key/2.0)
		draw_texture_rect_region(normal_sheet,Rect2(-22,-41,44,44),Rect2(pose*192,motion*192,192,192))
	draw_set_transform(Vector2.ZERO)
	if enemy_special and enemy_attack>0: draw_boss_action(phase)

func draw_boss_action(t: float) -> void:
	var source := Vector2(enemy_x,30)
	var target := Vector2(hero_x,30)
	var forward := -direction
	var tint := Color(BOSS_COLORS[band])
	match band:
		0: # Bat impact travels through the pavement.
			if t<0.54:
				draw_arc(source+Vector2(0,-6),13,PI,TAU,9,tint,2)
			else:
				var k: float=(t-0.54)/0.46
				for i in 6:
					var tip:=source.lerp(target,(i+1)/6.0)
					if k+0.15>i*0.12:
						draw_line(Vector2(tip.x-forward*4,41),Vector2(tip.x,36-i%3),tint,2)
						box(tip.x,37-sin(k*PI)*5,2,2,tint)
		1: # Shoulder charge, speed streaks and a contact flash.
			var pos:=source.lerp(target,clampf(1-absf(t-0.58)*3,0,1))
			for i in 3:
				draw_line(pos+Vector2(-forward*(6+i),i*3),pos+Vector2(-forward*(10+i*3),i*3),tint,1)
			if absf(t-0.58)<0.12:
				draw_line(target-Vector2(5,5),target+Vector2(5,5),Color.WHITE,2)
				draw_line(target+Vector2(5,-5),target+Vector2(-5,5),Color.WHITE,2)
		2: # A rolling wall of flame.
			for i in 6:
				var k:=clampf((t-0.12-i*0.045)/0.56,0,1)
				var x:=source.lerp(target,k).x
				var tip:=Vector2(x+forward*2,36-8*sin(k*PI)-i%3)
				draw_colored_polygon(PackedVector2Array([Vector2(x-3,40),tip,Vector2(x+3,40)]),tint)
				box(x,36,2,3,Color("#ffe298"))
		3: # Sand gathers at the feet and wraps upward in bands.
			for i in 12:
				var angle:=t*TAU+i*2.4
				var radius:=lerpf(15,5,t)
				box(target.x+cos(angle)*radius,40-t*18+i%4,2,2,tint)
			if t>0.48:
				for i in 3:
					draw_line(target+Vector2(-5,8-i*5),target+Vector2(5,5-i*5),tint,2)
		4: # Three juggling stars arc in, then burst into confetti.
			for i in 3:
				var k:=clampf((t-i*0.08)/0.60,0,1)
				var pos:=source.lerp(target,k)+Vector2(0,-sin(k*PI)*(12+i*3))
				var hue:=Color.from_hsv(0.56+i*0.13,0.58,1)
				draw_line(pos-Vector2(3,0),pos+Vector2(3,0),hue,2)
				draw_line(pos-Vector2(0,3),pos+Vector2(0,3),hue,2)
				if k>=1:
					for j in 4:
						var v:=Vector2.RIGHT.rotated(j*PI/2+i)*(t-0.60)*28
						box(target.x+v.x,target.y+v.y,2,2,hue)
		5: # A pressurized hose vents a widening, low drifting cloud.
			for i in 11:
				var k:=clampf(t*1.7-i*0.06,0,1)
				var pos:=source.lerp(target,k)+Vector2(0,sin(i*2.3+t*7)*(2+4*k))
				draw_circle(pos,1+k*3,Color(tint,0.48))
				if i%3==0: box(pos.x,pos.y-2,2,1,Color("#d6ef83"))

func _draw() -> void:
	if not boss and normal_sheet == null:
		return
	var brick := Color(PALETTES[band])
	for x in range(0,span,25):
		var high := 6 + ((x * 13 + band * 3) % 8)
		box(x,40-high,23,high,brick.darkened(0.4))
		for j in range(3):
			box(x+3+j*6,42-high,3,2,brick.lightened(0.22))
	box(0,41,span,4,Color("#263944"))
	box(0,41,span,1,Color("#839f9d"))
	var party: Array=get_parent().rpg.companions()
	for i in party.size():
		var member:=int(party[i])
		var ally_x:=clampf(hero_x-direction*(17+i*14),10,span-10)
		draw_set_transform(Vector2(roundf(ally_x),42),0,Vector2(direction,1)*0.83)
		if member==2:
			var cell:=int(elapsed*25)%25 if hero_walk else int(elapsed*20)%22
			var w:=256 if hero_walk else 388
			var tex:=ARCHER_WALK if hero_walk else ARCHER_ATTACK
			draw_texture_rect_region(tex,Rect2(-25,-45,w*0.2,51.2),Rect2(cell%5*w,floori(cell/5.0)*256,w,256))
		else:
			var ally_motion: int=(1 if running else 0) if hero_walk else 2
			draw_texture_rect_region(SIDE_VIEW[member],Rect2(-22,-42,44,44),Rect2((int(elapsed*6)%4)*320,ally_motion*320,320,320))
		draw_set_transform(Vector2.ZERO)
	var motion := 1 if running else 0
	var frame := int(elapsed * (12 if running else 8)) % 8
	if not hero_walk:
		motion = 3 if action == SIGNATURES[job] and impact > 0 else 2
		frame = clampi(int((1.0-impact/0.64)*8),0,7) if impact > 0 else 0
	draw_set_transform(Vector2(roundf(hero_x),42),0,Vector2(direction,1))
	if job == 2:
		var sheet := ARCHER_WALK if hero_walk else ARCHER_ATTACK
		var cell := Vector2(256,256) if hero_walk else Vector2(388,256)
		var index := int(elapsed * (40 if running else 26)) % 25
		var foot_y := 226 if hero_walk else 242
		if not hero_walk:
			var progress := clampf(1.0-impact/0.64,0.0,0.999)
			if action == "Triple Shot" and impact > 0:
				index = floori(fmod(progress*3,1.0)*22)
			else:
				index = floori(progress*22) if impact > 0 else 0
		var dest := Rect2(Vector2(-128,-foot_y)*0.2,cell*0.2)
		draw_texture_rect_region(sheet,dest,Rect2(Vector2(index%5,floori(index/5.0))*cell,cell))
	else:
		var key := floori(frame / 2.0)
		if motion == 3 and job == 0:
			key = [0,1,0,2,0,3,0,0][frame]
		draw_texture_rect_region(SIDE_VIEW[job],Rect2(-22,-42,44,44),Rect2(key*320,motion*320,320,320))
	draw_set_transform(Vector2.ZERO)
	draw_monster()
	box(enemy_x-7,2,14,2,Color("#342832"))
	box(enemy_x-7,2,ceilf(14*health_ratio),1,Color("#ffab69") if boss else Color("#ed777c"))
	if impact > 0 and action != "":
		var tip := Vector2(enemy_x,23)
		var origin := Vector2(hero_x + direction*7,23)
		match action:
			"Triple Shot":
				if frame in [1,2,3,4,5,6]:
					var arrow := origin.lerp(tip, fmod((0.64-impact)/0.16+0.5,1.0))
					draw_line(arrow-Vector2(direction*6,0),arrow,Color("#ffda84"),1)
			"X Strike":
				if frame >= 3: draw_line(tip-Vector2(6,6),tip+Vector2(6,6),Color("#ddfaff"),2)
				if frame >= 5: draw_line(tip+Vector2(-6,6),tip+Vector2(6,-6),Color("#81d6fe"),2)
			"Fire Charm":
				if frame >= 3:
					for i in range(4):
						var flame := tip + Vector2(i*3-5,3)
						draw_line(flame,flame+Vector2(1,-4-(i+frame)%4),Color("#ff9847"),2)
			"Triple Fisted Strike":
				if frame in [1,3,5]: draw_circle(tip,2,Color("#ffe7ab"))
	elif impact > 0 and impact <= 0.4:
		var t := 1.0-impact/0.4
		var a := Vector2(hero_x+direction*5,23)
		var b := Vector2(enemy_x,23)
		var pos := a.lerp(b,minf(1,t*2))
		match job:
			0: draw_line(b-Vector2(direction*6,2),b,Color("#ffbc6c"),2)
			1: draw_arc(b,7,-1.8,1.2,7,Color("#bbecff"),2)
			2: draw_line(pos-Vector2(direction*7,-1),pos,Color("#e8cf83"),1)
			3: draw_circle(pos,3,Color("#b389ff"))
		if t > 0.35:
			draw_set_transform(Vector2(enemy_x,13-t*8),0,Vector2(.5,.5))
			draw_string(ThemeDB.fallback_font, Vector2.ZERO, str(damage),HORIZONTAL_ALIGNMENT_CENTER,-1,16,Color("#ffe8a1"))
			draw_set_transform(Vector2.ZERO)

