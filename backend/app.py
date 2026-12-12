import csv,hashlib,hmac,io,json,os,secrets,sqlite3,time,uuid
from contextlib import asynccontextmanager
from datetime import datetime,timezone
from fastapi import FastAPI,Depends,HTTPException,Request,Query
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import Response
import db
from models import Register,Login,Profile,CompanyCode,TripCreate,RouteRequest,TripStart,TripFinish,CaptureTransport,Sample,GPSReading,Preferences,PasswordChange,CompanyProfile,BiometricEnroll,BiometricLogin,BiometricRevoke
from analysis import classify,distance_m
from location import select_location, track_step
from routing import calculate_route
from device import DeviceBridge
import datasets as recording_data
import reports as report_exports
from phones import normalize_phone

def now():return datetime.now(timezone.utc).isoformat()
def uid():return uuid.uuid4().hex
def password_hash(password,salt=None):
    salt=salt or secrets.token_hex(16)
    return salt+':'+hashlib.pbkdf2_hmac('sha256',password.encode(),bytes.fromhex(salt),310000).hex()
def public_user(row,private=False,conn=None):
    row=dict(row);result={k:row[k] for k in ['id','name','email','phone','role']}
    result['public_rider_id']=row.get('public_rider_id')
    if private:
        result.update({k:row.get(k) for k in ['national_id','driving_license','commercial_registration','avatar_base64']})
        result['account_created_at']=row.get('created_at')
    if private and row['role']=='manager':
        if conn is None:
            with db.connection() as connection:company=connection.execute('SELECT status FROM companies WHERE manager_id=? ORDER BY rowid LIMIT 1',(row['id'],)).fetchone()
        else:company=conn.execute('SELECT status FROM companies WHERE manager_id=? ORDER BY rowid LIMIT 1',(row['id'],)).fetchone()
        result['company_status']=company['status'] if company else 'pending'
    return result

def current_user(request:Request):
    auth=request.headers.get('Authorization','')
    if not auth.startswith('Bearer '):raise HTTPException(401,'Sign in to continue')
    hashed=hashlib.sha256(auth[7:].encode()).hexdigest()
    with db.connection() as conn:
        row=conn.execute('SELECT u.* FROM users u JOIN sessions s ON s.user_id=u.id WHERE s.token_hash=? AND s.expires>?',(hashed,time.time())).fetchone()
    if not row:raise HTTPException(401,'Session expired; sign in again')
    user=dict(row)
    if user['role']=='manager' and request.url.path not in {'/api/me','/api/me/preferences','/api/me/password','/api/auth/logout'}:
        with db.connection() as conn:company=conn.execute('SELECT status FROM companies WHERE manager_id=? ORDER BY rowid LIMIT 1',(user['id'],)).fetchone()
        if not company or company['status']!='approved':raise HTTPException(403,'Company account is pending review')
    return user

def session(conn,user):
    token=secrets.token_urlsafe(32)
    conn.execute('INSERT INTO sessions VALUES (?,?,?)',(hashlib.sha256(token.encode()).hexdigest(),user['id'],time.time()+7*86400))
    return {'token':token,'user':public_user(user,private=True,conn=conn)}

STARTER_TRIPS=os.path.join(os.path.dirname(os.path.abspath(__file__)),'starter_trips.json')
def assign_starter_trips(conn,rider_id,company_id,count=3):
    # Sample data: when a rider links a company, the company hands them a few
    # planned trips (road-following routes in Jeddah), so Home is never empty.
    try:
        with open(STARTER_TRIPS,encoding='utf-8') as f:pool=json.load(f)
    except (OSError,ValueError):return
    used={r[0] for r in conn.execute('SELECT pickup FROM trips WHERE rider_id=?',(rider_id,))}
    fresh=[t for t in pool if t['pickup'] not in used] or pool
    for t in secrets.SystemRandom().sample(fresh,min(count,len(fresh))):
        conn.execute('INSERT INTO trips(id,rider_id,company_id,pickup,destination,state,planned_route,capture_transport) VALUES(?,?,?,?,?,?,?,?)',(uid(),rider_id,company_id,t['pickup'],t['destination'],'planned',json.dumps(t['route']),'ble'))

def scope(conn,user):
    if user['role']=='rider':return [r[0] for r in conn.execute('SELECT company_id FROM memberships WHERE rider_id=?',(user['id'],))]
    return [r[0] for r in conn.execute('SELECT id FROM companies WHERE manager_id=?',(user['id'],))]

def trip_for(conn,trip_id,user,write=False):
    trip=conn.execute('SELECT t.*,u.public_rider_id FROM trips t JOIN users u ON u.id=t.rider_id WHERE t.id=?',(trip_id,)).fetchone()
    if not trip or (trip['rider_id']!=user['id'] and (write or trip['company_id'] not in scope(conn,user))):raise HTTPException(404,'Trip not found')
    return dict(trip)

def ingest(trip_id,sample):
    with db.connection() as conn:
        conn.execute('BEGIN IMMEDIATE')
        return ingest_in_transaction(conn,trip_id,sample)

