"""Build Candy Works. Run with Blender 5.1 --background --factory-startup --python."""
from pathlib import Path
import math
from math import sin, cos, pi, tau
import random

import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / "pinyata-game-project-godot/assets/candy_works"
OUT.mkdir(parents=True, exist_ok=True)
random.seed(28)
bpy.context.preferences.filepaths.save_version = 0
original = bpy.context.scene
materials = {}
parts = {}
scenes = []


def material(name, value, roughness=.54, metal=0, alpha=1):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    color = tuple((int(value[i:i+2], 16) / 255)**2.2 for i in (0, 2, 4)) + (alpha,)
    mat.diffuse_color = color
    shader = mat.node_tree.nodes.get("Principled BSDF")
    for key, setting in [("Base Color", color), ("Metallic", metal),
                         ("Roughness", roughness), ("Alpha", alpha)]:
        shader.inputs[key].default_value = setting
    if alpha < 1:
        mat.surface_render_method = 'BLENDED'
        mat.use_backface_culling = True
    materials[name] = mat


for name, hex_color in dict(ink="29172c", snow="fff7df", cream="ffda96", lemon="ffbc09",
                             flame="ff671d", scarlet="ed2145", berry="ee449c", blue="2366e6",
                             sky="34c1ff", violet="973cc2", lilac="e092e5", lime="b7db28",
                             sea="04ad7a", leaf="6e9c22", teal="008f87", plum="582259",
                             tongue="ff5460", hoof="58283c", chestnut="ac4931").items():
    material(name, hex_color)
material("Gilt", "ffae22", .27, .27)
material("Sunlight", "ffe08c", .25, .2)
material("Nickel", "c6c3cd", .28, .46)
material("Jade", "20b78b", .26, .12)
material("Deep green", "116159", .31, .12)
material("Rim", "77ecc0", .28)
material("Float glass", "be8fc9", .18, .03, .32)
material("Glint", "fffafa", .18, 0, .71)
material("Maple", "f8ac51", .36)
material("Grain", "e7943c", .42)
material("Lacquer", "f32b22", .25)
material("Ribbon", "ffce52", .32)
material("Porcelain", "ff9963", .28)
for color in ["scarlet", "berry", "lime", "blue", "violet", "flame", "lemon", "snow"]:
    mat = materials[color].copy()
    mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = .23
    materials["Sweet " + color] = mat


def begin(name):
    scene = bpy.data.scenes.new(name)
    bpy.context.window.scene = scene
    scenes.append(scene)
    parts.clear()


def finish():
    scene = bpy.context.scene
    for (group, paint), bm in parts.items():
        mesh = bpy.data.meshes.new(group)
        bm.to_mesh(mesh)
        bm.free()
        mesh.materials.append(materials[paint])
        scene.collection.objects.link(bpy.data.objects.new(group + " " + paint, mesh))
    bpy.context.view_layer.update()
    bpy.ops.export_scene.gltf(filepath=str(OUT / (scene.name + ".glb")), export_format='GLB',
                              use_active_scene=True, export_yup=True, export_apply=True,
                              export_materials='EXPORT', export_animations=False,
                              export_cameras=False, export_lights=False)


def add(mesh, pos, paint, rot=(0,0,0), bevel=0, smooth=False, group="Form"):
    if bevel:
        bmesh.ops.bevel(mesh, geom=list(mesh.edges), offset=bevel, segments=3,
                        affect='EDGES', clamp_overlap=True)
    rotation = Euler(rot).to_matrix() if isinstance(rot, tuple) else rot
    mesh.transform(Matrix.Translation(pos) @ rotation.to_4x4())
    target = parts.setdefault((group, paint), bmesh.new())
    verts = {v: target.verts.new(v.co) for v in mesh.verts}
    for f in mesh.faces:
        face = target.faces.new([verts[v] for v in f.verts])
        face.smooth = smooth or bool(bevel and len(f.verts) <= 4)
    mesh.free()


def box(p, dims, color, bevel=0, rot=(0,0,0), group="Form"):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bm.transform(Matrix.Diagonal(dims).to_4x4())
    add(bm, p, color, rot, bevel, group=group)


