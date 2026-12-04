# fps timeline from UE log frame counters: per line [time][frame%1000]; prints worst stretches
import re,sys,datetime as D
rx=re.compile(r'^\[(\d{4}\.\d\d\.\d\d-\d\d\.\d\d\.\d\d):(\d{3})\]\[\s*(\d+)\]')
pts=[]
for l in open(sys.argv[1],errors='replace'):
    m=rx.match(l)
    if m:
        t=D.datetime.strptime(m[1],'%Y.%m.%d-%H.%M.%S')+D.timedelta(milliseconds=int(m[2]))
        pts.append((t,int(m[3])))
# gaps: between consecutive lines, frames = (f2-f1)%1000 only valid if gap < 1000/30 s ~ assume >=30fps... use gap<=8s
out=[]
for (t1,f1),(t2,f2) in zip(pts,pts[1:]):
    dt=(t2-t1).total_seconds()
    if 0.3<dt<=8:
        df=(f2-f1)%1000
        out.append((t1,dt,df,df/dt))
mode=sys.argv[2] if len(sys.argv)>2 else 'low'
if mode=='low':
    for t,dt,df,fps in out:
        if fps<float(sys.argv[3]): print((t-D.timedelta(hours=3)).strftime('%m-%d %H:%M:%S'),'local  %.1fs %d frames = %.0f fps'%(dt,df,fps))
else:
    # per-minute average fps (local time)
    agg={}
    for t,dt,df,fps in out:
        k=(t-D.timedelta(hours=3)).strftime('%H:%M'); a=agg.setdefault(k,[0,0,999]); a[0]+=dt;a[1]+=df;a[2]=min(a[2],fps)
    for k,(s,f,mn) in agg.items(): print(k,'%.0f fps avg, min stretch %.0f'%(f/s,mn), '(%.0f s covered)'%s)
