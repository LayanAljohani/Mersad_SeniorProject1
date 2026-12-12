import sqlite3
from pathlib import Path
from test_api import client,account
import db

def register(client,role='rider',email='rider@mersad.test',phone='0501234567',**extra):
    return client.post('/api/auth/register',json={'name':'Account Owner','email':email,'password':'Password123','phone':phone,'role':role,**extra})

def test_identity_metadata_roundtrip_self_only_and_no_verification_claim(client):
    result=register(client,national_id='1234567890',driving_license='DL1234567')
    assert result.status_code==201,result.text
    user=result.json()['user'];token={'Authorization':'Bearer '+result.json()['token']}
    assert user['phone']=='+966501234567' and user['national_id']=='1234567890'
    assert len(user['public_rider_id'])==8
    me=client.get('/api/me',headers=token).json();assert me['driving_license']=='DL1234567'
    update=client.patch('/api/me',headers=token,json={'name':'Updated Owner','national_id':'2234567890'})
    assert update.status_code==200 and update.json()['phone']=='+966501234567'
    assert update.json()['national_id']=='2234567890'
    assert 'verified' not in update.json()
    manager=account(client,'manager','manager@mersad.test')
    company=client.get('/api/companies',headers=manager).json()[0]
    client.post('/api/companies/link',headers=token,json={'code':company['code']})
    rows=client.get('/api/riders',headers=manager).json()
    assert rows and all('national_id' not in r and 'driving_license' not in r for r in rows)
    assert client.get('/api/me',headers=manager).json()['national_id'] is None

def test_phone_and_public_rider_id_login_and_duplicates(client):
    result=register(client);user=result.json()['user']
    for identifier in ['0501234567','+966 50 123 4567','00966501234567',user['public_rider_id'].lower(),'rider@mersad.test']:
        response=client.post('/api/auth/login',json={'email':identifier,'password':'Password123','role':'rider'})
        assert response.status_code==200,(identifier,response.text)
        assert response.json()['user']['id']==user['id']
    assert register(client,email='other@mersad.test',phone='+966501234567').status_code==409
    wrong=client.post('/api/auth/login',json={'identifier':user['public_rider_id'],'password':'wrong','role':'rider'})
    assert wrong.status_code==401

def test_manager_company_name_and_registration_remain_private(client):
    result=register(client,role='manager',commercial_registration='1234567890',company_name='Registered Delivery Co')
    assert result.status_code==201,result.text
    token={'Authorization':'Bearer '+result.json()['token']}
    assert result.json()['user']['name']=='Account Owner'
    company=client.get('/api/companies',headers=token).json()[0]
    assert company['name']=='Registered Delivery Co' and 'commercial_registration' not in company
    assert client.get('/api/me',headers=token).json()['commercial_registration']=='1234567890'

def test_invalid_identity_and_phone_rejected_without_writing(client):
    assert register(client,national_id='123').status_code==422
    assert register(client,phone='not-a-phone').status_code==422
    assert register(client,commercial_registration='1234567890').status_code==422
    assert register(client,role='manager',driving_license='ABCD').status_code==422

def test_migrate_legacy_user_and_duplicate_phones_without_account_loss(client):
    a=register(client).json()['user']
    b=register(client,email='second@mersad.test',phone='0507654321').json()['user']
    with db.connection() as conn:
        conn.execute('UPDATE users SET public_rider_id=NULL,phone=? WHERE id=?',('+966501234567',b['id']))
    db.initialize()
    with db.connection() as conn:
        records=conn.execute('SELECT * FROM users').fetchall()
        assert len(records)==2 and len({r['public_rider_id'] for r in records})==2
        assert conn.execute('PRAGMA user_version').fetchone()[0]==9
    # Legacy duplicates are retained, but an ambiguous phone cannot sign in as either owner.
    response=client.post('/api/auth/login',json={'email':'0501234567','password':'Password123','role':'rider'})
    assert response.status_code==401
    assert client.post('/api/auth/login',json={'email':'rider@mersad.test','password':'Password123','role':'rider'}).status_code==200

def test_profile_email_edit_validated_and_unique(client):
    created=register(client)
    headers={'Authorization':'Bearer '+created.json()['token']}
    assert client.patch('/api/me',headers=headers,json={'name':'Account Owner','email':'NEW@mersad.test'}).json()['email']=='new@mersad.test'
    assert client.post('/api/auth/login',json={'email':'new@mersad.test','password':'Password123','role':'rider'}).status_code==200
    assert client.patch('/api/me',headers=headers,json={'name':'Account Owner','email':'invalid'}).status_code==422
    account(client,'rider','taken@mersad.test')
    assert client.patch('/api/me',headers=headers,json={'name':'Account Owner','email':'taken@mersad.test'}).status_code==409

def test_company_rider_and_trip_public_display_id_matches_self_without_other_tenant_exposure(client):
    from test_api import trip
    manager,rider,t=trip(client)
    me=client.get('/api/me',headers=rider).json();public_id=me['public_rider_id']
    assert public_id.startswith('MR') and len(public_id)==8 and public_id!=me['id']
    rows=client.get('/api/riders',headers=manager).json()
    assert rows[0]['id']==me['id'] and rows[0]['public_rider_id']==public_id
    assert not any(k in rows[0] for k in ['national_id','driving_license','avatar_base64'])
    for response in [client.get('/api/trips',headers=manager).json()[0],client.get('/api/trips',headers=rider).json()[0],client.get('/api/trips/'+t,headers=manager).json()]:
        assert response['rider_id']==me['id'] and response['public_rider_id']==public_id
    other=account(client,'manager','other-display-id@mersad.test')
    assert client.get('/api/riders',headers=other).json()==[]
    assert client.get('/api/trips',headers=other).json()==[]
    assert client.get('/api/trips/'+t,headers=other).status_code==404
