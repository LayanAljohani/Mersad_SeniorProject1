#!/usr/bin/env python3
"""Idempotent demo-data seeder for the MERSAD dashboard.  *** ALL TRIPS ARE SIMULATED ***

Selected recorded speed and phone IMU columns are replayed; other signals are synthetic.
Events are produced ONLY by analysis.classify() through the real ingestion function
(app.ingest_in_transaction, the same code POST /api/trips/{id}/samples uses).
What is simulated: riders, rider->dataset mapping, Jeddah routes (starter_trips.json), GPS
positions, trip times, speed outside recorded replay segments, synthetic scenarios.  Event coordinates are points on the simulated route.
Nothing is hard-coded as an event.  The seeder itself never deletes or modifies existing records (the shipped database was curated separately; the pre-curation copy is mersad_backup_20261206_140505.sqlite3).

Usage:  python seed_demo_data.py [--database PATH] [--dry-run]
Re-running is safe: users/company/trips are keyed by fixed ids/emails and skipped if present.
"""
import os,sys,json,math,argparse,uuid
os.environ.setdefault('MERSAD_SERIAL_DISABLED','1')   # no USB bench thread in a seeding process
from datetime import datetime,timedelta,timezone
from pathlib import Path
ROOT=Path(__file__).parent
sys.path.insert(0,str(ROOT))
ap=argparse.ArgumentParser();ap.add_argument('--database');ap.add_argument('--dry-run',action='store_true')
args=ap.parse_args()
if args.database:os.environ['MERSAD_DATABASE']=args.database
import db,app,analysis,demo_adapter,demo_selection
from models import Register,Sample,GPSReading,MotionWindow
from company_review import approve_company

PASSWORD='MersadDemo#2026'
COMPANIES={'keeta': ('Keeta (Demo)', 'MRS-KEETA', 'manager.keeta@mersad.local'), 'jahez': ('Jahez (Demo)', 'MRS-JAHEZ', 'manager.jahez@mersad.local'), 'hungerstation': ('HungerStation (Demo)', 'MRS-HUNGER', 'manager.hungerstation@mersad.local')}
RIDER_COMPANY={'aerox':'keeta','scoopy':'jahez','mmc':'keeta','mat':'hungerstation','scenario':'jahez'}
SHORT_NAMES=[('Al Rawdah','Al Salamah'),('Tahlia','Al Andalus'),('Al Hamra','Al Shati'),('Al Balad','Al Rawdah'),('Tahlia','Al Zahra'),('Al Nahda','Al Khalidiyah'),('Palestine St','Al Faisaliyah'),('Al Aziziyah','Al Marwah')]
NS=uuid.UUID('6d657273-6164-4465-6d6f-000000000001')
def tid(key):return uuid.uuid5(NS,'trip:'+key).hex
ROUTES=json.loads((ROOT/'starter_trips.json').read_text())
R='reckless_'
RIDERS=[
 dict(key='aerox',name='Simulated Rider 1 (Aerox group)',email='demo.rider1@mersad.local',rid='MRDE01',
      group='Reckless dataset, Yamaha Aerox sessions (smartphone_aerox)'),
 dict(key='scoopy',name='Simulated Rider 2 (Scoopy group)',email='demo.rider2@mersad.local',rid='MRDE02',
      group='Reckless dataset, Honda Scoopy sessions (smartphone_scoopy)'),
 dict(key='mmc',name='Simulated Rider 3 (MMC group)',email='demo.rider3@mersad.local',rid='MRDE03',
      group='Selected Reckless replay and synthetic acceleration'),
 dict(key='mat',name='Simulated Rider 4 (MAT group)',email='demo.rider4@mersad.local',rid='MRDE04',
      group='Selected Reckless replay and synthetic braking'),
 dict(key='scenario',name='Simulated Rider 5 (Scenario: speeding / route deviation)',email='demo.rider5@mersad.local',rid='MRDE05',
      group='No IMU data; GPS-only simulated scenarios'),
]
# kind: normal | speeding | deviation.  day = days before seeding; imu_at = trip second where the first IMU window lands.
# Explicit demo expectations, selected from source labels and recorded-speed replay.
# Each source session appears in a single trip; the route and remaining driving are synthetic.
def spec(key,rider,route,day,hour,session=None,kind='normal',expected=None,limit=70):
    return dict(key=key,rider=rider,route=route,day=day,hour=hour,streams=[],session=session,kind=kind,expected=[] if expected is None else [expected],limit=limit)
