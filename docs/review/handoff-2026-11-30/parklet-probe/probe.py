"""Scratch-only geometry and scale-preserving registration probe.
Run: blender --background --factory-startup --python probe.py -- /absolute/runtime/repo /absolute/output
"""
import bpy, sys, json, hashlib, importlib.util, time
from pathlib import Path
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view
args=sys.argv[sys.argv.index('--')+1:]
repo,out=map(Path,args)
out.mkdir(parents=True,exist_ok=True)
source=repo/'art/environment/render_all_props.py'
glb=repo/'art/environment/sources/meshy_env_prop_parklet.glb'
spec=importlib.util.spec_from_file_location('exact_renderer',source)
r=importlib.util.module_from_spec(spec); spec.loader.exec_module(r)
name,w,h,az,el=next(row for row in r.MESHY_PROPS if row[0]=='env_prop_parklet')
r.reset_scene(w,h)
bpy.ops.import_scene.gltf(filepath=str(glb))
meshes=[o for o in bpy.data.objects if o.type=='MESH']
for o in meshes:r.apply_painterly_d124(o)
r.fit_ortho_camera(meshes,w,h,az,el,pad=1.18)
scene=bpy.context.scene; cam=scene.camera
points=[o.matrix_world@v.co for o in meshes for v in o.data.vertices]
def bounds(ps):return {'min':[min(p[i] for p in ps) for i in range(3)],'max':[max(p[i] for p in ps) for i in range(3)]}
def proj(p):return list(world_to_camera_view(scene,cam,p))
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def measure():
    pp=[Vector(proj(p)) for p in points]
    b=bounds(pp)
    return {'projected_bounds':b,'four_pixel_guard_pass':all(4/w<=p.x<=1-4/w and 4/h<=p.y<=1-4/h for p in pp),'outside_frame_vertices':sum(not(0<=p.x<=1 and 0<=p.y<=1) for p in pp),'camera_location':list(cam.location),'ortho_scale':cam.data.ortho_scale,'origin_projection':proj(Vector((0,0,0)))}
def save(label):
    scene.render.filepath=str(out/(label+'.png'))
    bpy.ops.wm.save_as_mainfile(filepath=str(out/(label+'.blend')))
    bpy.ops.render.render(write_still=True)
base_location=cam.location.copy(); base_scale=cam.data.ortho_scale
world=bounds(points); zmin=world['min'][2]; height=world['max'][2]-zmin
report={'source':str(glb),'source_sha256':digest(glb),'renderer':str(source),'renderer_sha256':digest(source),'dimensions':[w,h],'angles':[az,el],'world_bounds':world,'mesh_objects':[],'support_bands':[],'baseline':measure(),'candidates':[],'warning':'GLB has no authored semantic ground root. Low-vertex bands are observed geometry, not evidence of an invisible ground plane or chosen placement semantics.'}
for o in meshes:
    ps=[o.matrix_world@v.co for v in o.data.vertices]
    report['mesh_objects'].append({'name':o.name,'vertex_count':len(ps),'polygon_count':len(o.data.polygons),'matrix_world':[list(row) for row in o.matrix_world],'object_origin':list(o.matrix_world.translation),'world_bounds':bounds(ps),'materials':[m.name if m else None for m in o.data.materials]})
for fraction in [0.001,0.005,0.01,0.02,0.05,0.10]:
    ps=[p for p in points if p.z<=zmin+height*fraction]
    report['support_bands'].append({'height_fraction':fraction,'vertex_count':len(ps),'bounds':bounds(ps),'centroid':[sum(p[i] for p in ps)/len(ps) for i in range(3)]})
save('before')
# The bottom-1% observed-geometry bbox center is a hypothesis, not an authored contact.
band=report['support_bands'][2]['bounds']
root=Vector(((band['min'][0]+band['max'][0])/2,(band['min'][1]+band['max'][1])/2,zmin))
# Also probe the actual lowest source vertex: no invented hidden vertices.
lowest=min(points,key=lambda p:p.z)
for label,p in [('origin_hypothesis',Vector((0,0,0))),('bottom_band_center_hypothesis',root),('actual_lowest_vertex',lowest)]:
    cam.location=base_location.copy(); bpy.context.view_layer.update()
    before=proj(p)
    local=cam.matrix_world.inverted()@p
    rot=cam.matrix_world.to_3x3(); right=rot@Vector((1,0,0)); up=rot@Vector((0,1,0))
    cam.location+=right*local.x+up*(local.y+0.375*base_scale/max(1,w/h))
    bpy.context.view_layer.update()
    m=measure(); m.update({'label':label,'root_world':list(p),'root_before':before,'root_after':proj(p),'translation':list(cam.location-base_location),'scale_unchanged':cam.data.ortho_scale==base_scale})
    report['candidates'].append(m)
    save(label)
    (out/'report.json').write_text(json.dumps(report,indent=2)+'\n')
(out/'report.json').write_text(json.dumps(report,indent=2)+'\n')
print('PROBE_REPORT',out/'report.json')
