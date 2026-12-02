shader_type spatial;
uniform vec4 stone_color : source_color = vec4(0.12,0.16,0.21,1.0);
varying vec3 world_position;
void vertex(){world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
 vec2 tile=world_position.xz/3.5;
 vec2 edge=min(fract(tile),1.0-fract(tile));
 float seam=1.0-smoothstep(0.012,0.024,min(edge.x,edge.y));
 float grain=fract(sin(dot(floor(tile),vec2(12.9898,78.233)))*43758.5453);
 ALBEDO=mix(stone_color.rgb*(0.94+grain*0.12),stone_color.rgb*0.56,seam);
 ROUGHNESS=0.87;
}
