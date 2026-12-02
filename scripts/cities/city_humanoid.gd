class_name CityHumanoid
extends Node3D
## Original suited explorers; helmet visors instead of animal faces.
var suit := Color(.25,.52,.63)
var limbs: Array[Node3D]=[]
var clock:=0.0
var walking:=false
func _ready() -> void:
 CityWorld.box(self,Vector3(0,1.1,0),Vector3(.65,.85,.4),suit)
 var helmet:=SphereMesh.new();helmet.radius=.38;helmet.height=.76
 var head:=MeshInstance3D.new();head.mesh=helmet;head.position=Vector3(0,1.86,0);head.material_override=CartoonStyle.material(Color(.75,.81,.83));add_child(head)
 CityWorld.box(self,Vector3(0,1.87,-.31),Vector3(.54,.25,.16),Color(.035,.09,.14),true)
 CityWorld.box(self,Vector3(.19,1.24,-.24),Vector3(.12,.17,.05),Color(.65,.9,1),true)
 CityWorld.box(self,Vector3(0,1.18,.3),Vector3(.52,.55,.24),Color(.13,.18,.24))
 for side in [-1,1]:
  for upper in [true,false]:
   var pivot:=Node3D.new();pivot.position=Vector3(side*(.47 if upper else .2),1.5 if upper else .72,0);add_child(pivot);limbs.append(pivot)
   CityWorld.box(pivot,Vector3(0,-.35,0),Vector3(.19,.68,.23),suit if upper else Color(.14,.2,.26))
   if not upper:CityWorld.box(pivot,Vector3(0,-.7,-.08),Vector3(.26,.16,.4),Color(.09,.12,.17))
func _process(delta: float) -> void:
 clock+=delta*(8 if walking else 1.5)
 for i in range(limbs.size()):limbs[i].rotation.x=sin(clock+(PI if i in [1,2] else 0))*(.45 if walking else .025)
