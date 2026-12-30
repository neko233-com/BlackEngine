"""Independent tiny set difference oracle (not runtime planner)."""
from itertools import product
import json
def tiles(camera,level,side):
    span=8*(2**level); anchor=tuple(x//span-side//2 for x in camera)
    return anchor,{(level,x,y,z) for x,y,z in product(*(range(a,a+side) for a in anchor))}
def row(old,new,levels,side):
    out=[]
    for level in range(levels):
        a,prior=tiles(old,level,side);b,current=tiles(new,level,side)
        out.append({'level':level,'old':a,'new':b,'retained':len(prior&current),'enter':len(current-prior),'exit':len(prior-current)})
    return out
if __name__=='__main__':
    r={'boundary':row((7,0,0),(8,0,0),3,4),'diagonal':row((0,0,0),(8,8,8),1,4),'huge':row((-(2**60),0,0),(2**60,0,0),4,8)}
    assert r['boundary'][0]['enter']==16 and sum(x['enter'] for x in r['boundary'])==16
    assert r['diagonal'][0]['enter']==37 and r['diagonal'][0]['retained']==27
    assert sum(x['enter'] for x in r['huge'])==2048 and all(x['retained']==0 for x in r['huge'])
    print(json.dumps(r,sort_keys=True))
