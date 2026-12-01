extends RefCounted

const TREES = preload("res://skills.json")
const SLOTS = ["Weapon","Jacket","Gloves","Boots","Ring","Charm"]
const RARITIES = ["Common","Rare","Epic"]
var game
var heroes := {}
var branch := "Shared"
var cooldowns := {}
var body := VBoxContainer.new()
var scroll := ScrollContainer.new()
var message := ""
var patrol_nodes: Array
var h: Dictionary:
	get: return heroes[game.street.JOBS[game.street.job]]

func profile() -> Dictionary:
	var gear := {}
	for slot in SLOTS: gear[slot] = null
	gear.Weapon = item("Weapon",1,0)
	return {"stats":{"POW":8,"DEX":8,"INT":8,"VIT":8},"level":1,"xp":0,"points":4,"sp":2,"scrap":2,"tokens":0,"hp":132,"bag":[],"gear":gear,"skills":{},"active":[null,null],"school":"Sacred Gate"}

var bank: Array = []
var selected := -1
var left_body: VBoxContainer
var hero_body: VBoxContainer
var hp_line: Label
var icons := {}
var skill_index := 0

func gold_frame(fill: String, border: String, pad: int=5) -> StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=Color(fill)
	s.border_color=Color(border)
	s.set_border_width_all(2)
	s.set_corner_radius_all(2)
	for edge in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: s.set_content_margin(edge,pad)
	return s

func pane(parent: HBoxContainer, title: String, ratio: float) -> VBoxContainer:
	var frame:=PanelContainer.new()
	frame.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	frame.size_flags_stretch_ratio=ratio
	frame.add_theme_stylebox_override("panel",gold_frame("#242328","#72604d",5))
	parent.add_child(frame)
	var col:=VBoxContainer.new()
	frame.add_child(col)
	var head:=PanelContainer.new()
	head.add_theme_stylebox_override("panel",gold_frame("#672c2c","#ae8253",3))
	col.add_child(head)
	head.draw.connect(func():
		for side in [0,1]:
			var x:=6.0 if side==0 else head.size.x-7
			var sign_x:=1 if side==0 else -1
			for i in 3:
				var top:=Vector2(x+sign_x*i*5,4)
				var mid:=Vector2(top.x+sign_x*5,head.size.y/2)
				head.draw_line(top,mid,Color("#bd8c47"),2)
				head.draw_line(mid,Vector2(top.x,head.size.y-4),Color("#bd8c47"),2))
	var l:=label(head,title.to_upper())
	l.add_theme_font_size_override("font_size",19)
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	l.modulate=Color("#ffdb8d")
	return col

func clear(parent: Node) -> void:
	for n in parent.get_children():
		parent.remove_child(n)
		n.queue_free()

func icon(key: String) -> Texture2D:
	if not icons.has(key): icons[key]=load("res://art/ui/%s.png"%key.to_lower())
	return icons[key]

func decorate(b: Button, key: String) -> void:
	b.icon=icon(key)
	b.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST

func setup(owner_game) -> void:
	game=owner_game
	for job in game.street.JOBS:
		if not heroes.has(job): heroes[job]=profile()
	var details=game.get_node("Drawer/Details")
	patrol_nodes=details.get_children()
	for n in patrol_nodes: n.hide()
	details.add_theme_constant_override("separation",5)
	var theme:=Theme.new()
	theme.default_font_size=14
	for state in ["normal","hover","pressed","disabled","focus"]:
		var fill: String={"normal":"#453026","hover":"#684831","pressed":"#72392b","disabled":"#302b2b","focus":"#50392c"}[state]
		theme.set_stylebox(state,"Button",gold_frame(fill,"#98673b" if state!="disabled" else "#544b43",3))
	details.theme=theme
	var panes:=HBoxContainer.new()
	panes.size_flags_vertical=Control.SIZE_EXPAND_FILL
	details.add_child(panes)
	left_body=pane(panes,"Bank",0.93)
	hero_body=pane(panes,"Hero",1.14)
	right_body=pane(panes,"Map",0.93)
	prepare_window(theme)
	refresh()

