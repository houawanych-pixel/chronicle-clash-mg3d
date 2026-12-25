"""Step 2 of the soldier bake: cut the knight to a light crowd model. Each new corner remembers which original vertex
it takes its bones from and its own UV. pip install fast-simplification scipy. Usage: simplify.py src.bin out.json tris"""
import sys, json, numpy as np, fast_simplification as fs
from scipy.spatial import cKDTree
src, out, want = sys.argv[1], sys.argv[2], int(sys.argv[3])
b = open(src, 'rb').read(); nv, ni = np.frombuffer(b[:8], '<i4'); o = 8
V = np.frombuffer(b[o:o+nv*12], '<f4').reshape(-1, 3); o += nv*12
U = np.frombuffer(b[o:o+nv*8], '<f4').reshape(-1, 2); o += nv*8
F = np.frombuffer(b[o:o+ni*4], '<i4').reshape(-1, 3)
uq, inv = np.unique(np.round(V, 4), axis=0, return_inverse=True); inv = inv.ravel()
WF = inv[F]; WF = WF[(WF[:,0]!=WF[:,1])&(WF[:,1]!=WF[:,2])&(WF[:,0]!=WF[:,2])]
P, T = fs.simplify(uq.astype('f4'), WF.astype('i4'), target_count=want, agg=4)
print('welded', len(uq), '->', len(T), 'tris')
cent = V[F].mean(1); ft = cKDTree(cent); vt = cKDTree(V)
def nrm(a): return a/np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-9)
FN = nrm(np.cross(V[F[:,1]]-V[F[:,0]], V[F[:,2]]-V[F[:,0]]))
corners, idx, key = [], [], {}
for t in T:
    p = P[t]; c = p.mean(0); n = nrm(np.cross(p[1]-p[0], p[2]-p[0]))
    d, cand = ft.query(c, k=24)
    f = cand[np.argmin(d - 0.03*(FN[cand]@n))]            # the original face this one stands for
    a, e1, e2 = V[F[f,0]], V[F[f,1]]-V[F[f,0]], V[F[f,2]]-V[F[f,0]]
    ua, u1, u2 = U[F[f,0]], U[F[f,1]]-U[F[f,0]], U[F[f,2]]-U[F[f,0]]
    M = np.stack([e1, e2], 1); pin = np.linalg.pinv(M)
    for i in t:
        w = pin@(P[i]-a); w = np.clip(w, -3, 4)
        uv = ua + u1*w[0] + u2*w[1]
        k = (int(i), round(float(uv[0])*96), round(float(uv[1])*96))
        if k not in key:
            key[k] = len(corners); corners.append((int(i), [float(uv[0]), float(uv[1])]))
        idx.append(key[k])
near = vt.query(P)[1]
json.dump({'p': [list(map(float, P[i])) for i, _ in corners], 'uv': [u for _, u in corners], 'src': [int(near[i]) for i, _ in corners], 'pid': [i for i, _ in corners], 'idx': idx}, open(out, 'w'))
print('corners', len(corners))