def oval(p, radius, color, rot=(0,0,0), smooth=False, n=14, group="Form"):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=n, v_segments=max(6,n//2), radius=1)
    bm.transform(Matrix.Diagonal(radius).to_4x4())
    add(bm, p, color, rot, smooth=smooth, group=group)


def rod(a, b, r, color, end=None, bevel=0, n=16, group="Form"):
    delta = Vector(b) - Vector(a)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=n,
                          radius1=r, radius2=r if end is None else end, depth=delta.length)
    add(bm, Vector(a)+delta/2, color, delta.to_track_quat('Z','Y').to_matrix(), bevel, group=group)


def tube(points, radius, color, group="Form", steps=10):
    bm = bmesh.new()
    rings = []
    for i, point in enumerate(points):
        direction = Vector(points[min(i+1,len(points)-1)]) - Vector(points[max(0,i-1)])
        normal = direction.normalized()
        axis = normal.orthogonal().normalized() if not rings else (axis-normal*axis.dot(normal)).normalized()
        cross = normal.cross(axis)
        ring = [bm.verts.new(Vector(point) + radius*(axis*cos(tau*k/steps) + cross*sin(tau*k/steps)))
                for k in range(steps)]
        if rings:
            last = rings[-1]
            for k in range(steps):
                bm.faces.new([last[k-1], last[k], ring[k], ring[k-1]])
        rings.append(ring)
    add(bm, (0,0,0), color, smooth=True, group=group)


def loop(p, radius=.125):
    tilt = Euler((-.56,0,.55)).to_matrix()
    tube([Vector(p) + tilt @ Vector((radius*cos(i*tau/32), 0, radius*sin(i*tau/32)))
          for i in range(33)], .044, "Gilt", "Hanger")


def lift_face(pivot, angle):
    rotation = Matrix.Rotation(angle, 3, 'Y')
    for (group, paint), mesh in parts.items():
        if group == "Face":
            for v in mesh.verts:
                v.co = Vector(pivot) + rotation @ (v.co - Vector(pivot))


