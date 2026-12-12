import json,sqlite3
from datetime import datetime,timedelta,timezone
import pytest
from test_api import client,account,trip
from models import Sample,GPSReading
from location import select_location
import db,app

BASE=datetime.now(timezone.utc)-timedelta(seconds=20)
def gps(at,accuracy=5,speed=10,**extra):
    return {'captured_at':at.isoformat(),'fix_ok':True,'latitude':21.54,'longitude':39.20,'horizontal_accuracy_m':accuracy,'speed_mps':speed,**extra}
def row(second,external=None,phone=None,**extra):
    at=BASE+timedelta(seconds=second)
    return {'captured_at':at.isoformat(),'device_ms':second*1000,'source':'usb','external_gps':external,'phone_gps':phone,**extra}

def test_quality_hysteresis_stale_future_and_no_averaging():
    a=Sample(**row(0,gps(BASE,8),gps(BASE,12,latitude=22)))
    assert select_location(a).position_source=='external_gps'
    assert a.latitude==21.54
    b=Sample(**row(1,gps(BASE+timedelta(seconds=1),10),gps(BASE+timedelta(seconds=1),8)))
    assert select_location(b,'external_gps').position_source=='external_gps'
    c=Sample(**row(2,gps(BASE+timedelta(seconds=2),20),gps(BASE+timedelta(seconds=2),3)))
    assert select_location(c,'external_gps').position_source=='phone_gps'
    stale=Sample(**row(6,gps(BASE,2),gps(BASE+timedelta(seconds=6),12)))
    assert select_location(stale,'external_gps').position_source=='phone_gps'
    future=Sample(**row(0,gps(BASE+timedelta(seconds=2),1),None))
    assert not select_location(future).fix_ok
    unknown=Sample(**row(0,gps(BASE,None),None))
    assert not select_location(unknown).fix_ok

def test_source_change_does_not_create_braking_or_distance(client):
    _,rider,t=trip(client)
    rows=[row(0,gps(BASE,5,20),gps(BASE,15,20)),
          row(1,gps(BASE+timedelta(seconds=1),20,20),gps(BASE+timedelta(seconds=1),3,1,latitude=22)),
          row(2,gps(BASE+timedelta(seconds=2),20,20),gps(BASE+timedelta(seconds=2),3,5,latitude=22))]
    result=client.post(f'/api/trips/{t}/samples',headers=rider,json=rows)
    assert result.status_code==200,result.text
    assert result.json()['accepted']==3
    detail=client.get(f'/api/trips/{t}',headers=rider).json()
    assert [s['position_source'] for s in detail['samples']]==['external_gps','phone_gps','phone_gps']
    assert detail['samples'][1]['external_gps']['speed_mps']==20
    assert detail['samples'][1]['phone_gps']['speed_mps']==1
    assert detail['distance_m']==0
    assert [e['kind'] for e in detail['events']]==['Sudden Acceleration']

def test_same_gps_timestamp_and_uncertain_speed_do_not_create_events(client):
    _,rider,t=trip(client)
    rows=[row(0,gps(BASE,5,20)),row(1,gps(BASE,5,1)),row(2,gps(BASE+timedelta(seconds=2),5,40,speed_accuracy_mps=8))]
    assert client.post(f'/api/trips/{t}/samples',headers=rider,json=rows).json()['accepted']==3
    detail=client.get(f'/api/trips/{t}',headers=rider).json()
    assert detail['events']==[]
    assert detail['samples'][-1]['speed_mps'] is None
    assert detail['distance_m']==0

def test_device_reboot_does_not_collide_or_create_speed_event(client):
    _,rider,t=trip(client)
    rows=[row(0,gps(BASE,5,20),boot_id='boot1',device_ms=1000),row(1,gps(BASE+timedelta(seconds=1),5,1),boot_id='boot2',device_ms=1000)]
    assert client.post(f'/api/trips/{t}/samples',headers=rider,json=rows).json()['accepted']==2
    assert client.get('/api/events',headers=rider).json()==[]