func slots(parent: Control, items: Array, capacity: int, cols: int, storage: bool) -> void:
	var grid:=GridContainer.new()
	grid.columns=cols
	grid.add_theme_constant_override("h_separation",2)
	grid.add_theme_constant_override("v_separation",2)
	parent.add_child(grid)
	for i in capacity:
		var b:=Button.new()
		b.custom_minimum_size=Vector2(50,48) if storage else Vector2(45,42)
		grid.add_child(b)
		if i>=items.size():
			b.disabled=true
			continue
		var it: Dictionary=items[i]
		decorate(b,it.slot)
		b.tooltip_text=describe(it)
		b.add_theme_stylebox_override("normal",gold_frame("#302c2e",["#867763","#5895bf","#b581dc"][int(it.rarity)],1))
		b.pressed.connect(pick.bind(i,storage))

var left_tab := "Bank"
var right_tab := "Map"
var hero_tab := "Inventory"
var right_body: VBoxContainer
var skill_window := Window.new()

func section(parent: Control, fill: String, border: String) -> VBoxContainer:
	var panel:=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",gold_frame(fill,border,6))
	parent.add_child(panel)
	var col:=VBoxContainer.new()
	panel.add_child(col)
	return col

func strip(parent: Control, centered:=false) -> HBoxContainer:
	var line:=HBoxContainer.new()
	parent.add_child(line)
	if centered: line.alignment=BoxContainer.ALIGNMENT_CENTER
	return line

func prepare_window(theme: Theme) -> void:
	skill_window.visible=false
	skill_window.force_native=true
	skill_window.title="Novus Rising · Skill Tree"
	skill_window.size=Vector2i(580,440)
	skill_window.min_size=Vector2i(380,260)
	skill_window.transient=true
	skill_window.theme=theme
	game.add_child(skill_window)
	skill_window.close_requested.connect(skill_window.hide)
	var panel:=PanelContainer.new()
	skill_window.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel",gold_frame("#242328","#ae8253",12))
	panel.add_child(scroll)
	scroll.add_child(body)
	body.size_flags_horizontal=Control.SIZE_EXPAND_FILL

func select(title: String) -> void:
	message=""
	match title:
		"Bank","Status": left_tab=title
		"Crafting","Map": right_tab=title
		"Inventory","Formation":
			hero_tab=title
			selected=-1
		"Skills":
			if not skill_window.visible:
				skill_window.popup_centered()
			skill_window.grab_focus()
	refresh()

func pick(i: int,storage: bool) -> void:
	if storage:
		if h.bag.size()>=24:
			message="Inventory is full."
			refresh()
			return
		h.bag.append(bank.pop_at(i))
		changed("Withdrawn to inventory.")
	else:
		selected=i
		message=""
		refresh()

func deposit() -> void:
	if selected>=0 and selected<h.bag.size() and bank.size()<36:
		bank.append(h.bag.pop_at(selected))
		changed("Deposited in bank.")

func move_all(to_bank: bool) -> void:
	var src: Array=h.bag if to_bank else bank
	var dest: Array=bank if to_bank else h.bag
	var limit:=36 if to_bank else 24
	while not src.is_empty() and dest.size()<limit:
		dest.append(src.pop_back())
	changed()

func companions() -> Array:
	return h.get("formation",[])

func toggle_member(index: int) -> void:
	var party:=companions().duplicate()
	if index==game.street.job: return
	if index in party: party.erase(index)
	elif party.size()<2: party.append(index)
	h.formation=party
	changed()

