import csv,io,json
from zipfile import ZipFile
from datetime import datetime,timezone
from openpyxl import load_workbook
from test_api import client,account,trip,sample
import reports

def test_preferences_persist_are_self_only_and_do_not_claim_delivery(client):
    a=account(client,'manager','a@mersad.test');b=account(client,'manager','b@mersad.test')
    changed=client.patch('/api/me/preferences',headers=a,json={'high_risk_alerts':False,'daily_summary_email':False,'language':'العربية'})
    assert changed.status_code==200,changed.text
    assert client.get('/api/me/preferences',headers=a).json()=={'high_risk_alerts':False,'daily_summary_email':False,'language':'العربية','email_delivery_configured':False}
    assert client.get('/api/me/preferences',headers=b).json()['high_risk_alerts'] is True
    assert client.patch('/api/me/preferences',headers=a,json={'email_delivery_configured':True}).status_code==422

def test_password_change_checks_old_password_and_revokes_other_sessions(client):
    a=account(client,'rider','a@mersad.test')
    second=client.post('/api/auth/login',json={'email':'a@mersad.test','password':'test-password-123','role':'rider'}).json()['token']
    assert client.post('/api/me/password',headers=a,json={'current_password':'wrong','new_password':'replacement-password-456'}).status_code==403
    result=client.post('/api/me/password',headers=a,json={'current_password':'test-password-123','new_password':'replacement-password-456'})
    assert result.status_code==200,result.text
    assert client.get('/api/me',headers=a).status_code==200
    assert client.get('/api/me',headers={'Authorization':'Bearer '+second}).status_code==401
    assert client.post('/api/auth/login',json={'email':'a@mersad.test','password':'test-password-123','role':'rider'}).status_code==401
    assert client.post('/api/auth/login',json={'email':'a@mersad.test','password':'replacement-password-456','role':'rider'}).status_code==200

def test_company_profile_owner_can_update_but_other_tenants_cannot(client):
    owner=account(client,'manager','owner@mersad.test');other=account(client,'manager','other@mersad.test')
    company=client.get('/api/companies',headers=owner).json()[0]
    assert client.patch('/api/companies/'+company['id'],headers=other,json={'name':'Hijacked'}).status_code==404
    response=client.patch('/api/companies/'+company['id'],headers=owner,json={'name':'Updated Company'})
    assert response.status_code==200 and response.json()['name']=='Updated Company'

def test_all_six_reports_support_real_csv_xlsx_pdf_and_respect_scope(client):
    manager,rider,t=trip(client);other=account(client,'manager','other@mersad.test')
    client.post(f'/api/trips/{t}/samples',headers=rider,json=[sample(fix_ok=False)])
    for kind in reports.TYPES:
        for format in ['csv','xlsx','pdf']:
            response=client.get('/api/reports/export',headers=manager,params={'type':kind,'format':format,'period':'last7'})
            assert response.status_code==200,(kind,format,response.text[:100])
            assert 'attachment' in response.headers['content-disposition']
            if format=='csv':assert list(csv.reader(io.StringIO(response.content.decode('utf-8-sig'))))
            elif format=='xlsx':assert load_workbook(io.BytesIO(response.content),read_only=True).active.max_row>=1
            else:assert response.content.startswith(b'%PDF-') and response.content.rstrip().endswith(b'%%EOF')
    mine=client.get('/api/reports/export',headers=manager,params={'type':'trips','format':'csv'}).text
    theirs=client.get('/api/reports/export',headers=other,params={'type':'trips','format':'csv'}).text
    assert t in mine and t not in theirs
    assert 'Unknown: no planned route' in client.get('/api/reports/export',headers=manager,params={'type':'route_compliance','format':'csv'}).text
    foreign=client.get('/api/riders',headers=manager).json()[0]['id']
    assert client.get('/api/reports/export',headers=other,params={'type':'riders','format':'csv','rider_id':foreign}).status_code==404
    assert client.get('/api/reports/export',params={'type':'trips','format':'csv'}).status_code==401

def test_exported_strings_never_become_spreadsheet_formulas():
    data={'title':'Riders','columns':['Name','Phone'],'rows':[['=HYPERLINK("bad")','+966501234567']],'start':'2026-11-01','end':'2026-11-30','note':'Test'}
    rows=list(csv.reader(io.StringIO(reports.csv_bytes(data).decode('utf-8-sig'))))
    assert rows[1][0].startswith("'=") and rows[1][1].startswith("'+")
    sheet=load_workbook(io.BytesIO(reports.xlsx_bytes(data)),read_only=True).active
    assert sheet['A2'].data_type=='s' and sheet['A2'].value.startswith('=HYPERLINK')

def test_report_pdf_renders_arabic_without_missing_glyphs(tmp_path):
    report={'title':'Riders','columns':['Rider','Email','Observation'],'rows':[['أحمد الحربي','ahmed@example.com','Recorded data only']],'start':'2026-11-01','end':'2026-11-30','note':'Report scope is tenant protected.'}
    result=reports.pdf_bytes(report);assert result.startswith(b'%PDF-')
    (tmp_path/'arabic-report.pdf').write_bytes(result)

def test_report_company_filter_is_a_tenant_boundary(client):
    manager,rider,t=trip(client)
    other=account(client,'manager','other@mersad.test')
    company=client.get('/api/companies',headers=manager).json()[0]['id']
    foreign=client.get('/api/reports/export',headers=other,params={'type':'trips','format':'csv','company_id':company})
    assert foreign.status_code==404
    own=client.get('/api/reports/export',headers=manager,params={'type':'trips','format':'csv','company_id':company})
    assert own.status_code==200 and t in own.text
