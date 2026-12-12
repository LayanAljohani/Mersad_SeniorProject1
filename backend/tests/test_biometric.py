import hashlib,time
from test_api import client,account
import db

def enroll(client,headers,device='iphone-test-device'):
    return client.post('/api/auth/biometric/enroll',headers=headers,json={'current_password':'test-password-123','device_id':device})

def test_biometric_enrollment_password_recheck_hashed_storage_and_login(client):
    rider=account(client,'rider','rider@example.com')
    assert client.post('/api/auth/biometric/enroll',headers=rider,json={'current_password':'wrong','device_id':'iphone-test-device'}).status_code==403
    result=enroll(client,rider);assert result.status_code==201,result.text
    secret=result.json()['credential']
    with db.connection() as conn:
        stored=conn.execute('SELECT * FROM biometric_credentials').fetchone()
        assert stored['credential_hash']==hashlib.sha256(secret.encode()).hexdigest() and secret not in dict(stored).values()
    user=client.get('/api/me',headers=rider).json();assert 'credential' not in user and 'credential_hash' not in user
    signed=client.post('/api/auth/biometric/login',json={'credential':secret,'role':'rider','identifier':user['public_rider_id']})
    assert signed.status_code==200 and signed.json()['user']['id']==user['id']
    assert client.post('/api/auth/biometric/login',json={'credential':secret,'role':'rider','identifier':'someoneelse@example.com'}).status_code==401
    assert client.post('/api/auth/biometric/login',json={'credential':secret,'role':'manager'}).status_code==422

def test_biometric_credentials_survive_normal_logout_but_expire(client):
    rider=account(client,'rider','rider@example.com');secret=enroll(client,rider).json()['credential']
    client.post('/api/auth/logout',headers=rider)
    assert client.post('/api/auth/biometric/login',json={'credential':secret}).status_code==200
    with db.connection() as conn:conn.execute('UPDATE biometric_credentials SET expires=?',(time.time()-1,))
    assert client.post('/api/auth/biometric/login',json={'credential':secret}).status_code==401

def test_biometric_rotate_revoke_and_tenant_boundaries(client):
    a=account(client,'rider','a@example.com');b=account(client,'rider','b@example.com');manager=account(client,'manager','manager@example.com')
    assert enroll(client,manager).status_code==403
    old=enroll(client,a).json();new=enroll(client,a).json()
    assert client.post('/api/auth/biometric/login',json={'credential':old['credential']}).status_code==401
    assert client.post('/api/auth/biometric/revoke',headers=b,json={'credential_id':new['credential_id']}).status_code==404
    assert client.post('/api/auth/biometric/login',json={'credential':new['credential']}).status_code==200
    assert client.post('/api/auth/biometric/revoke',headers=a,json={'credential_id':new['credential_id']}).status_code==200
    assert client.post('/api/auth/biometric/login',json={'credential':new['credential']}).status_code==401

def test_password_change_revokes_biometric_credentials(client):
    rider=account(client,'rider','rider@example.com');secret=enroll(client,rider).json()['credential']
    assert client.post('/api/me/password',headers=rider,json={'current_password':'test-password-123','new_password':'replacement-password-456'}).status_code==200
    assert client.post('/api/auth/biometric/login',json={'credential':secret}).status_code==401
