class_name ScenePool
extends RefCounted

var total_created := 0
var _scene: PackedScene
var _parent: Node
var _available: Array[Node] = []

func _init(scene: PackedScene, parent: Node, prewarm_count := 0) -> void:
	_scene = scene
	_parent = parent
	for index in prewarm_count:
		var instance := _create_instance()
		release(instance)

func acquire() -> Node:
	if _available.is_empty():
		return _create_instance()
	return _available.pop_back()

func release(instance: Node) -> void:
	if not is_instance_valid(instance) or _available.has(instance):
		return
	if instance.has_method("deactivate"):
		instance.call("deactivate")
	_available.append(instance)

func available_count() -> int:
	return _available.size()

func active_count() -> int:
	return total_created - _available.size()

func _create_instance() -> Node:
	var instance := _scene.instantiate()
	_parent.add_child(instance)
	total_created += 1
	return instance