func hero_card() -> void:
	var parchment:=section(hero_body,"#856749","#514331")
	var line:=strip(parchment,true)
	for side in 3:
		if side==1:
			var mid:=VBoxContainer.new()
			line.add_child(mid)
			var portrait:=TextureRect.new()
			portrait.texture=icon("portrait%d"%game.street.job)
			portrait.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			portrait.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			portrait.custom_minimum_size=Vector2(112,90)
			mid.add_child(portrait)
			label(mid,"%s · Lv %d"%[job_name(),h.level]).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			var xp:=ProgressBar.new()
			xp.show_percentage=false
			xp.max_value=h.level*24
			xp.value=h.xp
			xp.custom_minimum_size.y=6
			mid.add_child(xp)
		else:
			var col:=VBoxContainer.new()
			line.add_child(col)
			for i in 3:
				var slot: String=SLOTS[i+(3 if side==2 else 0)]
				var b:=button(col,"",remove_item.bind(slot),not h.gear[slot] or h.bag.size()>=24)
				decorate(b,slot)
				b.tooltip_text="%s · %s"%[slot,describe(h.gear[slot])]
				if h.gear[slot]: b.tooltip_text+=" · Click to unequip"
	label(parchment,"%s     •     %d gold"%[h.school,game.gold]).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER

func draw_hero() -> void:
	hero_card()
	var center:=section(hero_body,"#242126","#55483b")
	center.get_parent().size_flags_vertical=Control.SIZE_EXPAND_FILL
	if hero_tab=="Inventory":
		slots(center,h.bag,24,8,false)
		if selected>=0 and selected<h.bag.size():
			var it: Dictionary=h.bag[selected]
			label(center,"%s · Equipped %d"%[describe(it),power(h.gear[it.slot])])
			var actions:=strip(center)
			button(actions,"Equip",equip.bind(selected))
			button(actions,"Dismantle",dismantle.bind(selected))
			button(actions,"Deposit",deposit,bank.size()>=36)
	else:
		label(center,"Patrol leader")
		var leads:=strip(center)
		for i in game.street.JOBS.size():
			var b:=button(leads,"",game._choose_class.bind(i),i==game.street.job)
			b.icon=icon("portrait%d"%i)
			b.add_theme_constant_override("icon_max_width",38)
			b.tooltip_text="Lead with "+str(game.street.JOBS[i])
		label(center,"Companions   %d / 2"%companions().size())
		var party:=strip(center)
		for i in game.street.JOBS.size():
			if i!=game.street.job:
				button(party,("✓ " if i in companions() else "+ ")+str(game.street.JOBS[i]),toggle_member.bind(i),companions().size()==2 and i not in companions())
	var switches:=strip(hero_body,true)
	for key in ["Inventory","Formation"]:
		var b:=button(switches,key,select.bind(key),hero_tab==key)
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var nav:=strip(hero_body,true)
	for key in ["Bank","Status","Skills","Crafting","Map"]:
		var b:=button(nav,"",select.bind(key))
		decorate(b,key)
		b.custom_minimum_size=Vector2(43,34)
		b.tooltip_text="Skill Tree" if key=="Skills" else key

func draw_left() -> void:
	if left_tab=="Bank":
		label(left_body,"Shared bank   ·   %d / 36"%bank.size())
		slots(left_body,bank,36,6,true)
		var bar:=strip(left_body)
		button(bar,"Take all",move_all.bind(false),bank.is_empty() or h.bag.size()>=24)
		button(bar,"Stash all",move_all.bind(true),h.bag.is_empty() or bank.size()>=36)
	else:
		hp_line=label(left_body,"")
		update_hp()
		label(left_body,"Attack %.2f/s   ·   Movement ×%.2f"%[attack_rate(),move_rate()])
		label(left_body,"Crit %.1f%%   ·   Evade %.1f%%"%[crit()*100,evade()*100])
		label(left_body,"Cooldown %.1fs   ·   Cast ×%.2f"%[cooldown(),cast_rate()])
		label(left_body,"%d attribute points"%h.points)
		for key in h.stats: button(left_body,"%s   %d     +"%[key,h.stats[key]],allocate.bind(key),h.points<=0)
	if message: label(left_body,message)