def ingest_in_transaction(conn,trip_id,sample):
    received=now()
    trip=conn.execute("SELECT * FROM trips WHERE id=? AND state='active'",(trip_id,)).fetchone()
    if not trip:return False
    allowed={'usb':{'usb'},'ble':{'ble','phone'},'phone':{'phone'}}[trip['capture_transport']]
    if sample.source not in allowed:return False
    previous=conn.execute('SELECT * FROM samples WHERE trip_id=? ORDER BY id DESC LIMIT 1',(trip_id,)).fetchone()
    if previous and sample.captured_at<=datetime.fromisoformat(previous['captured_at']):return False
    if trip['started_at'] and sample.captured_at<datetime.fromisoformat(trip['started_at']):return False
    if sample.captured_at.timestamp()>time.time()+30:raise HTTPException(422,'Sample timestamp is in the future')
    sample=select_location(sample,previous['position_source'] if previous else None)
    try:
        fields='trip_id,captured_at,received_at,device_ms,source,fix_ok,latitude,longitude,speed_mps,horizontal_accuracy_m,accel,gyro,linear_accel,boot_id,external_gps,phone_gps,position_source,position_captured_at,speed_accuracy_mps,sensor_age_ms,clock_uncertainty_ms,motion_window'
        values=(trip_id,sample.captured_at.isoformat(),received,sample.device_ms,sample.source,int(sample.fix_ok),sample.latitude,sample.longitude,sample.speed_mps,sample.horizontal_accuracy_m,*[json.dumps(v) if v is not None else None for v in [sample.accel,sample.gyro,sample.linear_accel]],sample.boot_id,
            sample.external_gps.model_dump_json() if sample.external_gps else None,sample.phone_gps.model_dump_json() if sample.phone_gps else None,sample.position_source,
            sample.position_captured_at.isoformat() if sample.position_captured_at else None,sample.speed_accuracy_mps,sample.sensor_age_ms,sample.clock_uncertainty_ms,sample.motion_window.model_dump_json() if sample.motion_window else None)
        conn.execute(f'INSERT INTO samples({fields}) VALUES ({",".join("?" for _ in values)})',values)
    except sqlite3.IntegrityError:return False
    # Track the accepted path separately from the raw sensor records.
    anchor=conn.execute("SELECT * FROM samples WHERE trip_id=? AND track_action IN ('start','break','move') ORDER BY id DESC LIMIT 1",(trip_id,)).fetchone()
    current=conn.execute('SELECT * FROM samples WHERE trip_id=? ORDER BY id DESC LIMIT 1',(trip_id,)).fetchone()
    action,delta=track_step(previous,current,anchor)
    conn.execute('UPDATE samples SET track_action=?,track_distance_m=? WHERE id=?',(action,delta,current['id']))
    if delta>0:conn.execute('UPDATE trips SET distance_m=distance_m+? WHERE id=?',(delta,trip_id))
    for kind,evidence in classify(sample,dict(previous) if previous else None,json.loads(trip['planned_route']),trip['speed_limit_kph']):
        if kind not in {'Harsh Braking','Sudden Acceleration','Speeding','Route Deviation'}:continue
        event_at=datetime.fromisoformat(evidence.get('event_captured_at',sample.position_captured_at.isoformat() if sample.position_captured_at else sample.captured_at.isoformat()))
        if trip['started_at'] and event_at<datetime.fromisoformat(trip['started_at']):continue
        event_position_ok=sample.fix_ok and sample.position_captured_at is not None and abs((event_at-sample.position_captured_at).total_seconds())<=3 and sample.horizontal_accuracy_m is not None and sample.horizontal_accuracy_m<=25
        recent=conn.execute('SELECT captured_at FROM events WHERE trip_id=? AND kind=? ORDER BY captured_at DESC LIMIT 1',(trip_id,kind)).fetchone()
        if recent and (event_at-datetime.fromisoformat(recent[0])).total_seconds()<10:continue
        conn.execute('INSERT INTO events(id,trip_id,rider_id,kind,severity,captured_at,latitude,longitude,evidence) VALUES(?,?,?,?,?,?,?,?,?)',
            (uid(),trip_id,trip['rider_id'],kind,'review',event_at.isoformat(),sample.latitude if event_position_ok else None,sample.longitude if event_position_ok else None,json.dumps(evidence)))
    return True

