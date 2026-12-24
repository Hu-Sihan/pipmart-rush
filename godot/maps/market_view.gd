extends "res://maps/map_view.gd"

var market_props := preload("res://maps/market_props.gd").new()


func setup(store: Node3D, race) -> void:
	super.setup(store,race)
	add_child(market_props)
	market_props.setup(self,race)


func draw(g: Dictionary, me: int, dt: float, race, intro: bool, guide: Dictionary = {}) -> void:
	super.draw(g,me,dt,race,intro,guide)
	market_props.draw(g,me,race,intro)
