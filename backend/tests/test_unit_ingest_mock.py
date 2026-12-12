import json
import sqlite3
from datetime import datetime, timedelta, timezone
from unittest.mock import Mock

import pytest
from fastapi import HTTPException
import app
from models import Sample

TRIP = 'trip-1'
RIDER = 'rider-1'
NOW = datetime(2026, 12, 12, 12, tzinfo=timezone.utc)
START = NOW - timedelta(minutes=2)
CAPTURE = NOW - timedelta(seconds=5)


def sample_at(at=CAPTURE, source='ble', **kwargs):
    data = dict(captured_at=at, device_ms=1000, source=source,
                fix_ok=True, latitude=21.5, longitude=39.2,
                position_captured_at=at, horizontal_accuracy_m=5,
                position_source='external_gps', accel=(0, 0, 9.81),
                gyro=(0, 0, 0), linear_accel=(0, 0, 0))
    data.update(kwargs)
    return Sample(**data)


def arrange(monkeypatch, sample, *, active=True, previous=None,
            insert_error=False, delta=0, events=(), recent=None):
    trip = dict(id=TRIP, rider_id=RIDER, capture_transport='ble',
                started_at=START.isoformat(), planned_route='[]',
                speed_limit_kph=60)
    current = dict(id=2, captured_at=sample.captured_at.isoformat())
    conn = Mock()
    writes = []
    inserted = False
    recent = recent or {}

    def execute(sql, params=()):
        nonlocal inserted
        cursor = Mock()
        if sql == "SELECT * FROM trips WHERE id=? AND state='active'":
            assert params == (TRIP,)
            cursor.fetchone.return_value = trip if active else None
        elif sql == 'SELECT * FROM samples WHERE trip_id=? ORDER BY id DESC LIMIT 1':
            assert params == (TRIP,)
            cursor.fetchone.return_value = current if inserted else previous
        elif sql.startswith('SELECT * FROM samples WHERE trip_id=? AND track_action IN'):
            assert params == (TRIP,)
            cursor.fetchone.return_value = previous
        elif sql.startswith('INSERT INTO samples('):
            assert params[:2] == (TRIP, sample.captured_at.isoformat())
            assert params[4] == sample.source
            assert json.loads(params[10]) == list(sample.accel)
            assert json.loads(params[11]) == list(sample.gyro)
            assert json.loads(params[12]) == list(sample.linear_accel)
            if insert_error:
                raise sqlite3.IntegrityError('Mock insert conflict')
            inserted = True
            writes.append(('sample', params))
        elif sql == 'UPDATE samples SET track_action=?,track_distance_m=? WHERE id=?':
            writes.append(('track', params))
        elif sql == 'UPDATE trips SET distance_m=distance_m+? WHERE id=?':
            writes.append(('distance', params))
        elif sql.startswith('SELECT captured_at FROM events WHERE trip_id=? AND kind=?'):
            assert params[0] == TRIP
            at = recent.get(params[1])
            cursor.fetchone.return_value = (at.isoformat(),) if at else None
        elif sql.startswith('INSERT INTO events('):
            writes.append(('event', params))
        else:
            pytest.fail(f'Unexpected SQL: {sql}')
        return cursor

    conn.execute.side_effect = execute
    select = Mock(return_value=sample)
    track = Mock(return_value=('move' if delta else 'hold', delta))
    classify = Mock(return_value=events)
    monkeypatch.setattr(app, 'select_location', select)
    monkeypatch.setattr(app, 'track_step', track)
    monkeypatch.setattr(app, 'classify', classify)
    monkeypatch.setattr(app, 'now', lambda: NOW.isoformat())
    monkeypatch.setattr(app, 'time', Mock(time=Mock(return_value=NOW.timestamp())))
    monkeypatch.setattr(app, 'uid', lambda: 'event-1')
    monkeypatch.setattr(app.db, 'connection', Mock(side_effect=AssertionError('Real database forbidden')))
    return conn, writes, select, track, classify


def previous_at(at):
    return dict(id=1, captured_at=at.isoformat(), position_source='external_gps')


