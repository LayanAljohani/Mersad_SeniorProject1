import csv,gzip,io,json,math,os,hashlib
from pathlib import Path
from zipfile import ZipFile
from test_api import client,account,trip
from test_dual_gps import BASE,row,gps
import datasets

def test_all_sources_reconciled_and_normalized_without_axis_guessing():
    manifest=datasets.manifest()
    assert len(manifest['datasets'])==11
    assert manifest['total_normalized_rows']==1140201
    assert manifest['event_detection_validation_available'] is False
    for record in manifest['datasets']:
        q=record['quality']
        assert q['source_rows']==q['normalized_rows']+q['malformed_rows']+q['non_sensor_xml_rows']+q['nonfinite_rows']
        assert q['non_sensor_xml_rows']==15
        assert q['malformed_rows']==q['nonfinite_rows']==q['duplicate_timestamps']==q['backward_timestamps']==0
        assert q['leading_all_zero_rows']==24
        original_root=Path(os.environ.get('MERSAD_TEST_ORIGINAL_DATA_DIR',datasets.DATA_ROOT/'originals'))
        archive=original_root/record['source_archive']
        assert hashlib.sha256(archive.read_bytes()).hexdigest()==record['source_sha256']
        with ZipFile(archive) as z,z.open(record['source_entry']) as f:
            source=csv.reader(io.TextIOWrapper(f,encoding='cp1252'),delimiter='\t');next(source)
            for _ in range(1001):expected=next(source)
        expected=list(map(float,expected[:7]))
        with gzip.open(datasets.DATA_ROOT/record['cleaned_file'],'rt') as f:
            clean=csv.DictReader(f)
            first=next(clean);assert first['startup_zero']=='1'
            for _ in range(1000):actual=next(clean)
        actual_numbers=[float(actual[k]) for k in ['time_s','ax_mps2','ay_mps2','az_mps2','gx_radps','gy_radps','gz_radps']]
        assert actual_numbers[:4]==expected[:4]
        for actual_value,source_value in zip(actual_numbers[4:],expected[4:]):assert abs(actual_value-math.radians(source_value))<1e-9

def test_replay_is_authenticated_bounded_and_preserves_peak_envelope(client):
    assert client.get('/api/datasets').status_code==401
    headers=account(client,'manager','manager@example.com')
    manifest=client.get('/api/datasets',headers=headers).json()
    record=next(v for v in manifest['datasets'] if v['id']=='much-degraded-track')
    result=client.get(f"/api/datasets/{record['id']}/preview?max_points=100",headers=headers)
    assert result.status_code==200,result.text
    value=result.json()
    assert len(value['points'])<=100
    assert abs(max(p['accel_norm_max_mps2'] for p in value['points'])-record['acceleration_norm_mps2']['maximum'])<1e-9
    assert value['method']['validated_classifier'] is False
    assert all(p['validated_event'] is False for p in value['candidate_windows'])
    assert client.get('/api/datasets/unknown/preview',headers=headers).status_code==404
    assert client.get(f"/api/datasets/{record['id']}/preview?start_s=10&end_s=1",headers=headers).status_code==422

def test_fleet_positions_are_valid_only_and_tenant_scoped(client):
    manager,rider,t=trip(client)
    other=account(client,'manager','other@example.com')
    assert client.get('/api/fleet/positions',headers=rider).status_code==403
    assert client.get('/api/fleet/positions',headers=manager).json()==[]
    assert client.post(f'/api/trips/{t}/samples',headers=rider,json=[row(0,gps(BASE,5))]).json()['accepted']==1
    positions=client.get('/api/fleet/positions',headers=manager).json()
    assert len(positions)==1 and positions[0]['latitude']==21.54
    assert positions[0]['position_source']=='external_gps' and positions[0]['age_s']>=0
    assert client.get('/api/fleet/positions',headers=other).json()==[]
