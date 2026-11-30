import bpy,json,sys
from pathlib import Path
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view
out=Path(sys.argv[sys.argv.index('--')+1])
r=json.loads((out/'feasibility.json').read_text())
bpy.ops.wm.open_mainfile(filepath=str(out/'feasible_observed_vertex_hypothesis.blend'))
s=bpy.context.scene;c=s.camera
p=world_to_camera_view(s,c,Vector(r['candidate_root_world']))
points=[world_to_camera_view(s,c,o.matrix_world@v.co) for o in bpy.data.objects if o.type=='MESH' for v in o.data.vertices]
checks={'candidate_reopened':True,'root_projection':list(p),'root_target_pass':abs(p.x-.5)<1e-5 and abs(p.y-.125)<1e-5,'four_pixel_guard_pass':all(4/768<=q.x<=1-4/768 and 4/384<=q.y<=1-4/384 for q in points),'scale_unchanged':c.data.ortho_scale==json.loads((out/'report.json').read_text())['baseline']['ortho_scale']}
assert checks['root_target_pass'] and checks['four_pixel_guard_pass'] and checks['scale_unchanged']
(out/'reopen-validation.json').write_text(json.dumps(checks,indent=2)+'\n')
