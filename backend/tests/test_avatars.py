import base64,io
from PIL import Image
from test_api import client,trip
import db

def picture():
    output=io.BytesIO();Image.new('RGB',(80,80),'purple').save(output,format='PNG');return base64.b64encode(output.getvalue()).decode()

def test_avatar_self_only_normalized_persisted_and_never_in_company_exports(client):
    manager,rider,t=trip(client)
    result=client.patch('/api/me',headers=rider,json={'name':'Rider','avatar_base64':picture()})
    assert result.status_code==200,result.text
    avatar=result.json()['avatar_base64'];raw=base64.b64decode(avatar);assert raw.startswith(b'\xff\xd8\xff')
    with Image.open(io.BytesIO(raw)) as image:assert image.format=='JPEG' and image.size==(80,80) and not image.getexif()
    db.initialize();assert client.get('/api/me',headers=rider).json()['avatar_base64']==avatar
    assert client.patch('/api/me',headers=rider,json={'name':'Updated Rider'}).json()['avatar_base64']==avatar
    for path in ['/api/riders','/api/companies','/api/trips','/api/events','/api/fleet/positions','/api/analytics','/api/reports/export?type=riders&format=csv']:
        response=client.get(path,headers=manager);assert response.status_code==200
        assert avatar not in response.text and 'avatar_base64' not in response.text,path
    assert client.get('/api/me',headers=manager).json()['avatar_base64'] is None
    assert client.patch('/api/me',headers=rider,json={'name':'Rider','avatar_base64':None}).json()['avatar_base64'] is None

def test_invalid_or_oversized_avatar_rejected_atomically_and_cannot_edit_other_owner(client):
    manager,rider,t=trip(client)
    original=client.get('/api/me',headers=rider).json();valid=picture()
    assert client.patch('/api/me',headers=rider,json={'name':'Rider','avatar_base64':valid}).status_code==200
    canonical=client.get('/api/me',headers=rider).json()['avatar_base64']
    for bad in ['not base64',base64.b64encode(b'\xff\xd8\xffnot-jpeg').decode(),base64.b64encode(b'A'*(200*1024+1)).decode()]:
        result=client.patch('/api/me',headers=rider,json={'name':'Unsaved Name','avatar_base64':bad});assert result.status_code==422
        saved=client.get('/api/me',headers=rider).json();assert saved['name']=='Rider' and saved['avatar_base64']==canonical
    assert client.patch('/api/me',headers=manager,json={'name':'Manager','user_id':original['id'],'avatar_base64':valid}).status_code==422
    assert client.get('/api/me',headers=manager).json()['avatar_base64'] is None