watch_trip=None
def consume_status(r,received):
    if watch_trip is None:return
    fresh_gps=0<=r.get('pvt_age_ms',-1)<=2500
    fixed=r.get('fix_ok') is True and fresh_gps and r.get('latitude') is not None and r.get('longitude') is not None
    imu_fresh=0<=r.get('accel_age_ms',-1)<=3000
    from datetime import timedelta
    gps_at=received-timedelta(milliseconds=max(0,r.get('pvt_age_ms',0)))
    gps_time_source='receipt_age'
    if r.get('gps_time_valid') is True and isinstance(r.get('gps_utc'),str):
        try:
            parsed=datetime.fromisoformat(r['gps_utc'].replace('Z','+00:00'))
            if parsed.tzinfo is not None:
                gps_at=parsed;gps_time_source='gps_utc'
        except ValueError:pass
    sample=Sample(captured_at=received,device_ms=r['ms'],boot_id=str(r.get('boot_id','legacy')),source='usb',
        external_gps=GPSReading(captured_at=gps_at,fix_ok=fixed,time_source=gps_time_source,
            time_accuracy_ms=r.get('gps_time_accuracy_ms') if gps_time_source=='gps_utc' else None,
            latitude=r.get('latitude') if fixed else None,longitude=r.get('longitude') if fixed else None,
            speed_mps=r.get('speed_mps') if fixed and r.get('speed_mps',-1)>=0 else None,
            speed_accuracy_mps=r.get('speed_accuracy_mps') if fixed else None,horizontal_accuracy_m=r.get('horizontal_accuracy_m') if fixed else None),
        accel=r.get('accel_mps2') if imu_fresh else None,gyro=r.get('gyro_radps') if 0<=r.get('gyro_age_ms',-1)<=3000 else None,
        linear_accel=r.get('linear_accel_mps2') if 0<=r.get('linear_age_ms',-1)<=3000 else None,
        sensor_age_ms=r.get('linear_age_ms') if 0<=r.get('linear_age_ms',-1)<=60000 else None,
        motion_window={
            'start_ms':r['motion_window_start_ms'],'end_ms':r['motion_window_end_ms'],'sample_count':r['motion_sample_count'],
            'peak_mps2':r['motion_window_peak_mps2'],'gyro_peak_radps':r['gyro_window_peak_radps'],
            'over_threshold_ms':r['motion_over_threshold_ms'],'rms_mps2':r['motion_window_rms_mps2']
        } if all(k in r for k in ['motion_window_start_ms','motion_window_end_ms','motion_sample_count','motion_window_peak_mps2','gyro_window_peak_radps','motion_over_threshold_ms','motion_window_rms_mps2']) else None)
    ingest(watch_trip,sample)

bridge=DeviceBridge(consume_status)
@asynccontextmanager
async def lifespan(app):
    global watch_trip
    db.initialize()
    with db.connection() as conn:
        active=conn.execute("SELECT id FROM trips WHERE state='active' AND capture_transport='usb' ORDER BY started_at DESC LIMIT 1").fetchone()
        watch_trip=active['id'] if active else None
    bridge.start()
    yield
    bridge.close()

app=FastAPI(title='MERSAD API',version='0.1.0',lifespan=lifespan)
app.add_middleware(CORSMiddleware,allow_origin_regex=r'^http://(?:localhost|127\.0\.0\.1)(?::\d+)?$',
    allow_origins=[x for x in os.environ.get('MERSAD_ALLOWED_ORIGINS','').split(',') if x],allow_methods=['GET','POST','PATCH'],allow_headers=['Authorization','Content-Type'])

@app.get('/api/health')
def health():return {'ok':True,'database':'sqlite','schema_version':10,'mode':'local development','device_fresh':bridge.snapshot()['fresh']}
@app.get('/api/telemetry')
def telemetry(request:Request):
    if request.client is None or request.client.host not in {'127.0.0.1','::1','localhost','testclient'}:current_user(request)
    return bridge.snapshot()

@app.post('/api/auth/register',status_code=201)
def register(body:Register):
    user={'id':uid(),**body.model_dump(),'created_at':now()}
    with db.connection() as conn:
        conn.execute('BEGIN IMMEDIATE')
        user['public_rider_id']=None
        if body.role=='rider':
            if not body.company_code:
                raise HTTPException(422, 'Company code is required')

            company = conn.execute(
                'SELECT * FROM companies WHERE code=?',
                (body.company_code.strip().upper(),)
            ).fetchone()

            if not company or company['status'] != 'approved':
                raise HTTPException(404, 'Company code not found')
            while True:
                identifier='MR'+secrets.token_hex(3).upper()
                if not conn.execute('SELECT id FROM users WHERE public_rider_id=?',(identifier,)).fetchone():break
            user['public_rider_id']=identifier
        if body.phone and conn.execute('SELECT id FROM users WHERE phone_normalized=?',(body.phone,)).fetchone():raise HTTPException(409,'This phone number is already registered')
        # One account per National ID / Iqama and per driving license.
        if body.national_id and conn.execute('SELECT id FROM users WHERE national_id=?',(body.national_id,)).fetchone():raise HTTPException(409,'This National ID / Iqama number is already registered')
        if body.driving_license and conn.execute('SELECT id FROM users WHERE UPPER(TRIM(driving_license))=UPPER(?)',(body.driving_license,)).fetchone():raise HTTPException(409,'This driving license number is already registered')
        try:conn.execute('INSERT INTO users(id,name,email,phone,role,password_hash,created_at,national_id,driving_license,commercial_registration,phone_normalized,public_rider_id) VALUES(?,?,?,?,?,?,?,?,?,?,?,?)',(user['id'],user['name'],user['email'],user['phone'],user['role'],password_hash(body.password),user['created_at'],body.national_id,body.driving_license,body.commercial_registration,body.phone,user['public_rider_id']))
        except sqlite3.IntegrityError:raise HTTPException(409,'An account with this email already exists')
        if body.role=='manager':
            test_approved=os.environ.get('MERSAD_TEST_AUTO_APPROVE_COMPANIES')=='1' and os.environ.get('MERSAD_SERIAL_DISABLED')=='1'
            conn.execute('INSERT INTO companies(id,name,code,manager_id,status) VALUES(?,?,?,?,?)',(uid(),body.company_name or body.name,'MRS-'+secrets.token_hex(3).upper(),user['id'],'approved' if test_approved else 'pending'))
        if body.role=='rider':
            conn.execute(
                'INSERT INTO memberships VALUES(?,?)',
                (user['id'],company['id'])
            )
            # No automatic demo trips; trips are created explicitly via POST /api/trips.
        return session(conn,user)