func draw_right() -> void:
	if right_tab=="Map":
		var map_card:=section(right_body,"#786548","#ac9360")
		label(map_card,"Campus districts").horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		var route:=Control.new()
		route.custom_minimum_size=Vector2(280,290)
		map_card.add_child(route)
		var stops: Array[Vector2]=[]
		for i in game.street.MAPS.size():
			var pt:=Vector2([15,49,28,63,43,16][i],247-i*46)
			stops.append(pt+Vector2(10,14))
			var b:=button(route,"%s   %d–%d"%[game.street.MAPS[i],i*20+1,(i+1)*20],travel.bind(i),game.band==i)
			b.position=pt
			b.tooltip_text="Patrol "+str(game.street.MAPS[i])
		route.draw.connect(func():
			var ink:=Color("#a99368")
			for y in 9:
				for x in 8:
					var corner:=Vector2(x*39+(y%2)*12,y*32+5)
					route.draw_rect(Rect2(corner,Vector2(19+(x*y)%9,13)),ink,false,1)
					route.draw_line(corner+Vector2(2,2),corner+Vector2(16,2),ink,1)
			for i in range(1,stops.size()):
				route.draw_line(stops[i-1],stops[i],Color("#d9bc79"),4))
		label(right_body,"Encounter %d / %d"%[game.row+1,game.roster[game.band].size()])
	else:
		label(right_body,"%d scrap    %d boss tokens"%[h.scrap,h.tokens])
		var w=h.gear.Weapon
		if w and w.refine<9:
			var n:=int(w.refine)
			button(right_body,"Refine +%d → +%d · %d%%"%[n,n+1,100-n*8],refine,h.scrap<n+2 or game.gold<(n+1)*10)
			label(right_body,"%d scrap   ·   %d gold"%[n+2,(n+1)*10])
		label(right_body,"Epic gear   ·   6 scrap + 1 token")
		var grid:=GridContainer.new()
		grid.columns=2
		right_body.add_child(grid)
		for slot in SLOTS: decorate(button(grid,slot,craft.bind(slot),h.bag.size()>=24 or h.scrap<6 or h.tokens<1),slot)

func refresh() -> void:
	if not game: return
	for panel in [left_body,hero_body,right_body]:
		for n in panel.get_children().slice(1):
			panel.remove_child(n)
			n.queue_free()
	left_body.get_child(0).get_child(0).text=left_tab.to_upper()
	right_body.get_child(0).get_child(0).text=right_tab.to_upper()
	draw_left()
	draw_hero()
	draw_right()
	if skill_window.visible:
		clear(body)
		skill_window.title="Novus Rising · %s Skill Tree"%job_name()
		show_skills()

func update_hp() -> void:
	if left_tab=="Status" and is_instance_valid(hp_line):
		hp_line.text="HP %d / %d    ATK %d    Hybrid DEF %d"%[h.hp,max_hp(),attack(),defense()]

func travel(i: int) -> void:
	game._travel(i)
	refresh()
func job_name() -> String: return game.street.JOBS[game.street.job]
func item(slot: String,level: int,rarity: int) -> Dictionary:
	return {"slot":slot,"level":level,"rarity":rarity,"refine":0}
func power(it) -> int: return int(it.level+(1+it.rarity)*3+it.refine*3) if it else 0
func describe(it) -> String:
	return "%s %s +%d · %d power" % [RARITIES[int(it.rarity)],it.slot,it.refine,power(it)] if it else "Empty"
func row() -> HBoxContainer:
	var bar := HBoxContainer.new()
	body.add_child(bar)
	return bar
func label(parent,caption: String) -> Label:
	var l := Label.new()
	l.text=caption
	parent.add_child(l)
	return l
