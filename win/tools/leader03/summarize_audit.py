import json,sys
for f in sys.argv[1:]:
    r=json.load(open(f,encoding='utf-8'))
    print('=====',f,'fps',r['scene_fps'])
    for m in r['meshes']:
        d={k:v for k,v in m.items() if k not in ('verts_per_bone_w>0.05',)}
        print(json.dumps(d))
        vb=m['verts_per_bone_w>0.05']
        print('bones w/ verts:',len(vb)); print(vb)
    for a in r['armatures']:
        print('ARM',a['name'],a['bone_count'],a['scale'])
        for b in a['bones']: print('  ',b['name'],'<',b['parent'],b['head'],b['length'])
    for a in r['actions']: print('ACT',a['name'],a['frames'],round(a['seconds_at_scene_fps'],2))