@app.post('/api/auth/login')
def login(body:Login):
    with db.connection() as conn:
        identifier=(body.identifier or body.email or '').strip()
        if '@' in identifier:rows=conn.execute('SELECT * FROM users WHERE email=? AND role=?',(identifier.lower(),body.role)).fetchall()
        elif body.role=='rider' and identifier.upper().startswith('MR'):
            rows=conn.execute("SELECT * FROM users WHERE public_rider_id=? AND role='rider'",(identifier.upper(),)).fetchall()
        else:
            phone=normalize_phone(identifier)
            rows=conn.execute('SELECT * FROM users WHERE phone_normalized=? AND role=?',(phone,body.role)).fetchall() if phone else []
        row=rows[0] if len(rows)==1 else None
        dummy='00'*16
        expected=password_hash(body.password,row['password_hash'].split(':')[0] if row else dummy)
        if not row or not hmac.compare_digest(expected,row['password_hash']):raise HTTPException(401,'Email or password is incorrect')
        return session(conn,row)

@app.post('/api/auth/logout')
def logout(request:Request,user=Depends(current_user)):
    with db.connection() as conn:conn.execute('DELETE FROM sessions WHERE token_hash=?',(hashlib.sha256(request.headers['Authorization'][7:].encode()).hexdigest(),))
    return {'ok':True}

@app.get('/api/me')
def me(user=Depends(current_user)):return public_user(user,private=True)
@app.patch('/api/me')
def profile(body:Profile,user=Depends(current_user)):
    supplied=body.model_dump(exclude_unset=True)
    if user['role']!='rider' and any(supplied.get(k) for k in ['national_id','driving_license']):raise HTTPException(422,'Rider identity fields require a rider account')
    if user['role']!='manager' and supplied.get('commercial_registration'):raise HTTPException(422,'Company registration requires a manager account')
    with db.connection() as conn:
        conn.execute('BEGIN IMMEDIATE')
        if 'email' in supplied and conn.execute('SELECT id FROM users WHERE email=? AND id<>?',(supplied['email'],user['id'])).fetchone():raise HTTPException(409,'An account with this email already exists')
        if 'phone' in supplied:
            phone=supplied['phone']
            if phone and conn.execute('SELECT id FROM users WHERE phone_normalized=? AND id<>?',(phone,user['id'])).fetchone():raise HTTPException(409,'This phone number is already registered')
            supplied['phone_normalized']=phone
        # Editing the profile cannot take another account's National ID or license either.
        if supplied.get('national_id') and conn.execute('SELECT id FROM users WHERE national_id=? AND id<>?',(supplied['national_id'],user['id'])).fetchone():raise HTTPException(409,'This National ID / Iqama number is already registered')
        if supplied.get('driving_license') and conn.execute('SELECT id FROM users WHERE UPPER(TRIM(driving_license))=UPPER(?) AND id<>?',(supplied['driving_license'],user['id'])).fetchone():raise HTTPException(409,'This driving license number is already registered')
        fields=list(supplied)
        conn.execute('UPDATE users SET '+','.join(k+'=?' for k in fields)+' WHERE id=?',(*[supplied[k] for k in fields],user['id']))
        return public_user(conn.execute('SELECT * FROM users WHERE id=?',(user['id'],)).fetchone(),private=True,conn=conn)
@app.get('/api/companies')
def companies(user=Depends(current_user)):
    with db.connection() as conn:
        if user['role']=='manager':rows=conn.execute('SELECT id,name,code,status FROM companies WHERE manager_id=?',(user['id'],))
        else:rows=conn.execute('SELECT c.id,c.name FROM companies c JOIN memberships m ON m.company_id=c.id WHERE m.rider_id=?',(user['id'],))
        return [dict(r) for r in rows]
@app.post('/api/companies/link')
def link_company(body:CompanyCode,user=Depends(current_user)):
    if user['role']!='rider':raise HTTPException(403,'Only riders can link companies')
    with db.connection() as conn:
        company=conn.execute('SELECT * FROM companies WHERE code=?',(body.code.strip().upper(),)).fetchone()
        if not company or company['status']!='approved':raise HTTPException(404,'Company code not found')
        conn.execute('INSERT OR IGNORE INTO memberships VALUES(?,?)',(user['id'],company['id']))
    return {'id':company['id'],'name':company['name']}

