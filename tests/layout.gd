extends SceneTree
const Arena = preload("res://scripts/arena.gd")
const Geo = preload("res://scripts/geometry.gd")
func _initialize():
    run.call_deferred()

func run():
    var floor_layer = Arena.Floor.new()
    root.add_child(floor_layer)
    for i in Geo.DATA.LEVELS.size():
        var map = Geo.new(i)
        var flow = map.flow_to(Geo.point(map.data.start))
        for cell in Geo.CELLS:
            if map.open_cells[cell] and flow[cell] < 0:
                printerr("Unreachable floor in stage ", i)
                quit(1)
                return
        for target in map.data.guards + map.data.supplies + [map.data.exit]:
            if map.solid(Geo.point(target), Geo.RADIUS):
                printerr("Blocked target ", target)
                quit(1)
                return
        floor_layer.zone = map.data
        floor_layer.queue_redraw()
        await process_frame
        await process_frame
        print("Checked floor ", i + 1, " and all ", map.data.props.size(), " props")
    floor_layer.queue_free()
    await process_frame
    quit(0)
