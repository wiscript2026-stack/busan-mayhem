extends Node3D

const SIZE := Vector2(5600,4300)
const HALF := SIZE*.5
const NX := 561
const NZ := 431
static var grid: PackedFloat32Array
var cover: Image
var tex: ImageTexture

static func height(x: float,z: float) -> float:
	var a := clampf((x+HALF.x)*.1,0.,NX-1.001)
	var b := clampf((z+HALF.y)*.1,0.,NZ-1.001)
	var k := int(b)*NX+int(a)
	return lerpf(lerpf(grid[k],grid[k+1],a-int(a)),lerpf(grid[k+NX],grid[k+NX+1],a-int(a)),b-int(b))

func setup(grain: Texture2D) -> void:
	grid=FileAccess.get_file_as_bytes("res://map/elevation.bin").to_float32_array()
	cover=Image.new()
	var err := cover.load_png_from_buffer(FileAccess.get_file_as_bytes("res://map/surface.bin"))
	if err!=OK: push_error("Missing ground mask")
	cover.generate_mipmaps()
	tex=ImageTexture.create_from_image(cover)
	var geo := ShaderMaterial.new()
	geo.shader=preload("res://materials/terrain.gdshader")
	geo.set_shader_parameter("cover",tex)
	geo.set_shader_parameter("paving",preload("res://art/concrete_wall_007_diff.jpg"))
	geo.set_shader_parameter("tarmac",preload("res://art/asphalt_02_diff.jpg"))
	geo.set_shader_parameter("sand",preload("res://art/sand_01_diff.jpg"))
	geo.set_shader_parameter("bumps",preload("res://art/asphalt_02_nor_gl.jpg"))
	geo.set_shader_parameter("dunes",preload("res://art/sand_01_nor_gl.jpg"))
	geo.set_shader_parameter("stone",preload("res://art/concrete_wall_007_nor_gl.jpg"))
	geo.set_shader_parameter("grain",grain)
	var remote := FileAccess.get_file_as_bytes("res://map/hills.bin").to_float32_array()
	_surface(remote,221,181,60,geo,true)
	_surface(grid,NX,NZ,10,geo,false)
	var shape := HeightMapShape3D.new()
	shape.map_width=NX
	shape.map_depth=NZ
	var h := grid.duplicate()
	for k in h.size():h[k]*=.1
	shape.map_data=h
	var ground := StaticBody3D.new()
	var hit := CollisionShape3D.new()
	hit.shape=shape
	hit.scale=Vector3.ONE*10.
	ground.add_child(hit)
	add_child(ground)

func _surface(elev: PackedFloat32Array,nx: int,nz: int,gap: int,mat: ShaderMaterial,outer: bool) -> void:
	var pts := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	pts.resize(nx*nz)
	normals.resize(nx*nz)
	indices.resize((nx-1)*(nz-1)*6)
	var j := 0
	for z in nz:
		for x in nx:
			var i := z*nx+x
			var p := Vector3((x-(nx-1)*.5)*gap,elev[i],(z-(nz-1)*.5)*gap)
			if outer and p.y<1.: p.y=-6.
			pts[i]=p
			normals[i]=Vector3(elev[maxi(0,i-1)]-elev[mini(i+1,elev.size()-1)],2.*gap,elev[maxi(0,i-nx)]-elev[mini(i+nx,elev.size()-1)]).normalized()
			if x==0 or z==0:continue
			if outer and absf(p.x-gap*.5)<HALF.x-32 and absf(p.z-gap*.5)<HALF.y-32: continue
			indices[j]=i-nx-1
			indices[j+1]=i-nx
			indices[j+2]=i
			indices[j+3]=i-nx-1
			indices[j+4]=i
			indices[j+5]=i-1
			j+=6
	indices.resize(j)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=pts
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var surface := MeshInstance3D.new()
	surface.mesh=mesh
	surface.material_override=mat
	surface.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)