TRIPS=[
 spec('aerox-1','aerox',0,6,8,'aerox_AN_0_2'),
 spec('aerox-2','aerox',1,4,13,'aerox_AA_20_1',expected='Sudden Acceleration'),
 spec('aerox-3','aerox',2,2,17,'aerox_DA_40_1',expected='Harsh Braking'),
 spec('scoopy-1','scoopy',3,5,9,'scoopy_DN_20_1'),
 spec('scoopy-2','scoopy',4,3,12,'scoopy_AA_0_3',expected='Sudden Acceleration'),
 spec('scoopy-3','scoopy',5,1,18,'scoopy_DA_40_1',expected='Harsh Braking'),
 spec('mmc-1','mmc',6,6,10,'aerox_AN_20_2'),
 spec('mmc-2','mmc',7,4,15,kind='imu_acceleration',expected='Sudden Acceleration'),
 spec('mmc-3','mmc',0,2,11,'aerox_DN_40_2'),
 spec('mat-1','mat',1,5,14,'scoopy_AN_20_2'),
 spec('mat-2','mat',2,2,9,kind='imu_braking',expected='Harsh Braking'),
 spec('scenario-speeding','scenario',3,3,16,kind='speeding',expected='Speeding',limit=50),
 spec('scenario-deviation','scenario',4,1,10,kind='deviation',expected='Route Deviation',limit=60),
]
# Processed research excerpts: whole source files are retained; these are
# conditional +X demo replays, not independently validated real events.
EXCERPTS=[
 ('mmc-brake','mmc',6,3,10,'mmc2_01',18,25,'Harsh Braking'),
 ('mmc-accel','mmc',7,3,14,'mmc2_02',14,23,'Sudden Acceleration'),
 ('mmc-accel-2','mmc',0,1,12,'mmc2_06',5,9,'Sudden Acceleration'),
 ('mat-brake','mat',2,4,15,'mat_imu_lc',29,35,'Harsh Braking'),
]
for key,rider,route,day,hour,sid,lo,hi,expected in EXCERPTS:
    TRIPS.append(dict(spec(key,rider,route,day,hour,kind='research_imu',expected=expected),excerpt=(sid,lo,hi)))

def excerpt_inputs(spec):
    sid,lo,hi=spec['excerpt'];t,a=demo_adapter.load_stream(sid)
    pairs=[(x-lo,y) for x,y in zip(t,a) if lo<=x<hi]
    tt,aa=zip(*pairs);ws=demo_adapter.build_windows(tt,aa)
    means={sec:sum(y for x,y in pairs if sec<=x<sec+1)/sum(1 for x,y in pairs if sec<=x<sec+1) for sec in ws}
    # Synthetic speed accompanies the source-axis replay; integrate the
    # per-second mean, offset to keep the demonstration physically plausible.
    cumulative=[0.0]
    for sec in sorted(means):cumulative.append(cumulative[-1]+means[sec])
    initial=max(0.8,0.8-min(cumulative))
    speeds={sec:initial+cumulative[i+1] for i,sec in enumerate(sorted(means))}
    assert max(speeds.values())*3.6<spec['limit']+3
    return sid,lo,hi,ws,means,initial,speeds,len(pairs)

DEV_M=150.0
CRUISE=11.0;A=1.2   # m/s (~40 km/h), m/s^2 slew/brake limit (< the 3 m/s^2 GPS-fallback threshold)

def hav(a,b):
    la1,lo1,la2,lo2=map(math.radians,(*a,*b));h=math.sin((la2-la1)/2)**2+math.cos(la1)*math.cos(la2)*math.sin((lo2-lo1)/2)**2
    return 12742000*math.asin(math.sqrt(h))
def along_route(route,cum,s):
    if s<=0:return tuple(route[0])
    if s>=cum[-1]:return tuple(route[-1])
    i=max(j for j in range(len(cum)) if cum[j]<=s)
    seg=cum[i+1]-cum[i];f=(s-cum[i])/seg if seg else 0
    return (route[i][0]+f*(route[i+1][0]-route[i][0]),route[i][1]+f*(route[i+1][1]-route[i][1]))