def test_speeding_needs_explicit_limit_and_invalid_gps_cannot_speed(client):
    rider=account(client,'rider','rider@example.com')
    t=client.post('/api/trips',headers=rider,json={'pickup':'A','destination':'B','capture_transport':'ble','speed_limit_kph':60}).json()['id']
    assert client.post(f'/api/trips/{t}/start',headers=rider,json={'started_at':(BASE-timedelta(seconds=1)).isoformat()}).status_code==200
    assert client.post(f'/api/trips/{t}/samples',headers=rider,json=[row(0,gps(BASE,5,20),source='ble')]).json()['accepted']==1
    events=client.get('/api/events',headers=rider).json()
    assert events[0]['kind']=='Speeding'
    assert json.loads(events[0]['evidence'])['configured_limit_kph']==60
    assert client.post(f'/api/trips/{t}/samples',headers=rider,json=[row(1,gps(BASE+timedelta(seconds=1),5,50),source='usb')]).status_code==422

def test_transport_selection_and_offline_timestamps(client):
    rider=account(client,'rider','rider@example.com')
    t=client.post('/api/trips',headers=rider,json={'pickup':'A','destination':'B'}).json()['id']
    assert client.post(f'/api/trips/{t}/capture-transport',headers=rider,json={'capture_transport':'phone'}).status_code==200
    assert client.post(f'/api/trips/{t}/start',headers=rider,json={'started_at':(BASE-timedelta(seconds=1)).isoformat()}).status_code==200
    assert client.post(f'/api/trips/{t}/capture-transport',headers=rider,json={'capture_transport':'usb'}).status_code==409
    assert client.post(f'/api/trips/{t}/samples',headers=rider,json=[row(0,None,gps(BASE),source='phone')]).json()['accepted']==1
    assert client.post(f'/api/trips/{t}/finish',headers=rider,json={'completed_at':(BASE+timedelta(seconds=1)).isoformat()}).status_code==200
    detail=client.get(f'/api/trips/{t}',headers=rider).json()
    assert datetime.fromisoformat(detail['completed_at'])-datetime.fromisoformat(detail['started_at'])==timedelta(seconds=2)
    assert detail['samples'][0]['captured_at']==BASE.isoformat()

def test_migration_preserves_v1_samples(tmp_path,monkeypatch):
    path=tmp_path/'v1.sqlite3';monkeypatch.setattr(db,'DATABASE',path)
    # Use current table definitions with only v1 columns, then let initialize migrate.
    schema=(db.ROOT/'database'/'schema.sql').read_text()
    schema=schema.replace(", speed_limit_kph REAL,\n capture_transport TEXT NOT NULL DEFAULT 'usb' CHECK(capture_transport IN ('usb','ble','phone'))",'')
    schema=schema.replace(" boot_id TEXT NOT NULL DEFAULT 'legacy',external_gps TEXT,phone_gps TEXT,position_source TEXT,\n position_captured_at TEXT,speed_accuracy_mps REAL,sensor_age_ms INTEGER,clock_uncertainty_ms REAL,motion_window TEXT,\n UNIQUE(trip_id,source,boot_id,device_ms)"," UNIQUE(trip_id,source,device_ms)")
    with sqlite3.connect(path) as conn:
        conn.executescript(schema)
        conn.execute('INSERT INTO users(id,name,email,phone,role,password_hash,created_at) VALUES(?,?,?,?,?,?,?)',('u','Rider','x@y.com','','rider','hash',BASE.isoformat()))
        conn.execute('INSERT INTO trips(id,rider_id,pickup,destination,state,started_at) VALUES(?,?,?,?,?,?)',('t','u','A','B','active',BASE.isoformat()))
        conn.execute('INSERT INTO samples(trip_id,captured_at,received_at,device_ms,source,fix_ok,latitude,longitude) VALUES(?,?,?,?,?,?,?,?)',('t',BASE.isoformat(),BASE.isoformat(),1000,'usb',1,21.54,39.2))
    db.initialize()
    with db.connection() as conn:
        record=dict(conn.execute('SELECT * FROM samples').fetchone())
        assert record['latitude']==21.54 and record['position_source']=='external_gps'
        assert record['boot_id']=='legacy'
        assert conn.execute('PRAGMA user_version').fetchone()[0]==9

