import bpy
print([ (s.name, len(s.objects)) for s in bpy.data.scenes ], "active", bpy.context.window.scene.name)
g = bpy.data.objects.get("ForestGround")
print("ground", g and g.users_scene[0].name, g and g.data.name, g and [a.name for a in g.data.color_attributes])
m = g.data.materials[0]
print("mat", m.name, [(n.type, getattr(n, "layer_name", "")) for n in m.node_tree.nodes])
print([(l.from_node.type, l.to_socket.name) for l in m.node_tree.links])
c = g.data.color_attributes[0]
print("sample colours", [tuple(round(v, 2) for v in c.data[i].color) for i in (0, 500, 5000)])