def smooth(x):x=max(0,min(1,x));return x*x*(3-2*x)

def simulate(spec,route):
    cum=[0.0]
    for p,q in zip(route,route[1:]):cum.append(cum[-1]+hav(p,q))
    L=cum[-1];kind=spec.get('kind','normal');pts=[];s=0.0;v=0.0;t=0
    rep=demo_selection.replay(spec['session']) if spec.get('session') else {}
    clip=excerpt_inputs(spec) if spec.get("excerpt") else None
    replay_at=40
    # deviation direction: choose the offset that is farthest from the whole route (deterministic)
    dev=None
    if kind=='deviation':
        mid=along_route(route,cum,min(L*0.5,CRUISE*110));best=-1
        for dx,dy in [(1,0),(-1,0),(0,1),(0,-1)]:
            cand=(mid[0]+dy*DEV_M/111320,mid[1]+dx*DEV_M/(111320*math.cos(math.radians(mid[0]))))
            d=analysis.route_distance(cand,route)
            if d>best:best=d;dev=(dx,dy)
        if best<=100:raise SystemExit('could not build a >100 m route deviation for this route')
    while t<4000:
        target=CRUISE*(1+0.08*math.sin(t/37.0))
        if kind=='speeding' and 100<=t<=108:target=17.0   # ~75 km/h vs a 50 km/h configured limit
        if rep and 22<=t<replay_at:target=rep[0]['speed']
        if clip and 22<=t<replay_at:target=clip[5]
        if kind in ('imu_braking','imu_acceleration') and 22<=t<40:target=11.0 if kind=='imu_braking' else 8.0
        target=min(target,math.sqrt(max(0,A*(L-s))))
        v=min(v+A,target) if target>v else max(v-A,target)
        if rep and t-replay_at in rep:v=rep[t-replay_at]['speed']
        if clip and t-replay_at in clip[6]:v=clip[6][t-replay_at]
        if kind=='imu_braking' and t==40:v=6.5
        if kind=='imu_acceleration' and t==40:v=12.5
        if not (rep and 22<=t<=replay_at+max(rep)) and L-s>2.0:v=max(v,0.8)     # keep moving until the end
        pts.append((t,s,v))
        if L-s<=2.0:
            while v>0:                # finish with a smooth stop at the route end (no abrupt speed drop)
                t+=1;v=max(0.0,v-A);pts.append((t,L,v))
            break
        s+=v;t+=1
    out=[]
    for t,s,v in pts:
        lat,lon=along_route(route,cum,s)
        if kind=='deviation':
            k=smooth((t-85)/25)*(1-smooth((t-111)/25))
            lat+=dev[1]*DEV_M*k/111320;lon+=dev[0]*DEV_M*k/(111320*math.cos(math.radians(lat)))
        out.append((t,lat,lon,v))
    return out,L

def stream_windows(spec,n_sec):
    """Place dataset windows on trip seconds; returns {trip_second: (window, session_id)}."""
    placed={};cursor=spec.get('imu_at',40)
    for sid in spec['streams']:
        t,a=demo_adapter.load_stream(sid);ws=demo_adapter.build_windows(t,a)
        for sec,w in ws.items():placed[cursor+sec+1]=(w,sid)
        cursor+=int(math.ceil(t[-1]))+6      # short gap between concatenated sessions
    return placed

def ensure_users(conn_unused):
    ids={}
    def find(email):
        with db.connection() as c:return c.execute('SELECT id FROM users WHERE email=?',(email,)).fetchone()
    for key,(name,code,email) in COMPANIES.items():
        mrow=find(email)
        if not mrow:
            app.register(Register(name=name+' Manager',email=email,password=PASSWORD,role='manager',company_name=name))
            mrow=find(email)
        with db.connection() as c:
            co=c.execute('SELECT id,code,status FROM companies WHERE manager_id=?',(mrow['id'],)).fetchone()
            if co['code']!=code:c.execute('UPDATE companies SET code=? WHERE id=?',(code,co['id']))
        if co['status']!='approved':approve_company(co['id'],'Local fictional demo only; not a real company account.')
        ids[key]=co['id']
    for r in RIDERS:
        key=RIDER_COMPANY[r['key']];code=COMPANIES[key][1];row=find(r['email'])
        if not row:
            app.register(Register(name='Demo Rider '+r['rid'][-2:],email=r['email'],password=PASSWORD,role='rider',company_code=code));row=find(r['email'])
            with db.connection() as c:c.execute('UPDATE users SET public_rider_id=? WHERE id=?',(r['rid'],row['id']))
        ids[r['key']]=row['id']
        with db.connection() as c:
            c.execute('INSERT OR IGNORE INTO memberships VALUES(?,?)',(row['id'],ids[key]))
            if r['key']=='scenario':c.execute('INSERT OR IGNORE INTO memberships VALUES(?,?)',(row['id'],ids['hungerstation']))
    return ids

