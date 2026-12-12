"""Demo-only dataset screening; no source editing, no accuracy claim."""
import csv,io,zipfile,math,json,bisect
from pathlib import Path
from types import SimpleNamespace
from datetime import datetime,timedelta,timezone
import analysis,demo_adapter
ROOT=Path(__file__).parent
SOURCE=ROOT/'demo_data/source/Reckless_Data-main.zip'

def load(sid):
    bike,stem=sid.split('_',1)
    with zipfile.ZipFile(SOURCE) as z:
        name=f'Reckless_Data-main/{bike}/{stem}.csv'
        rows=list(csv.DictReader(io.StringIO(z.read(name).decode('utf-8-sig'))))
    data=[];bad=0;last=-math.inf
    for row in rows:
        try:
            vals=[float(row[k]) for k in ('Time (s)','Speed (m/s)','Linear Acceleration x','Linear Acceleration y','Linear Acceleration z','gyroscope x','gyroscope y','gyroscope z')]
            if not all(map(math.isfinite,vals)) or vals[0]<=last or vals[1]<0:raise ValueError()
        except (KeyError,ValueError,TypeError):bad+=1;continue
        data.append(vals);last=vals[0]
    if len(data)<2:raise ValueError(sid)
    t0=data[0][0]
    for r in data:r[0]-=t0
    return data,bad

def replay(sid):
    data,_=load(sid);times=[r[0] for r in data];out={}
    for s in range(int(times[-1])+1):
        i=bisect.bisect_left(times,s)
        if i==0:vals=data[0][1:]
        else:
            l,r=data[i-1],data[i];f=(s-l[0])/(r[0]-l[0]);vals=[a+f*(b-a) for a,b in zip(l[1:],r[1:])]
        out[s]={'speed':vals[0],'linear_accel':vals[1:4],'gyro':vals[4:7]}
    return out

def screen():
    records=[]
    with zipfile.ZipFile(SOURCE) as z:names=sorted(n for n in z.namelist() if n.endswith('.csv'))
    base=datetime(2026,1,1,tzinfo=timezone.utc)
    for n in names:
        bike,name=n.split('/')[-2:];sid=bike+'_'+name[:-4];label=name.split('_')[0]
        data,bad=load(sid);rep=replay(sid);speed_events=[];prev=None
        for s,r in rep.items():
            at=base+timedelta(seconds=s);sample=SimpleNamespace(fix_ok=True,horizontal_accuracy_m=5,speed_mps=r['speed'],position_source='phone_gps',boot_id='screen',position_captured_at=at,latitude=None,longitude=None,motion_window=None)
            for kind,evidence in analysis.classify(sample,prev,[],None):speed_events.append({'second':s,'kind':kind,**evidence})
            prev=dict(fix_ok=True,horizontal_accuracy_m=5,speed_mps=r['speed'],position_source='phone_gps',boot_id='screen',position_captured_at=at.isoformat())
        imu=[]
        for s,w in demo_adapter.build_windows([r[0] for r in data],[r[2] for r in data]).items():
            sample=SimpleNamespace(motion_window={**w,'start_ms':s*1000,'end_ms':(s+1)*1000},fix_ok=False)
            for kind,evidence in analysis.classify(sample,None,[],None):imu.append({'second':s,'kind':kind,**evidence})
        expected={'AA':['Sudden Acceleration'],'DA':['Harsh Braking'],'AN':[],'DN':[]}.get(label)
        detected=sorted({e['kind'] for e in speed_events});eligible=expected is not None and detected==expected and bad==0
        records.append(dict(session=sid,source_file=n,label=label,source_rows=len(data)+bad,valid_rows=len(data),invalid_rows=bad,expected=expected,speed_events=speed_events,imu_x_diagnostic_events=imu,eligible_for_speed_replay=eligible,reason='eligible' if eligible else ('lane-change not a target event' if expected is None else 'speed replay differs from scenario label or has invalid rows')))
    return records
