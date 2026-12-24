extends Node2D
## Soldier_layer.gd — draws every living soldier in one _draw pass.

const Art = preload("res://scripts/art.gd")

var game = null


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if game == null:
		return
	for s in game.soldiers:
		if not s.alive:
			continue
		var sq = s.squad
		if sq == null or not sq.alive:
			continue
		if sq.garrison != null or sq.in_transport != null:
			continue
		if s.team != 0 and not game.soldier_visible_to(s, 0):
			continue
		var tex: Texture2D = Art.soldier_tex_ext(s.team, s.wclass)
		draw_set_transform(s.position, s.heading, Vector2.ONE)
		draw_texture(tex, Vector2(-7.0, -7.0))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