func button(parent,caption: String,fn: Callable,locked: bool=false) -> Button:
	var b := Button.new()
	b.text=caption
	b.disabled=locked
	b.pressed.connect(fn)
	parent.add_child(b)
	return b
func changed(note: String="") -> void:
	selected=-1
	message=note
	refresh()
	game._save(false)
func allocate(key) -> void:
	if h.points>0:
		h.points-=1
		h.stats[key]+=1
		changed()
func max_hp() -> int: return 80+int(h.stats.VIT)*6+int(h.level)*4+int(h.stats.POW)*2
func defense() -> int:
	var val:=floori(h.stats.VIT/3.0+h.stats.POW*0.20)
	for slot in SLOTS.slice(1): val+=power(h.gear[slot])
	return val
func attack_rate() -> float: return 1.0+minf(0.90,h.stats.DEX*0.006)
func move_rate() -> float: return 1.0+minf(0.85,h.stats.DEX*0.005)
func crit() -> float: return minf(0.40,0.02+h.stats.DEX*0.0015)
func evade() -> float: return minf(0.35,h.stats.DEX*0.0012)
func cast_rate() -> float: return 1.0+minf(0.80,h.stats.INT*0.008)
func cooldown() -> float: return 7.0/(1.0+minf(1.2,h.stats.INT*0.007))
func attack() -> int:
	var total:=3+floori(h.stats.POW+h.stats.INT*0.8+h.stats.DEX*0.22)+power(h.gear.Weapon)
	for rows in TREES.data[job_name()].values():
		for skill in rows:
			if skill[2]: total+=3*int(h.skills.get(skill[0],0))
	return total
func equip(i: int) -> void:
	if i>=h.bag.size(): return
	var it: Dictionary=h.bag.pop_at(i)
	if h.gear[it.slot]: h.bag.append(h.gear[it.slot])
	h.gear[it.slot]=it
	changed()
func remove_item(slot) -> void:
	if h.bag.size()<24 and h.gear[slot]:
		h.bag.append(h.gear[slot])
		h.gear[slot]=null
		changed()
func dismantle(i: int) -> void:
	if i<h.bag.size():
		h.scrap+=2+int(h.bag.pop_at(i).rarity)
		changed()
func craft(slot) -> void:
	if h.bag.size()<24 and h.scrap>=6 and h.tokens>=1:
		h.scrap-=6
		h.tokens-=1
		h.bag.append(item(slot,h.level,2))
		changed("Crafted epic "+slot)
func refine() -> void:
	var w=h.gear.Weapon
	if not w: return
	var n:=int(w.refine)
	if n>=9 or h.scrap<n+2 or game.gold<(n+1)*10: return
	h.scrap-=n+2
	game.gold-=(n+1)*10
	if randi_range(0,99)<100-n*8:
		w.refine+=1
		changed("Refinement succeeded.")
	else: changed("Refinement failed. Weapon retained.")

func requirements(skill: Array) -> Array:
	var lv:=int(skill[1])
	var rank:=int(h.skills.get(skill[0],0))
	var gates: Array=[["Lv %d"%lv,h.level>=lv],["%d SP"%(rank+1),h.sp>=rank+1]]
	if branch!="Shared": gates.append(["%s %d"%[branch,lv+4],h.stats[branch]>=lv+4])
	var prior: Array=[]
	for s in TREES.data[job_name()][branch]:
		if s[1]<lv and (prior.is_empty() or s[1]>prior[1]): prior=s
	if not prior.is_empty(): gates.append([str(prior[0])+" rank 2",h.skills.get(prior[0],0)>=2])
	return gates
func learn(skill: Array) -> void:
	var rank:=int(h.skills.get(skill[0],0))
	if rank>=3: return
	for gate in requirements(skill):
		if not gate[1]: return
	h.sp-=rank+1
	h.skills[skill[0]]=rank+1
	changed()
func set_branch(value) -> void:
	branch=value
	skill_index=0
	refresh()
