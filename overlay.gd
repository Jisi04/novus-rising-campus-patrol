extends Control

const STREET_HEIGHT := 135
const HEADROOM := 64
const HUD_HEIGHT := 32
const COMPACT := STREET_HEIGHT + HEADROOM + HUD_HEIGHT
const EXPANDED := COMPACT + 495
const SAVE_PATH := "user://campus_patrol.cfg"
@onready var street := $Street
@onready var wave_label: Label = $HUD/Bar/Wave
@onready var feedback: Label = $Drawer/Details/Feedback
var rpg = preload("res://rpg.gd").new()
var guard_time := 0.0
var enemy_timer := 1.6
var roster: Array = preload("res://roster.json").data
var band := 0
var row := 0
var expanded := false
var wave := 1
var health := 28
var gold := 0
var hit_pending := false
var next_hit := 1.0
var dock_timer := 0.0
var autosave := 0.0
var last_work := Rect2i()
var last_screen := -1
var last_notice := ""
var notice_left := 0.0

const SCALES := [0.80, 1.0, 1.25, 1.5]
var size_choice := 1
var floating := false
var float_anchor := Vector2i.ZERO # Bottom center, in desktop coordinates.
var drag_pending := false
var drag_origin := Vector2i.ZERO

func _ready() -> void:
	var win := get_window()
	win.transparent_bg = true
	win.close_requested.connect(_exit_game)
	get_tree().auto_accept_quit = false
	$HUD/Bar/Expand.pressed.connect(_toggle)
	$HUD/Bar/Save.pressed.connect(_save.bind(true))
	$HUD/Bar/Exit.pressed.connect(_exit_game)
	_skin($HUD, "15273a", 2)
	_skin($Drawer, "181519", 6)
	$HUD/Bar/School.modulate = Color("#82ead4")
	for name_text in street.JOBS:
		$Drawer/Details/Picks/Class.add_item(name_text)
	for i in range(roster.size()):
		$Drawer/Details/Picks/Map.add_item("%s  |  Lv %d-%d" % [street.MAPS[i], i*20+1,(i+1)*20])
	$Drawer/Details/Picks/Class.item_selected.connect(_choose_class)
	$Drawer/Details/Picks/Map.item_selected.connect(_travel)
	var menu: PopupMenu = $HUD/Bar/Display.get_popup()
	menu.add_radio_check_item("Small   528 × 185",0)
	menu.add_radio_check_item("Standard   660 × 231",1)
	menu.add_radio_check_item("Large   825 × 289",2)
	menu.add_radio_check_item("Extra large   990 × 347",3)
	menu.add_separator()
	menu.add_item("Dock to taskbar",10)
	menu.id_pressed.connect(_display_choice)
	_load_patrol()
	menu.set_item_checked(size_choice,true)
	rpg.setup(self)
	_sync_encounter()
	_dock(true)
	street.next_encounter()
	_refresh()