@app.get('/api/trips')
def trips(user=Depends(current_user)):
    with db.connection() as conn:
        if user['role']=='rider':rows=conn.execute('SELECT t.*,c.name company,u.public_rider_id FROM trips t LEFT JOIN companies c ON c.id=t.company_id JOIN users u ON u.id=t.rider_id WHERE t.rider_id=? ORDER BY t.rowid DESC',(user['id'],))
        else:rows=conn.execute('SELECT t.*,c.name company,u.name rider,u.public_rider_id FROM trips t JOIN companies c ON c.id=t.company_id JOIN users u ON u.id=t.rider_id WHERE c.manager_id=? ORDER BY t.rowid DESC',(user['id'],))
        return [dict(r) for r in rows]
@app.post('/api/trips',status_code=201)
def create_trip(body:TripCreate,user=Depends(current_user)):
    if user['role']!='rider':raise HTTPException(403,'Only riders can create their trips')
    with db.connection() as conn:
        if body.company_id and body.company_id not in scope(conn,user):raise HTTPException(403,'Link this company first')
        trip_id=uid()
        conn.execute('INSERT INTO trips(id,rider_id,company_id,pickup,destination,state,planned_route,speed_limit_kph,capture_transport,destination_latitude,destination_longitude) VALUES(?,?,?,?,?,?,?,?,?,?,?)',(trip_id,user['id'],body.company_id,body.pickup,body.destination,'planned',json.dumps(body.planned_route),body.speed_limit_kph,body.capture_transport,body.destination_latitude,body.destination_longitude))
        return trip_for(conn,trip_id,user)

@app.post('/api/trips/{trip_id}/route')
def prepare_route(trip_id:str,body:RouteRequest,user=Depends(current_user)):
    # Only the owner can prepare a route, and only before starting.
    with db.connection() as conn:
        trip=trip_for(conn,trip_id,user,True)
        if trip['state']!='planned':raise HTTPException(409,'Prepare the route before starting the trip')
        lat,lon=trip['destination_latitude'],trip['destination_longitude']
        if lat is None or lon is None:raise HTTPException(422,'Trip destination coordinates are required')
    # Do not keep a database write lock during the network request.
    try:
        result=calculate_route(body.start_latitude,body.start_longitude,lat,lon)
    except (RuntimeError,ValueError):
        raise HTTPException(503,'Unable to calculate route; try again')
    with db.connection() as conn:
        conn.execute('BEGIN IMMEDIATE')
        trip=trip_for(conn,trip_id,user,True)
        if trip['state']!='planned':raise HTTPException(409,'Trip is no longer planned')
        conn.execute('UPDATE trips SET planned_route=?,route_start_latitude=?,route_start_longitude=?,estimated_distance_m=?,estimated_duration_s=?,routing_provider=?,routing_profile=? WHERE id=?',(json.dumps(result['planned_route']),body.start_latitude,body.start_longitude,result['estimated_distance_m'],result['estimated_duration_s'],result['routing_provider'],result['routing_profile'],trip_id))
        return trip_for(conn,trip_id,user)

@app.post('/api/trips/{trip_id}/capture-transport')
def capture_transport(trip_id:str,body:CaptureTransport,user=Depends(current_user)):
    with db.connection() as conn:
        conn.execute('BEGIN IMMEDIATE')
        trip=trip_for(conn,trip_id,user,True)
        if trip['state']!='planned':raise HTTPException(409,'Choose capture transport before starting the trip')
        conn.execute('UPDATE trips SET capture_transport=? WHERE id=?',(body.capture_transport,trip_id))
        return trip_for(conn,trip_id,user)

@app.post('/api/trips/{trip_id}/start')
def start_trip(trip_id:str,body:TripStart|None=None,user=Depends(current_user)):
    global watch_trip
    with db.connection() as conn:
        conn.execute('BEGIN IMMEDIATE')
        trip=trip_for(conn,trip_id,user,True)
        if trip['state']!='planned':
            if body and body.started_at is not None and (body.started_at.tzinfo is None or body.started_at!=datetime.fromisoformat(trip['started_at'])):raise HTTPException(409,'Trip already started at a different time')
            if trip['capture_transport']=='usb' and trip['state']=='active':watch_trip=trip_id
            return trip
        timestamp=body.started_at if body and body.started_at else datetime.now(timezone.utc)
        if timestamp.tzinfo is None or timestamp.timestamp()>time.time()+30:raise HTTPException(422,'Trip start must be a timezone-aware time no more than 30 seconds in the future')
        if trip['capture_transport']=='usb' and conn.execute("SELECT id FROM trips WHERE state='active' AND capture_transport='usb'").fetchone():raise HTTPException(409,'The USB bench device is already recording another trip')
        try:conn.execute("UPDATE trips SET state='active',started_at=? WHERE id=?",(timestamp.isoformat(),trip_id))
        except sqlite3.IntegrityError:raise HTTPException(409,'Finish the active trip first')
        result=trip_for(conn,trip_id,user)
    if trip['capture_transport']=='usb':watch_trip=trip_id
    return result
