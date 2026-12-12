"""Read normalized recording artifacts without importing them into real trips."""
import json,math,os
from pathlib import Path
from fastapi import HTTPException

DATA_ROOT=Path(os.environ.get('MERSAD_DATA_DIR',Path(__file__).parent.parent/'mersad_data'))

def manifest():
    path=DATA_ROOT/'manifest.json'
    if not path.exists():return {'datasets':[],'limitations':['Dataset preparation is not complete yet.']}
    return json.loads(path.read_text())

def dataset(dataset_id):
    for record in manifest()['datasets']:
        if record['id']==dataset_id:return record
    raise HTTPException(404,'Dataset not found')

def preview(dataset_id,start_s=None,end_s=None,max_points=2000):
    if any(v is not None and (not math.isfinite(v) or v<0) for v in [start_s,end_s]):raise HTTPException(422,'Replay times must be finite non-negative seconds')
    if start_s is not None and end_s is not None and end_s<=start_s:raise HTTPException(422,'Replay end must follow start')
    record=dataset(dataset_id)
    value=json.loads((DATA_ROOT/record['preview_file']).read_text())
    points=[p for p in value['points'] if (start_s is None or p['time_s']>=start_s) and (end_s is None or p['time_s']<=end_s)]
    if len(points)>max_points:
        size=math.ceil(len(points)/max_points);merged=[]
        for start in range(0,len(points),size):
            group=points[start:start+size];count=sum(p['count'] for p in group)
            point={'time_s':group[0]['time_s'],'count':count,
                'accel_norm_min_mps2':min(p['accel_norm_min_mps2'] for p in group),
                'accel_norm_max_mps2':max(p['accel_norm_max_mps2'] for p in group),
                'gyro_norm_max_radps':max(p['gyro_norm_max_radps'] for p in group)}
            for key in ['accel_mps2','gyro_radps']:point[key]=[sum(p[key][i]*p['count'] for p in group)/count for i in range(3)]
            point['accel_norm_mps2']=math.sqrt(sum(v*v for v in point['accel_mps2']));point['gyro_norm_radps']=math.sqrt(sum(v*v for v in point['gyro_radps']))
            merged.append(point)
        points=merged
    value['points']=points
    value['candidate_windows']=[p for p in value['candidate_windows'] if (start_s is None or p['end_s']>=start_s) and (end_s is None or p['start_s']<=end_s)]
    value['method']['returned_points']=len(points)
    value['method']['original_sensor_rate_preserved_in_cleaned_file']=True
    return value
