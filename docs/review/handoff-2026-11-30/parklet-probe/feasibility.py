"""Reopen exact baseline, test all observed low-band vertices, render one feasible witness if any."""
import bpy,json,sys
from pathlib import Path
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view
out=Path(sys.argv[sys.argv.index('--')+1])
bpy.ops.wm.open_mainfile(filepath=str(out/'before.blend'))
s=bpy.context.scene;c=s.camera
report=json.loads((out/'report.json').read_text())
points=[o.matrix_world@v.co for o in bpy.data.objects if o.type=='MESH' for v in o.data.vertices]
def project(p):return world_to_camera_view(s,c,p)
ps=[project(p) for p in points]
lo=[min(p[i] for p in ps) for i in range(2)]; hi=[max(p[i] for p in ps) for i in range(2)]
w,h=s.render.resolution_x,s.render.resolution_y
# Translating every projection by target minus root projection fits iff root lies in these intervals.
target=[.5,.125];guard=[4/w,4/h]
interval=[[target[i]+hi[i]-(1-guard[i]),target[i]+lo[i]-guard[i]] for i in range(2)]
zmin=min(p.z for p in points);height=max(p.z for p in points)-zmin
low=[(p,q) for p,q in zip(points,ps) if p.z<=zmin+.01*height]
feasible=[(p,q) for p,q in low if all(interval[i][0]<=q[i]<=interval[i][1] for i in range(2))]
r={'reopened_baseline':True,'all_vertex_count':len(points),'low_band_vertex_count':len(low),'feasible_root_projection_intervals':interval,'feasible_observed_low_vertices':len(feasible),'interpretation':'Feasible observed vertices demonstrate framing only. They do not establish the intended placement root. No hidden ground vertices are invented.'}
if feasible:
    p,q=min(feasible,key=lambda pair:abs(pair[1].x-.5))
    r['candidate_root_world']=list(p);r['candidate_root_before']=list(q)
    old=c.location.copy();oldscale=c.data.ortho_scale
    local=c.matrix_world.inverted()@p;rot=c.matrix_world.to_3x3()
    c.location+=(rot@Vector((1,0,0)))*local.x+(rot@Vector((0,1,0)))*(local.y+.375*oldscale/max(1,w/h))
    bpy.context.view_layer.update()
    pp=[project(p) for p in points]
    r.update({'candidate_root_after':list(project(p)),'scale_unchanged':oldscale==c.data.ortho_scale,'camera_translation':list(c.location-old),'projected_bounds':{'min':[min(p[i] for p in pp) for i in range(2)],'max':[max(p[i] for p in pp) for i in range(2)]},'four_pixel_guard_pass':all(4/w<=p.x<=1-4/w and 4/h<=p.y<=1-4/h for p in pp)})
    s.render.filepath=str(out/'feasible_observed_vertex_hypothesis.png')
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'feasible_observed_vertex_hypothesis.blend'))
    bpy.ops.render.render(write_still=True)
(out/'feasibility.json').write_text(json.dumps(r,indent=2)+'\n')
print(json.dumps(r,indent=2))
