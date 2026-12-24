extends "res://race_view.gd"

var market_props := preload("res://maps/market_props.gd").new()


func setup(store: Node3D, race) -> void:
	super.setup(store,race)
	add_child(market_props)
	market_props.setup(self,race)


func draw(g: Dictionary, me: int, dt: float, race, intro: bool, guide: Dictionary = {}) -> void:
	super.draw(g,me,dt,race,intro,guide)
	if _pad.visible and race.nearby(g.p[me]).kind=="basket":_pad.hide()
	market_props.draw(g,me,race,intro)
