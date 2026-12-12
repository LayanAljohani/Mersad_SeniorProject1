import os,sys,json,sqlite3,subprocess,pathlib
ROOT=pathlib.Path(__file__).resolve().parents[1]
def run(db):
    env={**os.environ,'MERSAD_DATABASE':str(db),'MERSAD_SERIAL_DISABLED':'1','MERSAD_IMU_PROFILE':'baseline'}
    return subprocess.run([sys.executable,'seed_demo_data.py'],cwd=ROOT,env=env,capture_output=True,text=True,check=True).stdout
def counts(db):
    with sqlite3.connect(db) as c:return [c.execute(f'select count(*) from {t}').fetchone()[0] for t in ('users','companies','memberships','trips','samples','events')]
def test_seed_and_scope(tmp_path,monkeypatch):
    database=tmp_path/'demo.sqlite3';run(database);first=counts(database);run(database);assert counts(database)==first
    with sqlite3.connect(database) as c:
        assert first[:4]==[8,3,6,23]
        assert c.execute('pragma integrity_check').fetchone()[0]=='ok'
        assert c.execute('pragma foreign_key_check').fetchall()==[]
        assert c.execute('select count(*) from trips t left join memberships m on m.rider_id=t.rider_id and m.company_id=t.company_id where m.rider_id is null').fetchone()[0]==0
        assert c.execute("select count(*) from trips where state='planned'").fetchone()[0]==6
        assert c.execute("select count(*) from trips t where state='completed' and not exists(select 1 from events e where e.trip_id=t.id)").fetchone()[0]==5
        manifest=json.loads((ROOT/'demo_data/trip_provenance.json').read_text());assert len(manifest)==17
        for trip in manifest:
            assert {r[0] for r in c.execute('select kind from events where trip_id=?',(trip['trip_id'],))}==set(trip['expected'])
        audit=json.loads((ROOT/'demo_data/selection_audit.json').read_text());assert len(audit)==72 and sum(r['selected_for_demo'] for r in audit)==9
        assert all(r['eligible_for_speed_replay'] for r in audit if r['selected_for_demo'])
        assert dict(c.execute('select kind,count(*) from events group by kind'))=={'Harsh Braking':5,'Sudden Acceleration':5,'Speeding':1,'Route Deviation':2}
        assert {r[0] for r in c.execute('select distinct kind from events')}=={'Harsh Braking','Sudden Acceleration','Speeding','Route Deviation'}
        for ev, in c.execute('select evidence from events'):
            e=json.loads(ev);assert e['demo']['simulated_trip'] is True and e['demo']['location_basis']=='simulated_route'
            if e['demo']['evidence_basis']=='recorded_speed_resampled_1hz':
                assert abs((e['demo']['source_speed_after_mps']-e['demo']['source_speed_before_mps'])-e['acceleration_mps2'])<0.02
                assert e['demo']['source_label'] in ('AA','DA')
        assert c.execute('select count(*) from samples').fetchone()[0]==10916
        assert sum(r.get('kind')=='processed_research_imu_assumed_x' for r in manifest)==4
        research_events=[]
        for kind,ev in c.execute('select kind,evidence from events'):
            e=json.loads(ev)
            if e['demo']['evidence_basis']=='processed_research_imu_assumed_x':
                assert e['source']=='imu_directional_window'
                assert e['demo']['source_axis_verified'] is False
                assert e['demo']['source_excerpt_s'][0]<=e['demo']['source_second']<e['demo']['source_excerpt_s'][1]
                research_events.append((e['demo']['dataset_session'],kind))
        assert sorted(research_events)==sorted([('mmc2_01','Harsh Braking'),('mmc2_02','Sudden Acceleration'),('mmc2_06','Sudden Acceleration'),('mat_imu_lc','Harsh Braking')])
        assert len(json.loads((ROOT/'demo_data/research_selection_audit.json').read_text()))==5
    os.environ['MERSAD_SERIAL_DISABLED']='1' 
    import app,db
    from fastapi.testclient import TestClient
    monkeypatch.setattr(db,'DATABASE',database)
    with TestClient(app.app) as client:
        def login(email,role):
            r=client.post('/api/auth/login',json={'email':email,'role':role,'password':'MersadDemo#2026'});assert r.status_code==200,r.text
            return {'Authorization':'Bearer '+r.json()['token']}
        keeta=login('manager.keeta@mersad.local','manager');jahez=login('manager.jahez@mersad.local','manager')
        def trips(h):
            r=client.get('/api/trips',headers=h);assert r.status_code==200,r.text;return r.json()
        hunger=login('manager.hungerstation@mersad.local','manager')
        kt,jt,ht=trips(keeta),trips(jahez),trips(hunger);assert kt and jt and ht
        assert {t['company'] for t in ht}=={'HungerStation (Demo)'}
        for h,own,code,n in [(keeta,kt,'MRS-KEETA',6),(jahez,jt,'MRS-JAHEZ',3),(hunger,ht,'MRS-HUNGER',4)]:
            co=client.get('/api/companies',headers=h);assert co.status_code==200 and len(co.json())==1 and co.json()[0]['code']==code
            es=client.get('/api/events',headers=h);assert es.status_code==200 and len(es.json())==n and {e['trip_id'] for e in es.json()}<={t['id'] for t in own}
            rs=client.get('/api/riders',headers=h);assert rs.status_code==200 and len(rs.json())==2
            for other in [kt,jt,ht]:
                if other is not own: assert client.get('/api/trips/'+other[0]['id'],headers=h).status_code==404
        assert {t['company'] for t in kt}=={'Keeta (Demo)'} and {t['company'] for t in jt}=={'Jahez (Demo)'}
        assert client.get('/api/trips/'+jt[0]['id'],headers=keeta).status_code==404
        assert client.get('/api/trips/'+kt[0]['id'],headers=jahez).status_code==404
        for i in range(1,6):
            h=login(f'demo.rider{i}@mersad.local','rider');ts=trips(h)
            assert {t['state'] for t in ts}=={'planned','completed'}
            cs=client.get('/api/companies',headers=h);assert cs.status_code==200
            assert {t['company_id'] for t in ts}<={c['id'] for c in cs.json()}
            assert len(cs.json())==(2 if i==5 else 1)
            for t in ts:
                if t['state']=='completed':
                    d=client.get('/api/trips/'+t['id'],headers=h);assert d.status_code==200;assert d.json()['samples']
        h=login('demo.rider1@mersad.local','rider');assert client.get('/api/trips/'+jt[0]['id'],headers=h).status_code==404
