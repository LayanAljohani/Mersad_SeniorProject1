from test_api import client,account,trip,sample
import db
from company_review import approve_company

def pending_manager(client,monkeypatch):
    monkeypatch.delenv('MERSAD_TEST_AUTO_APPROVE_COMPANIES',raising=False)
    r=client.post('/api/auth/register',json={'name':'Manager Pending','company_name':'Pending Delivery','email':'pending@mersad.test','password':'Password123','role':'manager'})
    assert r.status_code==201,r.text
    assert r.json()['user']['company_status']=='pending'
    assert 'code' not in r.json()['user']
    headers={'Authorization':'Bearer '+r.json()['token']}
    with db.connection() as conn:company=dict(conn.execute('SELECT * FROM companies WHERE manager_id=?',(r.json()['user']['id'],)).fetchone())
    return headers,company

def test_new_manager_pending_server_blocks_workspace_and_code_join(client,monkeypatch):
    manager,company=pending_manager(client,monkeypatch)
    assert client.get('/api/me',headers=manager).json()['company_status']=='pending'
    for path in ['/api/companies','/api/trips','/api/riders','/api/events','/api/analytics','/api/fleet/positions','/api/reports/export?type=trips&format=csv','/api/reports/summary?type=trips']:
        assert client.get(path,headers=manager).status_code==403,path
    rider=account(client,'rider','rider@mersad.test')
    assert client.post('/api/companies/link',headers=rider,json={'code':company['code']}).status_code==404
    assert client.patch('/api/companies/'+company['id'],headers=manager,json={'name':'New Name'}).status_code==403
    forged=client.post('/api/auth/register',json={'name':'Fake Approval','email':'fake@mersad.test','password':'Password123','role':'manager','company_status':'approved'})
    assert forged.status_code==422

def test_operator_approval_audit_survives_restart_without_fake_email(client,monkeypatch):
    manager,company=pending_manager(client,monkeypatch)
    result=approve_company(company['id'],'Internal account review completed for project bench test')
    assert result['status']=='approved'
    db.initialize()
    assert client.get('/api/me',headers=manager).json()['company_status']=='approved'
    assert client.get('/api/companies',headers=manager).json()[0]['code']==company['code']
    rider=account(client,'rider','rider@mersad.test')
    assert client.post('/api/companies/link',headers=rider,json={'code':company['code']}).status_code==200
    assert client.get('/api/me/preferences',headers=manager).json()['email_delivery_configured'] is False
    with db.connection() as conn:
        assert conn.execute('SELECT COUNT(*) FROM company_reviews WHERE company_id=?',(company['id'],)).fetchone()[0]==1
    approve_company(company['id'],'Repeated internal operator approval is idempotent')
    with db.connection() as conn:assert conn.execute('SELECT COUNT(*) FROM company_reviews').fetchone()[0]==1

def test_legacy_companies_migrate_approved(client):
    manager=account(client,'manager','existing@mersad.test')
    assert client.get('/api/me',headers=manager).json()['company_status']=='approved'
    with db.connection() as conn:
        conn.execute('ALTER TABLE companies DROP COLUMN approved_at')
        conn.execute('ALTER TABLE companies DROP COLUMN status')
        conn.execute('PRAGMA user_version=7')
    db.initialize()
    assert client.get('/api/me',headers=manager).json()['company_status']=='approved'
    assert client.get('/api/companies',headers=manager).status_code==200

def test_report_summary_identical_export_filters_and_tenant_scope(client):
    manager,rider,t=trip(client)
    rows=[sample(1000,speed_mps=15),sample(2000,speed_mps=10)]
    from datetime import datetime,timedelta,timezone
    at=datetime.now(timezone.utc)-timedelta(seconds=10)
    rows[0]['captured_at']=at.isoformat();rows[1]['captured_at']=(at+timedelta(seconds=1)).isoformat()
    assert client.post(f'/api/trips/{t}/samples',headers=rider,json=rows).json()['accepted']==2
    summary=client.get('/api/reports/summary?type=events&event_type=Harsh%20Braking',headers=manager).json()
    assert summary['record_count']==1 and summary['event_counts']=={'Harsh Braking':1}
    other=account(client,'manager','other@mersad.test')
    assert client.get('/api/reports/summary?type=events',headers=other).json()['record_count']==0
    assert client.get('/api/reports/summary?type=events&rider_id=outside',headers=manager).status_code==404
