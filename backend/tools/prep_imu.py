"""Build processed IMU 'along-axis' streams (+X hypothesis) for the demo seeder.
Same preprocessing as MERSAD_Phase1 tools/replay_all.py (diagnostic, NOT calibrated)."""
import sys,io,zipfile,csv,os
import numpy as np,pandas as pd
from scipy.signal import butter,sosfilt
ZIP=sys.argv[1];OUT=sys.argv[2];os.makedirs(OUT,exist_ok=True)
def proxy(df):
    t=pd.to_numeric(df['time_s'],errors='coerce').to_numpy(float);a=pd.to_numeric(df['accel_x_mps2'],errors='coerce').to_numpy(float)
    m=np.isfinite(t)&np.isfinite(a);t=t[m];a=a[m]
    first=t<=t[0]+2;a=a-float(np.median(a[first]) if first.sum()>10 else np.median(a))
    fs=1/max(np.median(np.diff(t)),1e-10);sos=butter(4,5,fs=fs,output='sos');f=sosfilt(sos,a)
    grid=np.floor((t-t[0])/0.020).astype('int64');_,idx=np.unique(grid,return_index=True)
    return t[idx],f[idx]
want=sys.argv[3:]
with zipfile.ZipFile(ZIP) as z:
    for sid in want:
        df=pd.read_csv(io.BytesIO(z.read(f'standardized/{sid}.csv')))
        d=df.iloc[0]
        if d.dataset_id=='reckless':
            t=pd.to_numeric(df.time_s,errors='coerce').to_numpy(float);x=pd.to_numeric(df.linear_accel_x_mps2,errors='coerce').to_numpy(float)
            m=np.isfinite(t)&np.isfinite(x);t=t[m];x=x[m];pre='source_phone_linear_accel_x_no_filter'
        else:
            t,x=proxy(df);pre='raw_accel_x_minus_initial_2s_median_causal_5hz_lp_50hz_diagnostic'
        t=t-t[0]
        pd.DataFrame({'time_s':np.round(t,4),'along_mps2':np.round(x,5)}).to_csv(f'{OUT}/{sid}.csv',index=False)
        print(sid,d.dataset_id,d.scenario_label,len(t),round(t[-1],1),pre)
