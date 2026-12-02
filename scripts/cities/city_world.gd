class_name CityWorld
extends Node3D
const PAD := Vector3(0,0,77)
const SPOTS := [Vector3(-14,0,27),Vector3(14,0,27),Vector3(-30,0,24),Vector3(30,0,24),Vector3(-15,0,9),Vector3(15,0,9),Vector3(-34,0,7),Vector3(34,0,7),Vector3(-20,0,-12),Vector3(20,0,-12),Vector3(-35,0,-17),Vector3(35,0,-17),Vector3(-12,0,-34),Vector3(12,0,-34),Vector3(-31,0,-37),Vector3(31,0,-37),Vector3(-7,0,-51),Vector3(7,0,-51)]
var planet:=0
var visit_seed:=1
var landing_stats: ShipStats
var ground: Color
var accent: Color
var hovercraft: Array[Node3D]=[]
var city_clock:=0.0
var sculpture: Node3D
var vendor_names: Array[String]=[]
const PAVING=preload("res://resources/shaders/city_paving.gdshader")

static func box(parent: Node3D,at: Vector3,size: Vector3,color: Color,glow: bool=false,solid: bool=false) -> MeshInstance3D:
 var visual:=MeshInstance3D.new();var mesh:=BoxMesh.new();mesh.size=size;visual.mesh=mesh;visual.position=at
 var material:=StandardMaterial3D.new();material.albedo_color=color;material.roughness=.8
 if glow:material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 visual.material_override=material;parent.add_child(visual)
 if solid:
  var body:=StaticBody3D.new();body.position=at;body.collision_layer=1;body.collision_mask=2
  var shape:=BoxShape3D.new();shape.size=size;var collision:=CollisionShape3D.new();collision.shape=shape;body.add_child(collision);parent.add_child(body)
 return visual

static func sign_text(parent: Node3D,value: String,at: Vector3,tint: Color,size: int=32) -> Label3D:
 var sign:=Label3D.new();sign.text=value;sign.position=at;sign.font_size=size;sign.pixel_size=.018;sign.modulate=tint;sign.billboard=BaseMaterial3D.BILLBOARD_ENABLED
 parent.add_child(sign);return sign

static func paving(node: MeshInstance3D,tint: Color) -> void:
 var material:=ShaderMaterial.new();material.shader=PAVING;material.set_shader_parameter("stone_color",tint);node.material_override=material

static func cylinder(parent: Node3D,at: Vector3,radius: float,height: float,tint: Color,solid: bool=false) -> MeshInstance3D:
 var node:=MeshInstance3D.new();var mesh:=CylinderMesh.new();mesh.top_radius=radius*.97;mesh.bottom_radius=radius;mesh.height=height;mesh.radial_segments=32;node.mesh=mesh;node.position=at;node.material_override=CartoonStyle.material(tint);parent.add_child(node)
 if solid:
  var body:=StaticBody3D.new();body.position=at;body.collision_layer=1;body.collision_mask=2;var shape:=CylinderShape3D.new();shape.radius=radius;shape.height=height;var collision:=CollisionShape3D.new();collision.shape=shape;body.add_child(collision);parent.add_child(body)
 return node

