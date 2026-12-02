class_name CityWalker
extends CharacterBody3D
var sensitivity:=.0025
var inverted:=false
var camera: Camera3D
var visual: CityHumanoid
var yaw:=0.0
var pitch:=.05
var input_provider: Callable
func _ready() -> void:
 collision_layer=2;collision_mask=1
 var shape:=CapsuleShape3D.new();shape.radius=.38;shape.height=1.9
 var collision:=CollisionShape3D.new();collision.shape=shape;collision.position.y=.95;add_child(collision)
 visual=CityHumanoid.new();add_child(visual)
 camera=Camera3D.new();camera.top_level=true;camera.fov=63;camera.far=2500;add_child(camera);camera.current=true
 update_camera(1)
func _unhandled_input(event: InputEvent) -> void:
 if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and event is InputEventMouseMotion:
  yaw-=event.relative.x*sensitivity;pitch=clampf(pitch+event.relative.y*sensitivity*(-1 if inverted else 1),-.65,.8)
func _physics_process(delta: float) -> void:
 var controls: Dictionary=input_provider.call() if input_provider.is_valid() else {}
 var active:=Input.mouse_mode==Input.MOUSE_MODE_CAPTURED or input_provider.is_valid()
 var movement: Vector2=controls.get("move",Input.get_vector("strafe_left","strafe_right","forward","reverse") if active else Vector2.ZERO)
 var direction:=Basis(Vector3.UP,yaw)*Vector3(movement.x,0,movement.y)
 var speed:=11.0 if controls.get("sprint",Input.is_action_pressed("boost") and active) else 6.5
 velocity.x=move_toward(velocity.x,direction.x*speed,28*delta);velocity.z=move_toward(velocity.z,direction.z*speed,28*delta)
 velocity.y-=22*delta
 if is_on_floor() and bool(controls.get("jump",active and Input.is_action_just_pressed("up"))):velocity.y=7
 move_and_slide()
 visual.walking=movement.length()>.15
 if movement.length()>.15:visual.rotation.y=lerp_angle(visual.rotation.y,atan2(-direction.x,-direction.z),delta*12)
 if active:
  var stick:=FlightPreferences.look();yaw-=stick.x*delta*1.7;pitch=clampf(pitch+stick.y*delta*1.5*(-1 if inverted else 1),-.65,.8)
 update_camera(delta)
func update_camera(delta: float) -> void:
 var origin:=global_position+Vector3.UP*1.6
 var desired:=origin+Basis(Vector3.UP,yaw)*Vector3(0,2.4+pitch*5,6.8)
 var ray:=PhysicsRayQueryParameters3D.create(origin,desired,1)
 var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
 if not hit.is_empty():desired=hit.position+hit.normal*.25
 camera.global_position=camera.global_position.lerp(desired,minf(1,delta*14))
 camera.look_at(origin+Basis(Vector3.UP,yaw)*Vector3(0,-pitch*2,-5),Vector3.UP)