def test_timezone_and_nan_validation():
    from pydantic import ValidationError
    with pytest.raises(ValidationError):Sample(**row(0,gps(BASE.replace(tzinfo=None))))
    with pytest.raises(ValidationError):Sample(**row(0,gps(BASE,accuracy=float('nan'))))

def test_start_finish_retries_are_idempotent(client):
    rider=account(client,'rider','rider@example.com')
    t=client.post('/api/trips',headers=rider,json={'pickup':'A','destination':'B'}).json()['id']
    begin={'started_at':BASE.isoformat()};end={'completed_at':(BASE+timedelta(seconds=5)).isoformat()}
    first=client.post(f'/api/trips/{t}/start',headers=rider,json=begin)
    retry=client.post(f'/api/trips/{t}/start',headers=rider,json=begin)
    assert first.status_code==retry.status_code==200
    assert first.json()['started_at']==retry.json()['started_at']==BASE.isoformat()
    first=client.post(f'/api/trips/{t}/finish',headers=rider,json=end)
    retry=client.post(f'/api/trips/{t}/finish',headers=rider,json=end)
    assert first.status_code==retry.status_code==200
    assert first.json()['completed_at']==retry.json()['completed_at']
    assert client.post(f'/api/trips/{t}/start',headers=rider,json=begin).json()['state']=='completed'

def test_batch_is_atomic_and_old_frames_are_ignored(client):
    _,rider,t=trip(client)
    future=datetime.now(timezone.utc)+timedelta(hours=1)
    invalid=[row(0,gps(BASE)),row(1,gps(future),captured_at=future.isoformat())]
    assert client.post(f'/api/trips/{t}/samples',headers=rider,json=invalid).status_code==422
    assert client.get(f'/api/trips/{t}',headers=rider).json()['samples']==[]
    assert client.post(f'/api/trips/{t}/samples',headers=rider,json=[row(2,gps(BASE+timedelta(seconds=2)))]).json()['accepted']==1
    result=client.post(f'/api/trips/{t}/samples',headers=rider,json=[row(1,gps(BASE+timedelta(seconds=1))),row(3,gps(BASE+timedelta(seconds=3)))])
    assert result.json()=={'accepted':1,'ignored':1}
    assert len(client.get(f'/api/trips/{t}',headers=rider).json()['samples'])==2

def window(**extra):
    return {'start_ms':1000,'end_ms':2000,'sample_count':50,'peak_mps2':6,'gyro_peak_radps':0.2,'over_threshold_ms':250,'rms_mps2':3,**extra}

def test_motion_window_preserves_between_snapshot_event_and_occurrence_time(client):
    _,rider,t=trip(client)
    data=row(0,None,None,device_ms=2250,accel=[0,0,9.81],linear_accel=[0,0,0],motion_window=window())
    result=client.post(f'/api/trips/{t}/samples',headers=rider,json=[data])
    assert result.status_code==200,result.text
    detail=client.get(f'/api/trips/{t}',headers=rider).json()
    assert detail['samples'][0]['motion_window']['peak_mps2']==6
    event=detail['events'][0]
    assert event['kind']=='Potential Motion Event'
    assert datetime.fromisoformat(event['captured_at'])==BASE-timedelta(milliseconds=250)
    assert event['latitude'] is None
    evidence=json.loads(event['evidence'])
    assert evidence['minimum_sample_count']==20 and not evidence['calibrated_for_vehicle']