func _ready() -> void:
 var theme_data: Dictionary=CityPeople.data().planets[planet]
 ground=Color(str(theme_data.ground));accent=Color(str(theme_data.accent))
 var env:=WorldEnvironment.new();var atmosphere:=Environment.new()
 atmosphere.background_mode=Environment.BG_SKY;atmosphere.background_color=Color(str(theme_data.color)).darkened(.86)
 var sky:=Sky.new();sky.radiance_size=Sky.RADIANCE_SIZE_64;var sky_material:=ProceduralSkyMaterial.new();sky_material.sky_top_color=Color(str(theme_data.color)).darkened(.65);sky_material.sky_horizon_color=Color(str(theme_data.color)).lightened(.18);sky_material.ground_horizon_color=sky_material.sky_horizon_color.darkened(.1);sky_material.ground_bottom_color=ground;sky.sky_material=sky_material;atmosphere.sky=sky
 atmosphere.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;atmosphere.ambient_light_color=Color(.6,.72,.9);atmosphere.ambient_light_energy=.75
 atmosphere.tonemap_mode=Environment.TONE_MAPPER_FILMIC;atmosphere.fog_enabled=true;atmosphere.fog_light_color=atmosphere.background_color.lightened(.15);atmosphere.fog_density=.0025
 env.environment=atmosphere;add_child(env)
 var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-42,-28,0);sun.light_color=Color(1,.87,.73);sun.light_energy=1.6;sun.shadow_enabled=true;add_child(sun)
 paving(box(self,Vector3(0,-.4,0),Vector3(340,.8,340),ground,false,true),ground)
 for x in [-53,53]:
  box(self,Vector3(x,.015,0),Vector3(16,.04,300),ground.lightened(.045))
  for side in [-1,1]:box(self,Vector3(x+side*7.8,.04,0),Vector3(.12,.08,300),accent,true)
 for z in [-65,50]:box(self,Vector3(0,.02,z),Vector3(300,.04,14),ground.lightened(.06))
 paving(box(self,Vector3(0,.03,-7),Vector3(84,.07,105),ground.lightened(.1)),ground.lightened(.1))
 for side in [-1,1]:
  box(self,Vector3(side*43,.04,-7),Vector3(.16,.08,105),accent,true)
  for i in range(9):box(self,Vector3(side*43,.05,-48+i*11),Vector3(1.2,.1,.25),accent,true)
 var rng:=RandomNumberGenerator.new();rng.seed=visit_seed
 var window_transforms: Array[Transform3D]=[]
 var window_colors: Array[Color]=[]
 for x in [-118,-86,86,118]:
  for z in [-118,-83,-31,12,87,122]:
   var height:=rng.randf_range(16,48)
   var tint:=Color(str(theme_data.color)).darkened(rng.randf_range(.25,.6))
   box(self,Vector3(x,height*.5,z),Vector3(23,height,25),tint,false,true)
   box(self,Vector3(x,height+.6,z),Vector3(25,1.2,27),ground.lightened(.14))
   box(self,Vector3(x,height+2,z),Vector3(8,3,10),tint.darkened(.15))
   for floor_index in range(2,int(height/3)):
    for window in range(4):
     var shade:=accent if rng.randf()>.2 else accent.darkened(.8)
     for facing in [-1,1]:
      window_transforms.append(Transform3D(Basis.IDENTITY.scaled(Vector3(2.6,1.15,.08)),Vector3(x-8+window*5,3*floor_index,z+facing*12.6)))
      window_colors.append(shade)
 var windows:=MultiMeshInstance3D.new();windows.name="BatchedCityWindows"
 var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_colors=true;mm.mesh=BoxMesh.new();(mm.mesh as BoxMesh).size=Vector3.ONE;mm.instance_count=window_transforms.size()
 for i in range(window_transforms.size()):mm.set_instance_transform(i,window_transforms[i]);mm.set_instance_color(i,window_colors[i])
 var glass:=StandardMaterial3D.new();glass.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;glass.vertex_color_use_as_albedo=true;glass.albedo_color=Color.WHITE
 windows.multimesh=mm;windows.material_override=glass;add_child(windows)
 for i in range(4):
  var at:=Vector3((-1 if i%2==0 else 1)*28,0,-15-(i/2)*25)
  box(self,at+Vector3(0,2.8,0),Vector3(8,.3,5),accent.darkened(.3))
  for side in [-1,1]:box(self,at+Vector3(side*3.6,1.3,0),Vector3(.18,2.6,.18),ground.lightened(.25))
  box(self,at+Vector3(0,.8,.7),Vector3(7.5,1.5,2),ground.lightened(.08),false,true)
  var storefront: String=vendor_names[i] if i<vendor_names.size() else ["PARTS & REPAIR","PILOT EXCHANGE","MARKET ARCADE","CONTRACT DESK"][i]
  var sign:=sign_text(self,str(storefront).to_upper()+"\nPARTS EXCHANGE",at+Vector3(0,4.3,0),accent,24);sign.pixel_size=.024
  box(self,at+Vector3(0,2.7,2.1),Vector3(8,.5,.2),accent,true)
  for slot in range(4):box(self,at+Vector3(-2.7+slot*1.8,1.65,.55),Vector3(.8,.4,.6),Color(.17,.3,.39).lerp(accent,.25+slot*.13))
 for x in [-40,40]:
  for z in [-50,-5,35]:
   box(self,Vector3(x,.8,z),Vector3(2,1.6,2),ground.lightened(.16),false,true)
   box(self,Vector3(x,4,z),Vector3(.15,5,.15),accent.darkened(.4))
   box(self,Vector3(x,6.7,z),Vector3(2,.18,1),accent,true)
 box(self,PAD+Vector3(0,.09,0),Vector3(44,.18,35),ground.lightened(.08))
 for side in [-1,1]:
  box(self,PAD+Vector3(side*21,.2,0),Vector3(.3,.15,35),accent,true)
  box(self,PAD+Vector3(0,.2,side*17),Vector3(44,.15,.3),accent,true)
 var ship:=Node3D.new();ship.position=PAD+Vector3(0,2,0);ship.scale=Vector3.ONE*.8;add_child(ship)
 SpaceModelFactory.ship(ship,landing_stats if landing_stats!=null else CollectionCatalog.SHIP_TYPES.interceptor,0)
 sign_text(self,"YOUR LANDING SHIP\nE · RETURN TO ORBIT",PAD+Vector3(0,12,0),accent,36)
 var capital:=sign_text(self,str(theme_data.name).to_upper(),Vector3(0,16,-63),accent,54);capital.pixel_size=.045
 sign_text(self,"RECRUITMENT  ·  PARTS  ·  TRANSIT",Vector3(0,12,-63),accent,22)
 for side in [-1,1]:
  box(self,Vector3(side*34,6,-65),Vector3(2,12,3),ground.lightened(.15),false,true)
  box(self,Vector3(0,12,-65),Vector3(70,2,3),ground.lightened(.16))
  box(self,Vector3(0,12,-66.6),Vector3(65,.2,.15),accent,true)
 if planet==1:
  for side in [-1,1]:
   for z in [-52,-3,35]:
    var tree:=Node3D.new();tree.position=Vector3(side*41,1.7,z);add_child(tree)
    SpaceModelFactory.ball(tree,Vector3(0,1.8,0),Vector3(2.4,4.3,2.4),Color(.18,.65,.48))
 if planet==2:
  for x in [-70,70]:
   var obelisk:=box(self,Vector3(x,29,-105),Vector3(7,24,7),Color(.12,.08,.24));obelisk.rotation_degrees=Vector3(0,45,12)
   box(self,Vector3(x,29,-109),Vector3(.4,20,.4),accent,true)
 # A chart monument anchors the plaza and makes its scale readable on foot.
 var monument:=Vector3(0,0,-15)
 cylinder(self,monument+Vector3(0,.25,0),6,.5,ground.lightened(.16),true)
 cylinder(self,monument+Vector3(0,.65,0),5.2,.3,ground.lightened(.22),true)
 cylinder(self,monument+Vector3(0,1.05,0),4.65,.5,accent.darkened(.65),true)
 cylinder(self,monument+Vector3(0,2.6,0),.5,3.0,ground.lightened(.25))
 sculpture=Node3D.new();sculpture.position=monument+Vector3(0,5.0,0);sculpture.scale=Vector3.ONE*.22;add_child(sculpture)
 SpaceModelFactory.ship(sculpture,CollectionCatalog.SHIP_TYPES.skirmisher,0)
 var orbit:=TorusMesh.new();orbit.inner_radius=2.8;orbit.outer_radius=2.9
 var ring:=MeshInstance3D.new();ring.mesh=orbit;ring.position=monument+Vector3(0,5,0);ring.rotation_degrees=Vector3(24,0,12);ring.material_override=CartoonStyle.material(accent,true);add_child(ring)
 sign_text(self,"CHARTER PLAZA",monument+Vector3(0,1.3,6.5),accent,22)
 for side in [-1,1]:
  for z in [-38,0,26]:
   var at:=Vector3(side*39,0,z)
   box(self,at+Vector3(0,.55,0),Vector3(1.1,.25,4),accent.darkened(.65),false,true)
   box(self,at+Vector3(side*.5,1.0,0),Vector3(.18,.75,4),ground.lightened(.3))
 for i in range(5):
  var craft:=Node3D.new();craft.position=Vector3(-140+i*55,17+i*3,-80-float(i%2)*45);craft.set_meta("lane",i);add_child(craft);hovercraft.append(craft)
  box(craft,Vector3.ZERO,Vector3(4,.75,7),ground.lightened(.26))
  box(craft,Vector3(0,.65,-.8),Vector3(2.6,.8,3),accent.darkened(.5))
  for side in [-1,1]:box(craft,Vector3(side*1.8,-.3,2.8),Vector3(.35,.25,.6),accent,true)
 SpaceEnvironmentArt.planet(self,Vector3(-370,320,-1100),190,Color(str(theme_data.color)).lightened(.15),float(planet+4),planet==2)
 # Guard rails give the pedestrian district a clear, walkable boundary.
 for side in [-1,1]:
  box(self,Vector3(side*158,1.5,0),Vector3(2,3,318),ground,false,true)
  box(self,Vector3(0,1.5,side*158),Vector3(318,3,2),ground,false,true)

func _process(delta: float) -> void:
 city_clock+=delta
 if is_instance_valid(sculpture):sculpture.rotation.y=city_clock*.12;sculpture.position.y=5+sin(city_clock)*.12
 for craft in hovercraft:
  var lane:=int(craft.get_meta("lane"));craft.position.x=wrapf(city_clock*(12+lane*2)+lane*55,-180,180)
