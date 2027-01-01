extends SceneTree
## In de editor staat de trein op de x-as: ligt het spoor daar dan ook?
func _initialize() -> void:
	var n = load("res://scenes/gewest.tscn").instantiate()
	for k in n.get_children():
		if k.name != "Route": n.remove_child(k); k.free()
	root.add_child(n)
	await process_frame
	var ro = n.get_node("Route")
	ro.recht_voor_editor()
	var fout := 0
	for x in [0.0, -100.0, -202.0]:
		var p: Vector3 = ro.stroom.global_transform * ro.punt(x, 0.0, 0.0).origin
		var goed: bool = p.distance_to(Vector3(x, 0, 0)) < 0.05
		print("✓ " if goed else "✗ ", "spoor bij %.0f m achter de neus: %s" % [-x, p])
		if not goed: fout += 1
	ro.bouw()
	if ro.get_children().filter(func(q): return q == ro.stroom or q.get_script() == ro.stroom.get_script()).size() != 1: fout += 1; print("✗ opnieuw bouwen laat een oude wereld staan")
	print("alles goed" if fout == 0 else "%d fout" % fout)
	quit(1 if fout else 0)