def company_for(spec):
    return 'hungerstation' if spec['key']=='scenario-deviation' else RIDER_COMPANY[spec['rider']]

def seed_planned(ids):
    # Existing Flutter reads planned trips via GET /api/trips. No new API required.
    with db.connection() as c:
        for i,r in enumerate(RIDERS):
            key=r['key'];companies=[RIDER_COMPANY[key]]+(['hungerstation'] if key=='scenario' else [])
            for j,company in enumerate(companies):
                route_idx=(i+j+3)%len(ROUTES);route=ROUTES[route_idx]['route'];p,d=SHORT_NAMES[route_idx]
                c.execute("INSERT OR IGNORE INTO trips(id,rider_id,company_id,pickup,destination,state,planned_route,capture_transport,destination_latitude,destination_longitude) VALUES(?,?,?,?,?,'planned',?,'ble',?,?)",(tid('planned-'+key+'-'+company),ids[key],ids[company],p,d,json.dumps(route),route[-1][0],route[-1][1]))

def seed_trip(spec,ids,base):
    route=[tuple(p) for p in ROUTES[spec['route']]['route']];trip_id=tid(spec['key'])
    with db.connection() as c:
        if c.execute('SELECT 1 FROM trips WHERE id=?',(trip_id,)).fetchone():
            kinds={r[0] for r in c.execute('SELECT DISTINCT kind FROM events WHERE trip_id=?',(trip_id,))}
            if kinds!=set(spec['expected']):raise RuntimeError('Existing trip differs from this curated demo; use a fresh database.')
            return 'exists'
    pts,L=simulate(spec,route);placed={}
    rep=demo_selection.replay(spec['session']) if spec.get('session') else {}
    clip=excerpt_inputs(spec) if spec.get('excerpt') else None
    if clip:
        for sec,w in clip[3].items():placed[41+sec]=(w,clip[0])
    if spec['kind'] in ('imu_braking','imu_acceleration'):
        # Constant longitudinal acceleration across 1 second; 50 Hz synthetic samples.
        a=pts[40][3]-pts[39][3]
        placed[41]=(demo_adapter.build_windows([i/50 for i in range(50)],[a]*50)[0],None)
    start=(base-timedelta(days=spec['day'])).replace(hour=spec['hour'],minute=7*(len(spec['key'])%7),second=0,microsecond=0)
    r=ROUTES[spec['route']];pickup,destination=SHORT_NAMES[spec['route']]
    if args.dry_run:return f'would seed {len(pts)} samples, {len(placed)} IMU windows'
    with db.connection() as c:
        c.execute('BEGIN IMMEDIATE')
        c.execute('INSERT INTO trips(id,rider_id,company_id,pickup,destination,state,planned_route,speed_limit_kph,capture_transport,destination_latitude,destination_longitude) VALUES(?,?,?,?,?,?,?,?,?,?,?)',
            (trip_id,ids[spec['rider']],ids[company_for(spec)],pickup,destination,'planned',json.dumps(route),spec.get('limit',60),'phone',route[-1][0],route[-1][1]))
        c.execute("UPDATE trips SET state='active',started_at=? WHERE id=?",(start.isoformat(),trip_id))
        accepted=0;boot='sim-'+spec['key']
        for t,lat,lon,v in pts:
            at=start+timedelta(seconds=t+1);dev_ms=60000+(t+1)*1000
            gps=GPSReading(captured_at=at,fix_ok=True,latitude=lat,longitude=lon,horizontal_accuracy_m=6+(t%5),speed_mps=round(v,2),speed_accuracy_mps=0.5,time_source='phone')
            mw=None
            if t+1 in placed:
                w=dict(placed[t+1][0]);mw=MotionWindow(start_ms=dev_ms-1000,end_ms=dev_ms,**w)
            raw=rep.get(t-40)
            vectors={} if clip else {'linear_accel':raw['linear_accel'],'gyro':raw['gyro']} if raw else ({'linear_accel':[pts[40][3]-pts[39][3],0,0],'gyro':[0,0,0]} if mw else {})
            s=Sample(captured_at=at,device_ms=dev_ms,source='phone',boot_id=boot,phone_gps=gps,motion_window=mw,**vectors)
            accepted+=bool(app.ingest_in_transaction(c,trip_id,s))
        end=start+timedelta(seconds=len(pts)+2)
        c.execute("UPDATE trips SET state='completed',completed_at=? WHERE id=?",(end.isoformat(),trip_id))
        # Label evidence (does not change kind/time/position): simulation + provenance.
        ev_n=0
        for row in c.execute('SELECT id,evidence,captured_at FROM events WHERE trip_id=?',(trip_id,)).fetchall():
            e=json.loads(row['evidence']);sid=spec.get('session')
            if sid:
                basis='recorded_speed_resampled_1hz';axis='not verified; raw phone vectors retained, no directional window'
            elif clip:
                basis='processed_research_imu_assumed_x';axis='ASSUMED +X for offline demo only; flag enabled to exercise unchanged classifier, not physical verification'
            elif spec['kind'].startswith('imu_'):
                basis='synthetic_directional_imu';axis='known +X in synthetic scenario'
            else:
                basis='synthetic_gps';axis='not applicable'
            e['demo']=dict(simulated_trip=True,location_basis='simulated_route',dataset_session=sid,
                evidence_basis=basis,scenario='recorded_'+sid.split('_')[1] if sid else spec['kind'],imu_axis_hypothesis=axis,imu_profile=analysis.IMU_PROFILE,
                diagnostic_only=True,note='Curated functional demo; not an independent accuracy assessment.')
            if clip:
                source_second=int((datetime.fromisoformat(row['captured_at'])-start).total_seconds())-41+clip[1]
                assert clip[1]<=source_second<clip[2]
                e['demo'].update(dataset_session=clip[0],source_second=source_second,source_excerpt_s=[clip[1],clip[2]],source_axis_verified=False,source_preprocessing='initial median offset, causal 5 Hz low-pass, approximately 50 Hz downsample',gps_speed_basis='synthetic integration of processed X proxy',source_label='candidate only; not independent ground truth')
            if sid:
                source_second=int((datetime.fromisoformat(row['captured_at'])-start).total_seconds())-41
                if source_second not in rep or source_second-1 not in rep:raise RuntimeError('Recorded-speed event outside replay segment')
                e['demo'].update(source_second=source_second,source_label=sid.split('_')[1],source_speed_before_mps=round(rep[source_second-1]['speed'],4),source_speed_after_mps=round(rep[source_second]['speed'],4))
            c.execute('UPDATE events SET evidence=? WHERE id=?',(json.dumps(e),row['id']));ev_n+=1
        actual={r[0] for r in c.execute('SELECT DISTINCT kind FROM events WHERE trip_id=?',(trip_id,))}
        if actual!=set(spec['expected']):raise RuntimeError(f"{spec['key']}: expected {spec['expected']}, got {actual}")
    return f'{accepted} samples, {len(placed)} IMU windows, {ev_n} events, {L/1000:.1f} km'