func _skin(panel: PanelContainer, shade: String, padding: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(shade)
	style.border_color = Color("#487079")
	style.border_width_top = 1
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding
	style.content_margin_bottom = padding
	panel.add_theme_stylebox_override("panel", style)

func _input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index!=MOUSE_BUTTON_LEFT or not event.pressed:
		return
	var hovered:=get_viewport().gui_get_hovered_control()
	while hovered:
		if hovered is BaseButton or hovered is ScrollBar:
			return
		hovered=hovered.get_parent_control()
	if expanded and $Drawer.get_global_rect().has_point(event.position):
		return
	drag_origin=get_window().position
	drag_pending=true
	get_viewport().set_input_as_handled()
	get_window().start_drag()

func _finish_drag() -> void:
	if not drag_pending or (DisplayServer.mouse_get_button_state() & MOUSE_BUTTON_MASK_LEFT) != 0:
		return
	drag_pending=false
	var win:=get_window()
	if win.position!=drag_origin:
		floating=true
		float_anchor=win.position+Vector2i(win.size.x/2,win.size.y)
		_dock(true)
		_save(false)

func _display_choice(id: int) -> void:
	if id==10:
		floating=false
	else:
		size_choice=id
		var menu: PopupMenu=$HUD/Bar/Display.get_popup()
		for i in SCALES.size(): menu.set_item_checked(i,i==id)
	_dock(true)
	_save(false)

func _dock(force: bool) -> void:
	var win := get_window()
	if drag_pending: return
	var screen := win.current_screen
	if floating and DisplayServer.get_name()!="headless":
		for i in DisplayServer.get_screen_count():
			var monitor:=Rect2i(DisplayServer.screen_get_position(i),DisplayServer.screen_get_size(i))
			if monitor.has_point(float_anchor-Vector2i(0,1)):
				screen=i
				break
	var work := Rect2i(0, 0, 900, 720)
	var origin := Vector2i.ZERO
	if DisplayServer.get_name() != "headless":
		work = DisplayServer.screen_get_usable_rect(screen)
		origin = DisplayServer.screen_get_position(screen)
	if not force and work == last_work and screen == last_screen:
		return
	last_work = work
	last_screen = screen
	var dims := Vector2i(1120 if expanded else 660, EXPANDED if expanded else COMPACT)
	if work.size.x<=0 or work.size.y<=0: return
	var factor:=minf(SCALES[size_choice],minf(float(work.size.x)/dims.x,float(work.size.y)/dims.y))
	var pixels:=Vector2i(roundi(dims.x*factor),roundi(dims.y*factor))
	win.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_size=dims
	win.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_IGNORE
	win.size=pixels
	var x:=work.position.x+(work.size.x-pixels.x)/2
	var y:=work.end.y-pixels.y
	if floating:
		x=clampi(float_anchor.x-pixels.x/2,work.position.x,work.end.x-pixels.x)
		y=clampi(float_anchor.y-pixels.y,work.position.y,work.end.y-pixels.y)
	else:
		if work.position.x>origin.x: x=work.position.x
		elif DisplayServer.get_name()!="headless" and work.size.x<DisplayServer.screen_get_size(screen).x: x=work.end.x-pixels.x
		if work.position.y>origin.y: y=work.position.y
	win.position=Vector2i(x,y)
	street.position.y = dims.y - STREET_HEIGHT
	$HUD.offset_top = dims.y - COMPACT
	$HUD.offset_bottom = $HUD.offset_top + HUD_HEIGHT
	$Drawer.anchor_bottom = 0
	$Drawer.offset_top = 0
	$Drawer.offset_bottom = maxi(0,dims.y - COMPACT)
	street.position.x = maxi(0,(dims.x-660)/2)
	street.span = ceili(mini(dims.x,660) / 3.0)
	if DisplayServer.get_name() == "Windows":
		win.mouse_passthrough_polygon = _silhouette(pixels)

func _silhouette(dims: Vector2i) -> PackedVector2Array:
	# Windows clips both rendering and pointer input to this same outline.
	# Reserve the walkable lane so moving sprites are visible across its full width.
	return PackedVector2Array([Vector2(0, 0), Vector2(dims.x, 0),
		Vector2(dims.x, dims.y), Vector2(0, dims.y)])

func _toggle() -> void:
	expanded = not expanded
	if expanded: rpg.refresh()
	else: rpg.skill_window.hide()
	$Drawer.visible = expanded
	$HUD/Bar/Expand.text = "Collapse" if expanded else "Expand"
	_dock(true)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_toggle()

func _choose_class(index: int) -> void:
	hit_pending = false
	street.impact = 0
	rpg.selected=-1
	street.job = index
	rpg.refresh()
	_save(false)

func _travel(index: int) -> void:
	if index == band:
		return
	hit_pending = false
	band = index
	row = 0
	_sync_encounter()
	health = _max_health()
	street.next_encounter()
	_save(false)

func _sync_encounter() -> void:
	street.band = band
	street.row = row
	street.boss = row == roster[band].size()-1
	street.select_monster(roster[band][row].key)
	$Drawer/Details/Picks/Map.selected = band
	$Drawer/Details/Picks/Class.selected = street.job

func _max_health() -> int:
	return (22 + 3 * int(roster[band][row].level)) * (2 if row == roster[band].size()-1 else 1)

func _process(delta: float) -> void:
	_finish_drag()
	var in_range: bool = street.approach(delta,rpg.move_rate())
	guard_time = maxf(0,guard_time-delta)
	if in_range:
		enemy_timer -= delta
		if enemy_timer <= 0 and not street.enemy_walk:
			enemy_timer = 1.35
			rpg.update_hp()
			var special: bool=street.monster_strike()
			if special:
				last_notice=street.BOSS_MOVES[band]
				notice_left=1.2
		if street.consume_enemy_contact():
			var incoming:=int(roster[band][row].level)*2
			if street.enemy_special: incoming+=maxi(5,incoming/2)
			if randf()>=rpg.evade():
				rpg.h.hp-=maxi(1,incoming-rpg.defense()-int(guard_time))
			if rpg.h.hp <= 0:
				rpg.h.hp = rpg.max_hp()
				health = _max_health()
				hit_pending = false
				street.next_encounter()
				last_notice = "Recovered at infirmary"
				notice_left = 2
				return
		next_hit -= delta
	dock_timer -= delta
	autosave += delta
	notice_left = maxf(0.0, notice_left - delta)
	if in_range and next_hit <= 0 and not hit_pending:
		next_hit = 1.0/rpg.attack_rate()
		var skill: String = rpg.next_skill()
		if skill in ["Meditate","Breath of life","HP Transfer","Purify","Resurrection","Heaven's Charm"]:
			rpg.h.hp = mini(rpg.max_hp(),rpg.h.hp+rpg.max_hp()*int(rpg.h.skills[skill])/5)
			last_notice = skill
			notice_left = 2
			skill = ""
		elif skill in ["Fortify","Divine Shield","Speed Up","Power Up","Team Protect","Evasion","Agility Boost","Team Power Up","Massive Haste","Berserk Aura"]:
			guard_time = 3+int(rpg.h.skills[skill])
			last_notice = skill
			notice_left = 2
			skill = ""
		street.cast_speed = rpg.cast_rate() if skill!="" else 1.0
		var power: int=rpg.attack()
		if randf()<rpg.crit(): power=roundi(power*1.5)
		power+=rpg.companions().size()*(2+int(rpg.h.level))
		street.begin_attack(power,skill,int(rpg.h.skills.get(skill,0)))
		hit_pending = true
	var frame := clampi(int((0.64-street.impact)/0.08),0,7)
	while hit_pending and frame >= street.contacts[0]:
		street.damage = ceili(float(street.budget)/street.contacts.size())
		street.budget -= street.damage
		street.contacts.pop_front()
		hit_pending = not street.contacts.is_empty()
		health -= street.damage
		street.recoil=0.14
		if health <= 0:
			hit_pending = false
			gold += 20 if street.boss else 4
			rpg.reward(int(roster[band][row].level),street.boss)
			row += 1
			if row == roster[band].size():
				row = 0
				band = (band + 1) % roster.size()
			_sync_encounter()
			wave += 1
			street.next_encounter()
			health = _max_health()
	if dock_timer <= 0:
		rpg.update_hp()
		dock_timer = 2
		_dock(false)
	if autosave >= 30:
		autosave = 0
		_save(false)
	_refresh()

func _refresh() -> void:
	var entry: Dictionary = roster[band][row]
	street.health_ratio = float(health) / _max_health()
	$HUD/Bar/School.text = "%s   /   %s" % [street.MAPS[band], street.JOBS[street.job]]
	wave_label.text = last_notice if notice_left > 0 else "%s%s  Lv %d" % ["BOSS  " if street.boss else "",entry.title,entry.level]
	$Drawer/Details/Status.text = "%s   |   Encounter %d of %d   |   %d / %d HP" % [entry.title,row+1,roster[band].size(),health,_max_health()]
	$Drawer/Details/Health.max_value = _max_health()
	$Drawer/Details/Health.value = health
	$Drawer/Details/Record.text = "Waves cleared   %d      Gold   %d" % [wave - 1, gold]

func _save(manual: bool) -> void:
	var data := ConfigFile.new()
	data.set_value("display","preset",size_choice)
	data.set_value("display","floating",floating)
	data.set_value("display","anchor",float_anchor)
	data.set_value("rpg","heroes",rpg.heroes)
	data.set_value("rpg","bank",rpg.bank)
	data.set_value("patrol", "class", street.job)
	data.set_value("patrol", "band", band)
	data.set_value("patrol", "row", row)
	data.set_value("patrol", "wave", wave)
	data.set_value("patrol", "health", health)
	data.set_value("patrol", "gold", gold)
	var err := data.save(SAVE_PATH)
	if manual or err != OK:
		last_notice = "Saved" if err == OK else "Save failed"
		notice_left = 3
		feedback.text = last_notice
		_refresh()

func _load_patrol() -> void:
	var data := ConfigFile.new()
	if data.load(SAVE_PATH) == OK:
		size_choice=clampi(int(data.get_value("display","preset",1)),0,SCALES.size()-1)
		floating=bool(data.get_value("display","floating",false))
		float_anchor=data.get_value("display","anchor",Vector2i.ZERO)
		band = clampi(int(data.get_value("patrol","band",0)),0,roster.size()-1)
		row = clampi(int(data.get_value("patrol","row",0)),0,roster[band].size()-1)
		street.job = clampi(int(data.get_value("patrol","class",0)),0,3)
		wave = maxi(1, int(data.get_value("patrol", "wave", 1)))
		health = clampi(int(data.get_value("patrol", "health", _max_health())), 1, _max_health())
		gold = maxi(0, int(data.get_value("patrol", "gold", 0)))

		rpg.bank = data.get_value("rpg","bank",[])
		rpg.heroes = data.get_value("rpg","heroes",{})
	if rpg.heroes.is_empty():
		var legacy := ProjectSettings.globalize_path("res://").path_join("../save_data.json")
		if FileAccess.file_exists(legacy):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string(legacy))
			if parsed is Dictionary and parsed.get("hero") is Dictionary:
				var hero: Dictionary = parsed.hero
				var index: int = street.JOBS.find(hero.get("job",""))
				if index >= 0:
					var imported: Dictionary = rpg.profile()
					for key in imported:
						if hero.has(key): imported[key] = hero[key]
					rpg.heroes[hero.job] = imported
					street.job = index
					gold += int(hero.get("gold",0))

func _exit_game() -> void:
	_save(false)
	get_tree().quit()