func assign(skill,slot) -> void:
	if h.skills.get(skill[0],0)<=0 or skill[2]: return
	var prev:int=h.active.find(skill[0])
	if prev>=0: h.active[prev]=null
	h.active[slot]=skill[0]
	changed()
func show_skills() -> void:
	label(body,"%d SP    Active 1: %s    Active 2: %s" % [h.sp,h.active[0] if h.active[0] else "Empty",h.active[1] if h.active[1] else "Empty"])
	var branches:=row()
	for key in TREES.data[job_name()]: button(branches,key,set_branch.bind(key),key==branch)
	var skills: Array=TREES.data[job_name()][branch]
	skill_index=clampi(skill_index,0,skills.size()-1)
	var graph:=Control.new()
	body.add_child(graph)
	var sorted:=skills.duplicate()
	sorted.sort_custom(func(a,b): return a[1]<b[1])
	var positions: Dictionary={}
	var depth := -1
	var last_level := -1
	var sibling := 0
	for node in sorted:
		if int(node[1])!=last_level:
			depth+=1
			last_level=int(node[1])
			sibling=0
		var pos:=Vector2(8+sibling*136,depth*35)
		sibling+=1
		positions[node[0]]=pos
		var btn:=button(graph,str(node[0]),inspect_skill.bind(skills.find(node)))
		btn.position=pos
		btn.custom_minimum_size=Vector2(122,26)
		btn.add_theme_font_size_override("font_size",12)
		btn.tooltip_text="%s · Lv %d"%[node[0],node[1]]
		btn.modulate=Color("#ffdb8d") if node==skills[skill_index] else Color.WHITE
	graph.custom_minimum_size.y=(depth+1)*35
	graph.draw.connect(func():
		for node in skills:
			var prior: Array=[]
			for other in skills:
				if other[1]<node[1] and (prior.is_empty() or other[1]>prior[1]): prior=other
			if not prior.is_empty():
				graph.draw_line(positions[prior[0]]+Vector2(60,24),positions[node[0]]+Vector2(60,2),Color("#bf985c"),2))
	var skill: Array=skills[skill_index]
	var info:=VBoxContainer.new()
	body.add_child(info)
	body.move_child(info,2)
	label(info,"%s   ·   Rank %d/3"%[skill[0],h.skills.get(skill[0],0)])
	var req:=HFlowContainer.new()
	info.add_child(req)
	var locked:=false
	for gate in requirements(skill):
		var l:=label(req,gate[0])
		if not gate[1]:
			l.modulate=Color.SALMON
			locked=true
	var bar:=HBoxContainer.new()
	info.add_child(bar)
	button(bar,"Learn",learn.bind(skill),locked or h.skills.get(skill[0],0)>=3)
	if skill[2]: label(bar,"Passive · auto active")
	else:
		for i in 2: button(bar,"Slot %d"%(i+1),assign.bind(skill,i),h.skills.get(skill[0],0)==0)

func inspect_skill(index: int) -> void:
	skill_index=index
	refresh()

func next_skill() -> String:
	var now:=Time.get_ticks_msec()
	for name_text in h.active:
		if name_text and now>=int(cooldowns.get(job_name()+name_text,0)):
			cooldowns[job_name()+name_text]=now+roundi(cooldown()*1000)
			return name_text
	return ""
func reward(level: int,boss: bool) -> void:
	h.xp+=12+4*level
	h.scrap+=1
	if boss: h.tokens+=1
	if h.bag.size()<24 and (boss or randf()<0.24):
		h.bag.append(item(SLOTS.pick_random(),level,int(boss)))
	while h.xp>=h.level*24:
		h.xp-=h.level*24
		h.level+=1
		h.sp+=4
		h.points+=4
		h.hp=max_hp()
	h.hp=mini(max_hp(),h.hp+maxi(1,max_hp()/12))
	if game.expanded: refresh()
