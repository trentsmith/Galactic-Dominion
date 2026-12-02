class_name CityCitizen
extends Node3D
var person: Dictionary
var tint:=Color(.4,.6,.8)
var visual: CityHumanoid
var label: Label3D
var base:=Vector3.ZERO
var clock:=0.0
var engaged:=false
var departed:=false
func _ready() -> void:
 base=position;clock=float(int(person.get("spot",0)))*1.7
 visual=CityHumanoid.new();visual.suit=tint;add_child(visual)
 label=CityWorld.sign_text(self,str(person.name)+"\n"+{"recruit":"PILOT · ENLIST","vendor":"PARTS VENDOR","resident":"RESIDENT"}.get(str(person.kind),"CITIZEN"),Vector3(0,2.9,0),tint.lightened(.4),21)
 label.pixel_size=.009
 label.visibility_range_end=35
func _process(delta: float) -> void:
 if engaged or departed:visual.walking=false;return
 clock+=delta
 if str(person.kind)=="resident":
  var at:=base+Vector3(cos(clock*.2),0,sin(clock*.2))*2.5
  var direction:=position.direction_to(at);position=position.move_toward(at,delta*.8)
  visual.rotation.y=atan2(-direction.x,-direction.z);visual.walking=true
func leave() -> void:
 departed=true;label.text=str(person.name)+"\nENLISTED · BOARDING SHIP"
 var tween:=create_tween();tween.tween_property(self,"scale",Vector3.ONE*.01,1.0);tween.tween_callback(hide)