def main():
    db.initialize();
    if not args.dry_run:
        with db.connection() as c:
            legacy=c.execute("SELECT count(*) FROM companies WHERE code IN ('MRS-KEETA','MRS-JAHEZ')").fetchone()[0]
            hunger=c.execute("SELECT count(*) FROM companies WHERE code='MRS-HUNGER'").fetchone()[0]
            if legacy and not hunger: raise RuntimeError('Two-company demo detected. Use a fresh local database; do not migrate in place.')
    base=datetime.now(timezone.utc)
    if args.dry_run:
        for spec in TRIPS:
            route=ROUTES[spec['route']]['route']; pts,_=simulate(spec,route); print(spec['key'],len(pts),'samples')
        return
    ids=ensure_users(None)
    print(f'Companies: Keeta / Jahez / HungerStation (Demo); profile={analysis.IMU_PROFILE}')
    for spec in TRIPS:print(f"  {spec['key']:20s}",seed_trip(spec,ids,base))
    seed_planned(ids)
    with db.connection() as c:
        c.execute("DELETE FROM sessions WHERE user_id IN (SELECT id FROM users WHERE email LIKE '%@mersad.local')")
    manifest=[dict(trip_id=tid(x['key']),company=company_for(x),rider=x['rider'],pickup=SHORT_NAMES[x['route']][0],destination=SHORT_NAMES[x['route']][1],dataset_session=x.get('session'),gps='simulated',speed='source column at trip seconds 40..44; synthetic elsewhere' if x.get('session') else 'synthetic',imu='interpolated source vectors at replay seconds; not used for directional classification' if x.get('session') else ('synthetic' if x['kind'].startswith('imu_') else 'none'),kind='recorded_speed_replay' if x.get('session') else x['kind'],expected=x['expected']) for x in TRIPS]
    for m,x in zip(manifest,TRIPS):
        if x.get('excerpt'):
            sid,lo,hi,ws,means,initial,speeds,n=excerpt_inputs(x)
            m.update(dataset_session=sid,source_excerpt_s=[lo,hi],source_rows=n,kind='processed_research_imu_assumed_x',speed='synthetic integration of processed X proxy',imu='processed X proxy; direction not independently verified; conditional demo only')
    (ROOT/'demo_data'/'trip_provenance.json').write_text(json.dumps(manifest,indent=2))
    audit=demo_selection.screen();selected={x['session'] for x in TRIPS if x.get('session')}
    for x in audit:
        x['selected_for_demo']=x['session'] in selected
        if x['eligible_for_speed_replay'] and not x['selected_for_demo']:x['reason']='eligible, not needed in small demo'
    (ROOT/'demo_data'/'selection_audit.json').write_text(json.dumps(audit,indent=2))
    import csv
    with (ROOT/'demo_data'/'selected_replay.csv').open('w',newline='') as f:
        writer=csv.writer(f);writer.writerow(['trip_id','session','source_second','trip_second','speed_mps','linear_accel_x','linear_accel_y','linear_accel_z','gyro_x','gyro_y','gyro_z'])
        for x in TRIPS:
            if x.get('session'):
                for second,r in demo_selection.replay(x['session']).items():writer.writerow([tid(x['key']),x['session'],second,41+second,r['speed'],*r['linear_accel'],*r['gyro']])
    with (ROOT/'demo_data'/'research_excerpt_windows.csv').open('w',newline='') as f:
        writer=csv.writer(f);writer.writerow(['trip_id','source_session','source_second','trip_second','mean_proxy_mps2','synthetic_speed_mps','window_json'])
        for x in TRIPS:
            if x.get('excerpt'):
                sid,lo,hi,ws,means,initial,speeds,n=excerpt_inputs(x)
                for sec,w in ws.items():writer.writerow([tid(x['key']),sid,lo+sec,41+sec,means[sec],speeds[sec],json.dumps(w)])
    # Record every full-stream diagnostic output, including unselected windows.
    from types import SimpleNamespace
    research_audit=[]
    for sid in ('mmc2_01','mmc2_02','mmc2_06','mat_imu_lc','mat_imu_hg'):
        t,a=demo_adapter.load_stream(sid);ws=demo_adapter.build_windows(t,a)
        windows=[]
        for second,w in ws.items():
            sample=SimpleNamespace(motion_window={**w,'start_ms':second*1000,'end_ms':(second+1)*1000},fix_ok=False)
            for kind,evidence in analysis.classify(sample,None,[],None):
                windows.append(dict(second=second,kind=kind,evidence=evidence))
        chosen=[dict(trip_id=tid(x['key']),start_s=x['excerpt'][1],end_s_exclusive=x['excerpt'][2],expected=x['expected']) for x in TRIPS if x.get('excerpt') and x['excerpt'][0]==sid]
        research_audit.append(dict(source=sid,source_rows=len(t),duration_s=t[-1],axis_assumption='+X',physical_axis_verified=False,full_stream_diagnostic_windows=windows,selected_excerpts=chosen,selection_reason='Selected positive, single-target demo excerpt' if chosen else 'MAT alternate sensor channel not treated as a separate ride'))
    (ROOT/'demo_data'/'research_selection_audit.json').write_text(json.dumps(research_audit,indent=2))
    print('Done. Demo credentials are in DEMO_README.md')
if __name__=='__main__':main()