@app.post('/api/trips/{trip_id}/finish')
def finish_trip(trip_id:str,body:TripFinish|None=None,user=Depends(current_user)):
    global watch_trip
    with db.connection() as conn:
        conn.execute('BEGIN IMMEDIATE')
        trip=trip_for(conn,trip_id,user,True)
        if trip['state']=='completed':
            if body and body.completed_at is not None and (body.completed_at.tzinfo is None or body.completed_at!=datetime.fromisoformat(trip['completed_at'])):raise HTTPException(409,'Trip already completed at a different time')
            return trip
        if trip['state']!='active':raise HTTPException(409,'Trip is not active')
        timestamp=body.completed_at if body and body.completed_at else datetime.now(timezone.utc)
        if timestamp.tzinfo is None or timestamp.timestamp()>time.time()+30 or timestamp<datetime.fromisoformat(trip['started_at']):raise HTTPException(422,'Trip completion time is invalid')
        latest=conn.execute('SELECT captured_at FROM samples WHERE trip_id=? ORDER BY id DESC LIMIT 1',(trip_id,)).fetchone()
        if latest and timestamp<datetime.fromisoformat(latest['captured_at']):raise HTTPException(422,'Completion precedes a recorded sample')
        conn.execute("UPDATE trips SET state='completed',completed_at=? WHERE id=?",(timestamp.isoformat(),trip_id))
        result=trip_for(conn,trip_id,user)
    if watch_trip==trip_id:watch_trip=None
    return result
@app.get('/api/trips/{trip_id}')
def trip_detail(trip_id:str,user=Depends(current_user)):
    with db.connection() as conn:
        trip=trip_for(conn,trip_id,user)
        samples=[dict(r) for r in conn.execute('SELECT * FROM (SELECT * FROM samples WHERE trip_id=? ORDER BY id DESC LIMIT 2000) ORDER BY id',(trip_id,))]
        for sample in samples:
            for key in ['external_gps','phone_gps','accel','gyro','linear_accel','motion_window']:
                if sample[key] is not None:sample[key]=json.loads(sample[key])
        events=[dict(r) for r in conn.execute("SELECT * FROM events WHERE trip_id=? AND kind IN ('Harsh Braking','Sudden Acceleration','Speeding','Route Deviation') ORDER BY captured_at",(trip_id,))]
    return {**trip,'samples':samples,'events':events}
@app.post('/api/trips/{trip_id}/samples')
def sample_batch(trip_id:str,body:list[Sample],user=Depends(current_user)):
    if len(body)>500:raise HTTPException(422,'At most 500 samples per batch')
    with db.connection() as conn:
        conn.execute('BEGIN IMMEDIATE')
        trip=trip_for(conn,trip_id,user,True)
        allowed={'usb':{'usb'},'ble':{'ble','phone'},'phone':{'phone'}}[trip['capture_transport']]
        if any(sample.source not in allowed for sample in body):raise HTTPException(422,'Sample source does not match trip capture transport')
        accepted=sum(ingest_in_transaction(conn,trip_id,s) for s in sorted(body,key=lambda sample:sample.captured_at))
        return {'accepted':accepted,'ignored':len(body)-accepted}
@app.get('/api/events')
def events(user=Depends(current_user)):
    with db.connection() as conn:
        if user['role']=='rider':rows=conn.execute("SELECT e.*,u.name rider,u.public_rider_id FROM events e JOIN users u ON u.id=e.rider_id WHERE e.rider_id=? AND e.kind IN ('Harsh Braking','Sudden Acceleration','Speeding','Route Deviation') ORDER BY e.captured_at DESC LIMIT 500",(user['id'],))
        else:rows=conn.execute("SELECT e.*,u.name rider,u.public_rider_id FROM events e JOIN trips t ON t.id=e.trip_id JOIN companies c ON c.id=t.company_id JOIN users u ON u.id=e.rider_id WHERE c.manager_id=? AND e.kind IN ('Harsh Braking','Sudden Acceleration','Speeding','Route Deviation') ORDER BY e.captured_at DESC LIMIT 500",(user['id'],))
        return [dict(r) for r in rows]
@app.get('/api/riders')
def riders(user=Depends(current_user)):
    if user['role']!='manager':raise HTTPException(403,'Manager access required')
    with db.connection() as conn:return [dict(r) for r in conn.execute('SELECT DISTINCT u.id,u.name,u.phone,u.email,u.public_rider_id FROM users u JOIN memberships m ON m.rider_id=u.id JOIN companies c ON c.id=m.company_id WHERE c.manager_id=?',(user['id'],))]

@app.get('/api/fleet/positions')
def fleet_positions(user=Depends(current_user)):
    if user['role']!='manager':raise HTTPException(403,'Manager access required')
    with db.connection() as conn:
        rows=conn.execute('''SELECT rider_id,name,public_rider_id,latitude,longitude,horizontal_accuracy_m,captured_at,position_source,trip_id,trip_state
          FROM (SELECT t.rider_id,u.name,u.public_rider_id,s.latitude,s.longitude,s.horizontal_accuracy_m,
            COALESCE(s.position_captured_at,s.captured_at) captured_at,s.position_source,s.trip_id,t.state trip_state,
            ROW_NUMBER() OVER(PARTITION BY t.rider_id ORDER BY CASE WHEN t.state='active' THEN 0 ELSE 1 END,s.id DESC) choice
            FROM samples s JOIN trips t ON t.id=s.trip_id JOIN companies c ON c.id=t.company_id JOIN users u ON u.id=t.rider_id
            WHERE c.manager_id=? AND s.fix_ok=1 AND s.latitude IS NOT NULL AND s.longitude IS NOT NULL)
          WHERE choice=1''',(user['id'],)).fetchall()
    positions=[]
    for row in rows:
        item=dict(row);item['age_s']=round(max(0,time.time()-datetime.fromisoformat(item['captured_at']).timestamp()),3)
        item['fresh']=item['trip_state']=='active' and item['age_s']<=10
        positions.append(item)
    return positions