@pytest.mark.parametrize('changes',[
    {'sample_count':19},{'over_threshold_ms':199},{'peak_mps2':4,'rms_mps2':3},
    {'end_ms':1500,'over_threshold_ms':250},
])
def test_incomplete_or_short_motion_windows_do_not_trigger(changes):
    from analysis import classify
    data=Sample(**row(0,None,None,device_ms=2250,motion_window=window(**changes)))
    assert classify(data,None,[])==[]

def test_snapshot_and_stale_window_cannot_trigger():
    from analysis import classify
    assert classify(Sample(**row(0,None,None,linear_accel=[8,0,0],accel=[0,0,9.81])),None,[])==[]
    assert classify(Sample(**row(0,None,None,device_ms=5001,motion_window=window())),None,[])==[]

@pytest.mark.parametrize('changes',[
    {'peak_mps2':float('nan')},{'rms_mps2':7},{'over_threshold_ms':1001},
    {'end_ms':999},{'sample_count':-1},
])
def test_motion_window_invalid_evidence_rejected(changes):
    from pydantic import ValidationError
    with pytest.raises(ValidationError):Sample(**row(0,None,None,motion_window=window(**changes)))

def test_motion_window_uptime_wrap():
    from analysis import classify
    data=Sample(**row(0,None,None,device_ms=250,motion_window=window(start_ms=4294966296,end_ms=0)))
    assert classify(data,None,[])[0][1]['window_age_ms']==250

@pytest.mark.parametrize('valid_time,expected_source',[ (True,'gps_utc'),(False,'receipt_age') ])
def test_usb_adapter_preserves_hardware_epoch_or_explicit_fallback(client,monkeypatch,valid_time,expected_source):
    _,rider,t=trip(client)
    app.watch_trip=t
    receipt=BASE+timedelta(seconds=1)
    status={'ms':2000,'boot_id':'hardware','fix_ok':True,'pvt_age_ms':200,'latitude':21.54,'longitude':39.2,
            'horizontal_accuracy_m':4,'speed_mps':10,'gps_time_valid':valid_time,'gps_utc':BASE.isoformat(),'gps_time_accuracy_ms':0.2}
    app.consume_status(status,receipt)
    data=client.get(f'/api/trips/{t}',headers=rider).json()['samples'][0]['external_gps']
    assert data['time_source']==expected_source
    expected=BASE if valid_time else receipt-timedelta(milliseconds=200)
    assert datetime.fromisoformat(data['captured_at'])==expected
    assert data['time_accuracy_ms']==(0.2 if valid_time else None)

def test_invalid_hardware_epoch_falls_back_and_invalid_accuracy_rejected(client):
    _,rider,t=trip(client)
    app.watch_trip=t
    app.consume_status({'ms':2000,'fix_ok':False,'gps_time_valid':True,'gps_utc':'not-a-date','pvt_age_ms':-1},BASE)
    data=client.get(f'/api/trips/{t}',headers=rider).json()['samples'][0]['external_gps']
    assert data['time_source']=='receipt_age'
    from pydantic import ValidationError
    with pytest.raises(ValidationError):GPSReading(captured_at=BASE,time_accuracy_ms=float('inf'))

def test_motion_window_before_trip_start_is_not_attributed(client):
    rider=account(client,'rider','rider@example.com')
    t=client.post('/api/trips',headers=rider,json={'pickup':'A','destination':'B','capture_transport':'usb'}).json()['id']
    client.post(f'/api/trips/{t}/start',headers=rider,json={'started_at':BASE.isoformat()})
    data=row(0,None,None,device_ms=2250,motion_window=window())
    assert client.post(f'/api/trips/{t}/samples',headers=rider,json=[data]).json()['accepted']==1
    assert client.get(f'/api/trips/{t}',headers=rider).json()['events']==[]
