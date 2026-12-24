extends "res://shopping_ui.gd"


func _update() -> void:
	if _data.get("tool",-1)<0 and _buttons.has("find"):
		_buttons.find.icon = preload("res://ui/find.svg")
		_buttons.find.tooltip_text = _t("Find a missing item (F)", "寻找清单商品 (F)")
	super._update()
	if opened or _phase!="playing" or not _data.has("tool"):return
	if not _buttons.has("throw"): _button("throw",_hud,Color("ffce64"))
	_buttons["throw"].hide()
	var w := _root.size.x
	var h := _root.size.y
	var pad := _touch or _compact
	var total := 0
	var left := 0
	for i in _data.items.size():
		var id: int = _data.items[i]
		if not _data.get("extra",{}).has(id):
			total += _data.goals[i]
			left += _data.left[id]
	var market: bool = _data.get("course",-1)==Courses.MARKET
	var caption := _t("List","清单") if market else _t("Required","必选")
	_show("list",Rect2(15,15,144,46),caption+" %d/%d"%[total-left,total],17)
	if not market: _buttons.find.hide()
	if _data.stunned or _data.state not in ["wait","shop","loose"] or _data.get("outdoors",false):return
	if _data.state=="loose" and _data.get("capacity",10)==5: _buttons.action.text = ("" if pad else "E  ")+_t("Pick up basket","捡回篮子")
	if _data.get("capacity",10)==5 and _data.cooldown<=0: _buttons.dash.text = _t("Boost","加速")
	var tool: int = _data.tool
	if tool>=0:
		_buttons.find.icon = _data.tool_icon
		_buttons.find.tooltip_text = _data.tool_help
		var tool_label: String = _data.tool_name+(" ×%d"%_data.ammo if tool==4 else "")
		_show("find",Rect2(w-282 if pad else w-458,h-144 if pad else h-77,126,54),("" if pad else "F ")+tool_label,17)
	if _data.state=="shop" and _data.bag:
		_buttons["throw"].icon = ICONS[_data.bag.back()]
		_show("throw",Rect2(w-310 if pad else w-458,h-75 if pad else h-136,116,50),("" if pad else "R ")+_t("Throw","扔出"),17)


func _draw_card() -> void:
	if _phase!="countdown" or _data.get("course",-1)==Courses.MARKET:
		super._draw_card()
		return
	_text(_card,_t("Get ready!", "准备开抢！"),0,18,422,38,PAPER,HORIZONTAL_ALIGNMENT_CENTER,7)
	_text(_card,str(_data.countdown),0,128,422,160,GOLD,HORIZONTAL_ALIGNMENT_CENTER,16)
	_card.draw_style_box(_style(PAPER,24,3),Rect2(0,230,422,224))
	var caption := _t("Buy required items and leave","买齐必选商品即可离场")
	if _data.get("extra",{}): caption += _t("  ·  Gold is optional", "  ·  金色为可选")
	_text(_card,caption,10,257,402,19)
	for i: int in _data.items.size():
		var id: int = _data.items[i]
		var row := floori(i/3.0)
		var count := mini(3, _data.items.size() - row*3)
		var x := 16+132*(i%3)+66*(3-count)
		var y := 280+82*row+(41 if _data.items.size()<=3 else 0)
		_card.draw_style_box(_style(GOLD if _data.get("extra",{}).has(id) else TILE,12),Rect2(x,y,126,75))
		_card.draw_texture_rect(ICONS[id],Rect2(x+17,y+1,48,48),false)
		_text(_card,"×%d"%_data.goals[i],x+71,y+24,36,19)
		_text(_card,product(id),x+4,y+59,118,16)


func _draw_list() -> void:
	if _data.get("course",-1)==Courses.MARKET:
		super._draw_list()
		return
	var c := _card
	var partner := _partner_data()
	var second := _dialog == "partner" and not partner.is_empty()
	var shopper := partner if second else _data
	var title := _t("Shopping list", "采购清单")
	if not partner.is_empty():
		title = ("P2  " if second else "P1  ") + title
	_text(c, title, 26, 55, 370, 28)
	_text(c, _t("Item", "商品"), 24, 96, 140, 15, MUTED)
	_text(c, _t("Aisle", "分区"), 161, 96, 101, 15, MUTED)
	_text(c, _t("Paid", "已结"), 266, 96, 68, 15, MUTED)
	_text(c, _t("Basket","篮内") if shopper.capacity==5 else _t("Cart","车内"), 332, 96, 65, 15, MUTED)
	for i: int in shopper.items.size():
		var id: int = shopper.items[i]
		var zone := MAP.zone_of(id)
		var y := 128 + 38 * i
		var optional: bool = shopper.extra.has(id)
		var need: int = shopper.extra.get(id,shopper.left[id])
		var have: int = shopper.bag.count(id)
		var goal: int = shopper.goals[i]
		if optional:
			c.draw_style_box(_style(Color("ffe9a1"), 10), Rect2(15, y - 18, 392, 36))
			c.draw_style_box(_style(RED, 7), Rect2(58, y + 2, 47, 15))
			_text(c, _t("+%d", "选 +%d")%shopper.bonus, 58, y + 9, 47, 12, PAPER)
		c.draw_texture_rect(ICONS[id], Rect2(20, y - 17, 34, 34), false)
		_text(c, product(id), 58, y - 7 if optional else y, 110, 16, INK, HORIZONTAL_ALIGNMENT_LEFT)
		var department: String = MAP.ZONES[zone] if _zh else MAP.EN_ZONES[zone]
		if zone in [4,5]:department = _t("General", "普通商品")
		_text(c, department, 169, y, 93, 15, MUTED)
		_text(c, "%d / %d" % [goal - need,goal], 266, y, 68, 18, GREEN if not need else INK)
		if have: c.draw_style_box(_style(GOLD if have > need else MINT, 9), Rect2(345, y - 12, 41, 24))
		_text(c, str(have), 332, y, 65, 16, RED if have > need else INK)
	var controls := _t("E Use   Shift Dash   F Tool   R Throw","E 交互   Shift 冲刺   F 道具   R 投掷")
	if second: controls = _t("Enter Use   R Ctrl Dash   / Tool   . Throw","回车 交互   右 Ctrl 冲刺   / 道具   . 投掷")
	_text(c,controls,22,354,378,15,GREEN)
