"""Dataset -> MERSAD MotionWindow adapter used ONLY by seed_demo_data.py.

It turns processed IMU 'along-axis' streams (demo_data/imu/*.csv, +X hypothesis)
into 1-second directional motion windows with the same bucketing/run-duration logic
as MERSAD_Phase1 tools/replay_all.py (which mirrors firmware MotionWindows.addLinear).
It never decides whether an event happened: windows are later sent through the real
ingestion path, and analysis.classify() makes that decision.

Limitations (see DEMO_README.md): forward axis is ASSUMED (+X), not verified; raw MMC/MAT
streams are only an offset+low-pass proxy; durations are capped at 1000 ms.
"""
import csv,math
from pathlib import Path
import analysis

IMU_DIR=Path(__file__).parent/'demo_data'/'imu'
MAX_DT=0.05000001

def load_stream(session_id):
    t=[];a=[]
    with open(IMU_DIR/f'{session_id}.csv',newline='') as f:
        for r in csv.DictReader(f):
            try:tm=float(r['time_s']);ac=float(r['along_mps2'])
            except ValueError:continue
            if math.isfinite(tm) and math.isfinite(ac):t.append(tm);a.append(ac)
    order=sorted(range(len(t)),key=t.__getitem__)
    return [t[i] for i in order],[a[i] for i in order]

def build_windows(t,along):
    """Return {second: window dict} for one stream (second = floor(time_s))."""
    buckets={};last=None;fr=br=0.0;pf=pb=False
    for tm,acc in zip(t,along):
        if last is not None and tm<=last:continue
        sec=math.floor(tm)
        b=buckets.setdefault(sec,[0,0.0,0.0,0.0,0.0,0.0,0.0]) # n,fpeak,bpeak,frun,brun,sumsq,abspeak
        b[0]+=1;b[1]=max(b[1],acc);b[2]=max(b[2],-acc);b[5]+=acc*acc;b[6]=max(b[6],abs(acc))
        dt=(tm-last) if last is not None else 0.0
        f=acc>=analysis.IMU_FORWARD_THRESHOLD_MPS2;r=-acc>=analysis.IMU_BRAKING_THRESHOLD_MPS2
        fr=fr+dt*1000 if pf and f and 0<dt<=MAX_DT else 0
        br=br+dt*1000 if pb and r and 0<dt<=MAX_DT else 0
        fr=min(fr,1000);br=min(br,1000)
        b[3]=max(b[3],fr);b[4]=max(b[4],br)
        pf,pb,last=f,r,tm
    out={}
    for sec,b in buckets.items():
        n=b[0];peak=round(b[6],4);rms=round(min(math.sqrt(b[5]/n),peak),4)
        out[sec]=dict(sample_count=n,peak_mps2=peak,gyro_peak_radps=0.0,
            over_threshold_ms=int(max(b[3],b[4])),rms_mps2=rms,
            forward_peak_mps2=round(b[1],4),braking_peak_mps2=round(b[2],4),
            forward_duration_ms=int(b[3]),braking_duration_ms=int(b[4]),forward_axis_verified=True)
    return out