def assert_rejected(sample, arranged):
    conn, writes, select, track, classify = arranged
    assert app.ingest_in_transaction(conn, TRIP, sample) is False
    assert writes == []
    track.assert_not_called()
    classify.assert_not_called()
    return select


# TC1: Accept sample, update distance and save a valid event with GPS.
def test_tc1_valid_sample_and_event(monkeypatch):
    sample = sample_at()
    previous = previous_at(CAPTURE - timedelta(seconds=1))
    evidence = {'event_captured_at': CAPTURE.isoformat()}
    conn, writes, select, track, classify = arrange(
        monkeypatch, sample, previous=previous, delta=12,
        events=[('Harsh Braking', evidence)])
    assert app.ingest_in_transaction(conn, TRIP, sample) is True
    assert [kind for kind, _ in writes] == ['sample', 'track', 'distance', 'event']
    assert writes[1][1] == ('move', 12, 2)
    assert writes[2][1] == (12, TRIP)
    assert writes[3][1] == ('event-1', TRIP, RIDER, 'Harsh Braking', 'review',
                            CAPTURE.isoformat(), 21.5, 39.2, json.dumps(evidence))
    select.assert_called_once_with(sample, 'external_gps')
    classify.assert_called_once_with(sample, previous, [], 60)


# TC2: No active trip.
def test_tc2_no_active_trip(monkeypatch):
    sample = sample_at()
    assert_rejected(sample, arrange(monkeypatch, sample, active=False)).assert_not_called()


# TC3: Source not allowed for a BLE trip.
def test_tc3_invalid_source(monkeypatch):
    sample = sample_at(source='usb')
    assert_rejected(sample, arrange(monkeypatch, sample)).assert_not_called()


# TC4: Duplicate or older sample.
def test_tc4_duplicate_sample(monkeypatch):
    sample = sample_at()
    assert_rejected(sample, arrange(monkeypatch, sample,
                    previous=previous_at(CAPTURE))).assert_not_called()


# TC5: Sample captured before trip start.
def test_tc5_sample_before_start(monkeypatch):
    sample = sample_at(START - timedelta(seconds=1))
    assert_rejected(sample, arrange(monkeypatch, sample)).assert_not_called()


# TC6: Future timestamp.
def test_tc6_future_sample(monkeypatch):
    sample = sample_at(NOW + timedelta(seconds=31))
    conn, writes, select, track, classify = arrange(monkeypatch, sample)
    with pytest.raises(HTTPException) as error:
        app.ingest_in_transaction(conn, TRIP, sample)
    assert error.value.status_code == 422
    assert error.value.detail == 'Sample timestamp is in the future'
    assert writes == []
    select.assert_not_called()
    track.assert_not_called()
    classify.assert_not_called()


# TC7: Sample insertion raises IntegrityError.
def test_tc7_insert_conflict(monkeypatch):
    sample = sample_at()
    select = assert_rejected(sample, arrange(monkeypatch, sample, insert_error=True))
    select.assert_called_once_with(sample, None)


# TC8: No distance increment; filter events and omit invalid event coordinates.
def test_tc8_event_filtering(monkeypatch):
    sample = sample_at(horizontal_accuracy_m=40)
    evidence = {'event_captured_at': CAPTURE.isoformat()}
    events = [('Unsupported Event', evidence),
              ('Harsh Braking', {'event_captured_at': (START-timedelta(seconds=1)).isoformat()}),
              ('Speeding', evidence), ('Sudden Acceleration', evidence)]
    conn, writes, select, track, classify = arrange(
        monkeypatch, sample, events=events,
        recent={'Speeding': CAPTURE-timedelta(seconds=5)})
    assert app.ingest_in_transaction(conn, TRIP, sample) is True
    assert [kind for kind, _ in writes] == ['sample', 'track', 'event']
    assert writes[1][1] == ('hold', 0, 2)
    assert writes[2][1] == ('event-1', TRIP, RIDER, 'Sudden Acceleration', 'review',
                            CAPTURE.isoformat(), None, None, json.dumps(evidence))
    classify.assert_called_once_with(sample, None, [], 60)