@app.get('/api/analytics')
def analytics(user=Depends(current_user)):
    ts=trips(user);es=events(user)
    groups={};locations={}
    for e in es:
        key=(e['rider_id'],e['kind']);groups.setdefault(key,[]).append(e)
        if e['latitude'] is not None and e['longitude'] is not None:
            cell=(round(e['latitude'],3),round(e['longitude'],3));locations.setdefault(cell,[]).append(e)
    patterns=[{'id':'pattern_'+hashlib.sha256((k[0]+':'+k[1]).encode()).hexdigest()[:20],'rider_id':k[0],'rider':v[0]['rider'],'kind':k[1],'events':len(v),'trips':len({e['trip_id'] for e in v}),'event_ids':[e['id'] for e in v],'trip_ids':sorted({e['trip_id'] for e in v})} for k,v in groups.items() if len(v)>=3 and len({e['trip_id'] for e in v})>=2]
    hotspots=[{'latitude':k[0],'longitude':k[1],'events':len(v),'riders':len({e['rider_id'] for e in v})} for k,v in locations.items() if len(v)>=3 and len({e['rider_id'] for e in v})>=2]
    return {'trips':len(ts),'active_trips':sum(t['state']=='active' for t in ts),'events':len(es),'distance_km':round(sum(t['distance_m'] for t in ts)/1000,3),'patterns':patterns,'hotspots':hotspots,'method':'Prototype rules; thresholds need vehicle calibration and validation'}
@app.get('/api/reports.csv')
def report(user=Depends(current_user)):
    out=io.StringIO();writer=csv.writer(out);writer.writerow(['Trip','Pickup','Destination','State','Distance m'])
    for t in trips(user):
        def safe(value):
            value=str(value)
            return "'"+value if value.lstrip().startswith(('=','+','-','@')) else value
        writer.writerow([safe(t[k]) for k in ['id','pickup','destination','state','distance_m']])
    return Response(out.getvalue(),media_type='text/csv',headers={'Content-Disposition':'attachment; filename="mersad-trips.csv"'})

@app.get('/api/datasets')
def datasets(user=Depends(current_user)):
    return recording_data.manifest()

@app.get('/api/datasets/{dataset_id}/preview')
def dataset_preview(dataset_id:str,start_s:float|None=None,end_s:float|None=None,max_points:int=Query(default=2000,ge=100,le=5000),user=Depends(current_user)):
    return recording_data.preview(dataset_id,start_s,end_s,max_points)

@app.get('/api/datasets/{dataset_id}/download')
def dataset_download(dataset_id:str,user=Depends(current_user)):
    from fastapi.responses import FileResponse
    record=recording_data.dataset(dataset_id)
    path=recording_data.DATA_ROOT/record['cleaned_file']
    return FileResponse(path,media_type='application/gzip',filename=path.name)


@app.get('/api/me/preferences')
def preferences(user=Depends(current_user)):
    with db.connection() as conn:
        conn.execute('INSERT OR IGNORE INTO user_preferences(user_id) VALUES(?)',(user['id'],))
        row=conn.execute('SELECT * FROM user_preferences WHERE user_id=?',(user['id'],)).fetchone()
    return {'high_risk_alerts':bool(row['high_risk_alerts']),'daily_summary_email':bool(row['daily_summary_email']),'language':row['language'],'email_delivery_configured':False}

@app.patch('/api/me/preferences')
def update_preferences(body:Preferences,user=Depends(current_user)):
    values={k:v for k,v in body.model_dump(exclude_unset=True).items() if v is not None}
    with db.connection() as conn:
        conn.execute('INSERT OR IGNORE INTO user_preferences(user_id) VALUES(?)',(user['id'],))
        if values:conn.execute('UPDATE user_preferences SET '+','.join(k+'=?' for k in values)+' WHERE user_id=?',(*values.values(),user['id']))
    return preferences(user)

@app.post('/api/me/password')
def change_password(body:PasswordChange,request:Request,user=Depends(current_user)):
    if body.current_password==body.new_password:raise HTTPException(422,'Choose a different new password')
    current_token=hashlib.sha256(request.headers['Authorization'][7:].encode()).hexdigest()
    with db.connection() as conn:
        conn.execute('BEGIN IMMEDIATE')
        row=conn.execute('SELECT password_hash FROM users WHERE id=?',(user['id'],)).fetchone()
        old=row['password_hash']
        if not hmac.compare_digest(password_hash(body.current_password,old.split(':')[0]),old):raise HTTPException(403,'Current password is incorrect')
        conn.execute('UPDATE users SET password_hash=? WHERE id=?',(password_hash(body.new_password),user['id']))
        conn.execute('DELETE FROM biometric_credentials WHERE user_id=?',(user['id'],))
        conn.execute('DELETE FROM sessions WHERE user_id=? AND token_hash<>?',(user['id'],current_token))
    return {'ok':True,'other_sessions_revoked':True}

