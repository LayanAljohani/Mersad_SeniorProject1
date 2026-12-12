import os
os.environ['MERSAD_SERIAL_DISABLED']='1'
import pytest
from datetime import datetime,timedelta,timezone
from fastapi.testclient import TestClient
import app,db

@pytest.fixture
def client(tmp_path,monkeypatch):
    monkeypatch.setenv('MERSAD_TEST_AUTO_APPROVE_COMPANIES','1')
    monkeypatch.setattr(db,'DATABASE',tmp_path/'test.sqlite3')
    monkeypatch.setattr(app,'watch_trip',None)
    with TestClient(app.app) as c:yield c

def account(c,role,email):
    r=c.post('/api/auth/register',json={'name':role.title(),'email':email,'password':'test-password-123','role':role})
    assert r.status_code==201,r.text
    return {'Authorization':'Bearer '+r.json()['token']}

def trip(c):
    manager=account(c,'manager','manager@example.com');rider=account(c,'rider','rider@example.com')
    company=c.get('/api/companies',headers=manager).json()[0]
    assert c.post('/api/companies/link',headers=rider,json={'code':company['code']}).status_code==200
    r=c.post('/api/trips',headers=rider,json={'pickup':'A','destination':'B','company_id':company['id'],'capture_transport':'usb'})
    assert r.status_code==201,r.text
    ident=r.json()['id'];assert c.post(f'/api/trips/{ident}/start',headers=rider,json={'started_at':(datetime.now(timezone.utc)-timedelta(minutes=1)).isoformat()}).status_code==200
    return manager,rider,ident

def sample(ms=1000,**overrides):
    return {'captured_at':(datetime.now(timezone.utc)-timedelta(seconds=10)+timedelta(milliseconds=ms)).isoformat(),'device_ms':ms,'fix_ok':True,'latitude':21.54,'longitude':39.2,'horizontal_accuracy_m':5,'speed_mps':10,**overrides}

def test_auth_company_trip_persistence_and_tenant_isolation(client):
    manager,rider,t=trip(client)
    other=account(client,'manager','other@example.com')
    assert client.get(f'/api/trips/{t}',headers=other).status_code==404
    assert client.get('/api/trips',headers=other).json()==[]
    assert len(client.get('/api/trips',headers=manager).json())==1
    assert len(client.get('/api/riders',headers=manager).json())==1
    assert client.get('/api/riders',headers=rider).status_code==403
    assert client.post(f'/api/trips/{t}/finish',headers=manager).status_code==404
    assert client.post(f'/api/trips/{t}/finish',headers=rider).status_code==200
    assert client.get('/api/trips',headers=rider).json()[0]['state']=='completed'

def test_braking_acceleration_speed_and_duplicate_samples(client):
    manager,rider,t=trip(client)
    start=datetime.now(timezone.utc)-timedelta(seconds=10)
    rows=[sample(1000,captured_at=start.isoformat(),speed_mps=15),sample(2000,captured_at=(start+timedelta(seconds=1)).isoformat(),speed_mps=10),sample(3000,captured_at=(start+timedelta(seconds=2)).isoformat(),speed_mps=14)]
    result=client.post(f'/api/trips/{t}/samples',headers=rider,json=rows)
    assert result.status_code==200,result.text
    assert result.json()['accepted']==3
    es=client.get('/api/events',headers=manager).json()
    assert {e['kind'] for e in es}=={'Harsh Braking','Sudden Acceleration'}
    assert client.post(f'/api/trips/{t}/samples',headers=rider,json=rows).json()['accepted']==0
    detail=client.get(f'/api/trips/{t}',headers=rider).json()
    assert len(detail['samples'])==3

def test_invalid_gps_is_not_a_position_and_gravity_is_not_braking(client):
    _,rider,t=trip(client)
    rows=[sample(1000,fix_ok=False,accel=[0,0,9.81]),sample(2000,fix_ok=False,accel=[0,0,9.81])]
    assert client.post(f'/api/trips/{t}/samples',headers=rider,json=rows).json()['accepted']==2
    detail=client.get(f'/api/trips/{t}',headers=rider).json()
    assert all(s['latitude'] is None and s['speed_mps'] is None for s in detail['samples'])
    assert detail['events']==[]
    assert detail['distance_m']==0

def test_poor_accuracy_and_time_gap_do_not_create_braking(client):
    _,rider,t=trip(client)
    start=datetime.now(timezone.utc)-timedelta(seconds=20)
    rows=[sample(1000,captured_at=start.isoformat(),speed_mps=20,horizontal_accuracy_m=45),sample(2000,captured_at=(start+timedelta(seconds=1)).isoformat(),speed_mps=1),sample(12000,captured_at=(start+timedelta(seconds=11)).isoformat(),speed_mps=30)]
    assert client.post(f'/api/trips/{t}/samples',headers=rider,json=rows).json()['accepted']==3
    assert client.get('/api/events',headers=rider).json()==[]

def test_access_validation_and_session_logout(client):
    assert client.get('/api/trips').status_code==401
    rider=account(client,'rider','rider@example.com')
    assert client.post('/api/auth/login',json={'email':'rider@example.com','password':'wrong','role':'rider'}).status_code==401
    assert client.post('/api/auth/login',json={'email':'rider@example.com','password':'test-password-123','role':'manager'}).status_code==401
    assert client.post('/api/trips',headers=rider,json={'pickup':'A','destination':'B','planned_route':[[999,0]]}).status_code==422
    assert client.post('/api/auth/logout',headers=rider).status_code==200
    assert client.get('/api/me',headers=rider).status_code==401

def test_one_active_trip_and_csv_formula_escaping(client):
    _,rider,t=trip(client)
    second=client.post('/api/trips',headers=rider,json={'pickup':'=1+1','destination':'B'}).json()['id']
    assert client.post(f'/api/trips/{second}/start',headers=rider).status_code==409
    assert "'=1+1" in client.get('/api/reports.csv',headers=rider).text

def test_pattern_ids_resolve_same_name_riders_and_remain_stable(client):
    manager=account(client,'manager','manager@pattern.test')
    company=client.get('/api/companies',headers=manager).json()[0]
    expected=[]
    for index in range(2):
        rider=account(client,'rider',f'rider{index}@pattern.test')
        user=client.get('/api/me',headers=rider).json();expected.append(user['id'])
        client.post('/api/companies/link',headers=rider,json={'code':company['code']})
        trips=[]
        for number in range(2):
            trips.append(client.post('/api/trips',headers=rider,json={'pickup':'A','destination':'B','company_id':company['id']}).json()['id'])
        with db.connection() as conn:
            for number in range(3):
                conn.execute('INSERT INTO events(id,trip_id,rider_id,kind,severity,captured_at,evidence) VALUES(?,?,?,?,?,?,?)',(f'pattern-test-{index}-{number}',trips[number%2],user['id'],'Harsh Braking','review',datetime.now(timezone.utc).isoformat(),'{}'))
    first=client.get('/api/analytics',headers=manager).json()['patterns']
    second=client.get('/api/analytics',headers=manager).json()['patterns']
    assert len(first)==2 and first==second
    assert {r['rider_id'] for r in first}==set(expected)
    assert len({r['id'] for r in first})==2
    assert len({r['rider'] for r in first})==1
    assert all(len(r['event_ids'])==3 and len(r['trip_ids'])==2 for r in first)