def paper(p, dims, colors, panels=16):
    # Each folded sheet stores a tear threshold and an ejection angle in UV0.
    # The small bevel on its front edge gives the overlaps a shadow line.
    verts, faces, uv, shades = [], [], [], []
    rows = len(colors)
    for row, color in enumerate(colors):
        for j in range(panels):
            a = tau*(j + .46*(row%2))/panels
            t = (row + random.uniform(.1,1.1))/rows
            tint = random.uniform(.67,1.0)
            start = len(verts)
            for level, flare in [(-.27,.89), (.49,1.018), (1.0,1.18), (1.04,1.10)]:
                for side in [-.54,0,.54]:
                    theta = a + side*tau/panels
                    v = min(.98, max(.002,(row+level+(.055 if not side and level>.5 else 0))/rows))
                    latitude = pi * v
                    ring = (.99 if side else 1.026)*sin(latitude)*flare
                    if level >= 1 and latitude > pi/2:
                        ring += .065
                    verts.append((ring*cos(theta)*.5, ring*sin(theta)*.5, cos(latitude)*.5))
                    uv.append((min(.99,t), j/panels))
                    shade = .11 if level == 1.04 else (.15 if level < 0 else (1 if level == 1 else .81))
                    shade *= .8 if side == -.54 else 1
                    shades.append(tuple(c*tint*shade for c in materials[color].diffuse_color[:3])+(1,))
            for i in [0,1,3,4,6,7]:
                k = start+i
                faces.append((k,k+3,k+4,k+1))
    mesh = bpy.data.meshes.new("Pleated paper")
    mesh.from_pydata(verts, [], faces)
    layer = mesh.uv_layers.new()
    colors_layer = mesh.color_attributes.new(name="Dye", type="FLOAT_COLOR", domain="CORNER")
    for corner in mesh.loops:
        layer.data[corner.index].uv = uv[corner.vertex_index]
        colors_layer.data[corner.index].color = shades[corner.vertex_index]
    material("Paper " + bpy.context.scene.name, "ffffff", .92)
    mat = materials["Paper " + bpy.context.scene.name]
    tint = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    tint.layer_name = "Dye"
    mat.node_tree.links.new(tint.outputs["Color"], mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    mesh.materials.append(mat)
    obj = bpy.data.objects.new("Tissue_" + bpy.context.scene.name, mesh)
    obj.location = p
    obj.scale = dims
    bpy.context.scene.collection.objects.link(obj)


def eye(p, radius, mood):
    center = Vector(p)
    forward = Vector((.61,-.72,.38)).normalized()
    oval(center, (radius*1.1,)*3, "ink", smooth=True, group="Face")
    oval(center+forward*radius*.17, (radius,)*3, "snow", smooth=True, group="Face")
    pupil = center + Vector((.88,-.72,.42))*radius
    oval(pupil, (radius*.42,)*3, "ink", smooth=True, group="Face")
    oval(pupil + Vector((.16,-.18,.29))*radius, (radius*.115,)*3, "snow", smooth=True, group="Face")
    brow = center + Vector((.28,-.26,1.11))*radius
    rod(brow + Vector((-.78,-.24,mood))*radius, brow + Vector((.76,.25,-mood))*radius,
        radius*.225, "ink", bevel=.011, group="Face")


def grin(x, y, z, r):
    oval((x,y,z), (r*.42,r,r*.77), "ink", (0,-.21,-.55), group="Face")
    oval((x+.04,y-.03,z-r*.28), (r*.32,r*.77,r*.49), "tongue", (0,-.2,-.55), group="Face")


begin("Macaw")
paper((-.06,0,.75),(1.06,1.02,1.04),["scarlet","scarlet","flame","lemon","lemon","blue"])
oval((.2,0,1.14),(.45,.41,.43),"scarlet")
for side in (-1,1):
    # Upturned layered flight feathers.
    for i, dye in enumerate(["blue","sky","lemon","flame"]):
        length = .79 - .065*i
        rod((-.08,side*.31,.68),(-.14-.15*i,side*(.43+length),1.13+length*.64-i*.21),
            .114,dye,.172,.021,7,"Wings")
    eye((.43,side*.232,1.29),.139,-.43)
    oval((.06,side*.20,.225),(.16,.091,.085),"hoof")
for i,dye in enumerate(["blue","lemon","scarlet"]):
    box((-.73,i*.14-.14,.5),(.97,.17,.15),dye,.038,(0,-.42+.08*i,.06*i))
grin(.558,-.062,1.055,.192)
rod((.51,-.04,1.214),(.91,-.175,1.153),.184,"cream",.047,.022,9,"Face")
rod((.53,-.05,.94),(.824,-.184,.84),.133,"flame",.032,.021,8,"Face")
lift_face((.28,0,1.15), -.40)
loop((-.159,0,1.60))
finish()

begin("Burro")
paper((-.16,0,.79),(1.49,.93,1.03),["lemon","flame","scarlet","berry","violet","blue"])
for side in [-1,1]:
    for x in [-.59,.28]:
        rod((x,side*.265,.125),(x+.038,side*.23,.65),.125,"violet",.149,.012,8)
        rod((x,side*.265,.028),(x,side*.265,.18),.147,"hoof",.129,.018,8)
rod((.31,0,.76),(.515,0,1.396),.31,"flame",.336,.045,10)
oval((.56,0,1.398),(.448,.415,.444),"lemon")
for side in [-1,1]:
    rot = (-side*.58,-.34,0)
    oval((.382,side*.284,1.915),(.144,.127,.435),"lemon",rot)
    oval((.457,side*.274,1.943),(.095,.093,.328),"tongue",rot)
    eye((.759,side*.247,1.573),.153,-.34)
grin(.916,-.108,1.142,.246)
oval((.978,-.073,1.35),(.307,.368,.212),"cream",(0,.18,-.18),group="Face")
for side in [-1,1]:
    oval((1.218,side*.147-.106,1.392),(.034,.042,.05),"hoof",group="Face")
    box((1.093,side*.064-.116,1.20),(.07,.115,.126),"snow",.018,group="Face")
lift_face((.52,0,1.37), -.34)
tube([(-.79,0,.93),(-1,.02,1.01),(-1.14,0,.91),(-1.24,0,.73)],.049,"lemon")
for i,dye in enumerate(["sky","blue","violet","berry"]):
    rod((-1.23,0,.77),(-1.38,.075*i-.115,.462),.04,dye,.066,.01,7)
loop((-.25,0,1.357))
finish()

begin("Terrapin")
paper((-.1,0,.60),(1.79,1.53,1.20),["lemon","lemon","lime","sea","teal","leaf"],18)
for side in [-1,1]:
    for x in [-.55,.41]:
        rod((x,side*.55,.042),(x-.035,side*.36,.44),.171,"leaf",.144,.018,8)
oval((.864,0,.623),(.394,.411,.375),"lime")
for side in [-1,1]:
    eye((1.076,side*.238,.776),.141,.28)
tube([(1.184,-.238,.525),(1.244,-.138,.586),(1.266,0,.595),(1.242,.128,.56)],.022,"ink","Face")
lift_face((.86,0,.62), -.32)
loop((-.23,0,1.297))
finish()

begin("Bonbon")
box((0,0,.48),(1.06,1.06,.94),"Jade",.12)
box((0,0,.941),(1.15,1.15,.223),"sea",.072)
for angle in [0,pi/2]:
    box((0,0,.551),(1.16,.197,1.042),"Ribbon",.038,(0,0,angle))
for side in [-1,1]:
    tube([(side*(.18+.205*cos(tau*i/24)),0,1.208+.115*sin(tau*i/24)+.063*cos(tau*i/24))
          for i in range(25)],.067,"Lacquer")
oval((0,-.032,1.136),(.14,.14,.135),"Gilt",smooth=True)
finish()

begin("Slugger")
rod((0,0,-.1),(0,0,.088),.172,"Maple",.175,.042,32)
rod((0,0,.068),(0,0,.789),.117,"teal",.132,.015,24)
for i in range(7):
    rod((0,0,.082+i*.098),(0,0,.178+i*.098),.131+i*.002,"Jade",.134+i*.002,.011,24)
rod((0,0,.779),(0,0,1.663),.138,"Maple",.273,.012,32)
rod((0,0,1.638),(0,0,2.326),.273,"Maple",.31,.052,32)
for z in [1.57, 1.816]:
    r = .269 if z < 1.7 else .287
    rod((0,0,z),(0,0,z+.158),r,"Lacquer",r+.011,.009,32)
for i in range(11):
    angle = tau*i/11
    tube([((.15+j*.0133)*cos(angle),(.15+j*.0133)*sin(angle),.82+j*.087) for j in range(9)],
         .005,"Grain",steps=5)
finish()


def sweet(x, y, z, r):
    oval((x,y,z),(r,r,r),"Sweet scarlet",smooth=True,n=16)
    for i in range(5):
        a = i*tau/5 + x
        tube([(x + r*cos(a+1.4*t)*sin(pi*t), y + r*sin(a+1.4*t)*sin(pi*t), z+r*cos(pi*t))
              for t in [j/12 for j in range(13)]],.115*r,"Sweet snow",steps=6)


begin("Globe")
rod((0,0,0),(0,0,.55),1.29,"Deep green",1.39,.11,48)
rod((0,0,.36),(0,0,.68),1.421,"Gilt",1.421,.066,48)
rod((0,0,.49),(0,0,.58),1.434,"Sunlight",n=48)
for z, n, radius in [(.811,10,.917),(1.26,8,.724),(1.685,4,.402),(.893,4,.36),(1.331,1,0)]:
    for i in range(n):
        angle = tau*i/n+z*2
        dye = ["lime","berry","lemon","scarlet","violet","blue","flame"][i%7]
        oval((radius*cos(angle),radius*sin(angle),z),(.319,.321,.313),"Sweet "+dye,smooth=True,n=18)
oval((0,0,.66),(1.366,1.366,1.53),"Float glass",smooth=True,n=48)
for x,y,z in [(-.75,-.71,1.684),(.559,-1.1,1.32)]:
    oval((x,y,z),(.085,.048,.22),"Glint",(.55,-.24,.3),smooth=True)
for a,b in [(.36,.98),(1.12,2.36),(2.43,2.93)]:
    tube([(1.36*cos(t), -.78*sin(t), .66+1.24*sin(t))
          for t in [a+(b-a)*k/28 for k in range(29)]],.023,"Glint")
finish()

begin("PeppermintBin")
box((0,0,.487),(2.73,2.126,.92),"Jade",.222)
for side in [-1,1]:
    box((0,side*.942,1.04),(2.707,.252,.60),"Porcelain",.11)
    box((side*1.23,0,1.04),(.26,1.95,.60),"Porcelain",.104)
for i in range(4):
    for j in range(3):
        sweet((i-1.5)*.527,(j-1)*.512,1.18+random.uniform(-.08,.06),.26)
for i in range(3):
    sweet((i-1)*.55,.05,1.53,.266)
finish()

begin("CandyPipe")
rod((-2.4,0,0),(2.4,0,0),.33,"Float glass",n=36)
for i in range(11):
    sweet((i-5)*.41,.045*sin(i),.045*cos(i),.201)
for side in [-1,1]:
    x = side*2.27
    rod((x-.118,0,0),(x+.118,0,0),.442,"Gilt",bevel=.045,n=32)
    rod((x-.045,0,0),(x+.045,0,0),.454,"Sunlight",n=32)
for y,z in [(.092,.32),(-.315,-.102)]:
    tube([(-2.2,y,z),(2.2,y,z)],.017,"Glint")
finish()

begin("Elbow")
tube([(-.95,0,0),(-.61,0,0)] + [(-.6+.6*sin(i*pi/24),0,.6*(cos(i*pi/24)-1))
     for i in range(13)] + [(0,0,-1.34)], .321,"Float glass",steps=32)
rod((0,0,-1.253),(0,0,-.947),.418,"Gilt",bevel=.05,n=32)
rod((-.95,0,0),(-.75,0,0),.416,"Gilt",bevel=.042,n=32)
for i in [0,1,2]:
    sweet(-.72+i*.34,0,-.071*i*i,.19)
finish()

begin("CandyPress")
box((0,0,.764),(2.31,1.75,1.52),"Deep green",.24)
box((0,-.09,.913),(2.19,1.711,1.474),"Jade",.225)
box((0,-.437,1.637),(1.44,.571,.102),"Deep green",.05)
for i in range(-1,2):
    box((i*.411,-.437,1.696),(.218,.384,.071),"Sunlight",.035)
    rod((i*.652,-.941,.89),(i*.652,-1.05,.89),.177,"Gilt",bevel=.021,n=24)
    oval((i*.652,-1.054,.89),(.132,.072,.132),"Lacquer" if i==0 else "Sunlight",smooth=True)
finish()

# One rail sleeve. Local X runs with belt travel. The level places it on
# both sides, rotated about Y into Godot's +Z axis.
begin("MintRail")
box((0,0,0),(14.015,.51,.447),"Jade",.097)
box((0,0,.201),(14.01,.452,.083),"Rim",.036)
box((0,0,.226),(14.01,.423,.066),"Jade",.028)
for i in range(-5,6):
    for dx in [-.075,.075]:
        for sign in [-1,1]:
            box((i*1.284+dx,sign*.076,.263),(.091,.204,.015),"cream",.006,(0,0,sign*.56))
finish()

begin("RollerBank")
box((0,0,-.166),(14,.56,.33),"ink",.06)
for i in range(-7,8):
    x = i*.927
    rod((x,-.23,-.079),(x,.23,-.079),.18,"Nickel",bevel=.029,n=32)
finish()

# Keep every source asset in its own Blender scene, with original pivot at zero.
bpy.context.window.scene = scenes[0]
bpy.data.scenes.remove(original)
for scene in scenes:
    scene.use_fake_user = True
bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "CandyWorks.blend"))