@app.get('/api/reports/export')
def export_report(format:str=Query(pattern='^(csv|pdf|xlsx)$'),type:str=Query(pattern='^(trips|riders|events|route_compliance|patterns|hotspots)$'),period:str=Query(default='last7',pattern='^(last7|last30|this_month)$'),rider_id:str|None=None,event_type:str|None=None,company_id:str|None=None,user=Depends(current_user)):
    report=report_exports.collect(user,type,period,rider_id,event_type,company_id)
    content={'csv':report_exports.csv_bytes,'xlsx':report_exports.xlsx_bytes,'pdf':report_exports.pdf_bytes}[format](report)
    mime={'csv':'text/csv; charset=utf-8','xlsx':'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet','pdf':'application/pdf'}[format]
    return Response(content,media_type=mime,headers={'Content-Disposition':f'attachment; filename="mersad-{type}-{period}.{format}"','Cache-Control':'no-store'})


@app.patch('/api/companies/{company_id}')
def update_company(company_id:str,body:CompanyProfile,user=Depends(current_user)):
    if user['role']!='manager':raise HTTPException(403,'Only the company manager can change its profile')
    with db.connection() as conn:
        if not conn.execute('SELECT id FROM companies WHERE id=? AND manager_id=?',(company_id,user['id'])).fetchone():raise HTTPException(404,'Company not found')
        conn.execute('UPDATE companies SET name=? WHERE id=?',(body.name,company_id))
        return dict(conn.execute('SELECT id,name,code FROM companies WHERE id=?',(company_id,)).fetchone())


@app.post('/api/auth/biometric/enroll',status_code=201)
def enroll_biometric(body:BiometricEnroll,user=Depends(current_user)):
    if user['role']!='rider':raise HTTPException(403,'Biometric sign in is available for rider accounts')
    secret=secrets.token_urlsafe(48);identifier=uid();expires=time.time()+30*86400
    with db.connection() as conn:
        conn.execute('BEGIN IMMEDIATE')
        stored=conn.execute('SELECT password_hash FROM users WHERE id=?',(user['id'],)).fetchone()[0]
        if not hmac.compare_digest(password_hash(body.current_password,stored.split(':')[0]),stored):raise HTTPException(403,'Current password is incorrect')
        conn.execute('DELETE FROM biometric_credentials WHERE user_id=? AND device_id=?',(user['id'],body.device_id))
        conn.execute('INSERT INTO biometric_credentials VALUES(?,?,?,?,?,?)',(identifier,user['id'],body.device_id,hashlib.sha256(secret.encode()).hexdigest(),expires,now()))
    return {'credential_id':identifier,'credential':secret,'expires_at':datetime.fromtimestamp(expires,timezone.utc).isoformat()}

@app.post('/api/auth/biometric/login')
def login_biometric(body:BiometricLogin):
    hashed=hashlib.sha256(body.credential.encode()).hexdigest()
    with db.connection() as conn:
        user=conn.execute("SELECT u.* FROM users u JOIN biometric_credentials b ON b.user_id=u.id WHERE b.credential_hash=? AND b.expires>? AND u.role='rider'",(hashed,time.time())).fetchone()
        if not user:raise HTTPException(401,'Biometric sign in expired or was revoked; sign in with your password')
        identifier=(body.identifier or '').strip()
        if identifier:
            match=(identifier.lower()==user['email'].lower()) if '@' in identifier else (identifier.upper()==user['public_rider_id']) if identifier.upper().startswith('MR') else (bool(normalize_phone(identifier)) and normalize_phone(identifier)==user['phone_normalized'])
            if not match:raise HTTPException(401,'Sign in with your password to enable biometrics for this account')
        return session(conn,user)

@app.post('/api/auth/biometric/revoke')
def revoke_biometric(body:BiometricRevoke,user=Depends(current_user)):
    if user['role']!='rider':raise HTTPException(403,'Biometric sign in is available for rider accounts')
    with db.connection() as conn:
        if body.credential_id:
            record=conn.execute('SELECT user_id FROM biometric_credentials WHERE id=?',(body.credential_id,)).fetchone()
            if record and record['user_id']!=user['id']:raise HTTPException(404,'Credential not found')
            conn.execute('DELETE FROM biometric_credentials WHERE id=? AND user_id=?',(body.credential_id,user['id']))
        else:conn.execute('DELETE FROM biometric_credentials WHERE user_id=?',(user['id'],))
    return {'ok':True}


@app.get('/api/reports/summary')
def report_summary(type:str=Query(pattern='^(trips|riders|events|route_compliance|patterns|hotspots)$'),period:str=Query(default='last7',pattern='^(last7|last30|this_month)$'),rider_id:str|None=None,event_type:str|None=None,company_id:str|None=None,user=Depends(current_user)):
    report=report_exports.collect(user,type,period,rider_id,event_type,company_id)
    return {'record_count':len(report['rows']),'event_counts':report['event_counts'],'period_start':report['start'],'period_end':report['end']}
