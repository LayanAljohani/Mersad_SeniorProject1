"""Isolated unit tests for app.register() using mocks.

The real register() method is called directly. No FastAPI server, HTTP client,
SQLite database, Supabase connection, or real session creation is used.
Database responses, password hashing, ID/time generation, and session creation
are replaced with controlled test doubles.
"""
import sqlite3
from unittest.mock import MagicMock

import pytest
from fastapi import HTTPException

import app
from models import Register

APPROVED_CODE = "MRS-APPROVED"
PENDING_CODE = "MRS-PENDING"

BASE_DATA = {
    "name": "Rider One",
    "email": "rider1@mersad.test",
    "phone": "0501234567",
    "password": "Password123",
    "role": "rider",
    "company_code": APPROVED_CODE,
    "national_id": "1234567890",
    "driving_license": "DL1234567",
}


def cursor_with(row=None):
    cursor = MagicMock()
    cursor.fetchone.return_value = row
    return cursor


def arrange_register_mocks(
    monkeypatch,
    *,
    company=None,
    existing=None,
    duplicate_email=False,
):
    """Arrange mocked dependencies and return the connection/session mocks."""
    existing = existing or {}
    conn = MagicMock(name="mock_db_connection")

    def execute_side_effect(sql, params=()):
        normalized_sql = " ".join(sql.split()).lower()

        if normalized_sql.startswith("select * from companies where code="):
            return cursor_with(company)

        if "where public_rider_id=?" in normalized_sql:
            return cursor_with(existing.get("public_rider_id"))

        if "where phone_normalized=?" in normalized_sql:
            return cursor_with(existing.get("phone"))

        if "where national_id=?" in normalized_sql:
            return cursor_with(existing.get("national_id"))

        if "upper(trim(driving_license))" in normalized_sql:
            return cursor_with(existing.get("driving_license"))

        if normalized_sql.startswith("insert into users") and duplicate_email:
            raise sqlite3.IntegrityError("UNIQUE constraint failed: users.email")

        return cursor_with()

    conn.execute.side_effect = execute_side_effect

    # db.connection() is replaced by a mocked context manager.
    connection_context = MagicMock(name="mock_connection_context")
    connection_context.__enter__.return_value = conn
    connection_context.__exit__.return_value = False
    monkeypatch.setattr(app.db, "connection", lambda: connection_context)

    # These helpers are not the target of this unit test.
    monkeypatch.setattr(app, "uid", lambda: "test-rider-id")
    monkeypatch.setattr(app, "now", lambda: "2026-12-12T00:00:00+00:00")
    monkeypatch.setattr(app, "password_hash", lambda password: "mock-password-hash")
    monkeypatch.setattr(app.secrets, "token_hex", lambda length: "ABC123")

    session_mock = MagicMock(
        name="mock_session",
        return_value={"token": "mock-session-token", "user": {"id": "test-rider-id"}},
    )
    monkeypatch.setattr(app, "session", session_mock)

    return conn, session_mock


def make_rider(**changes):
    data = dict(BASE_DATA)
    data.update(changes)
    return Register(**data)


def executed_sql(conn):
    return [" ".join(args.args[0].split()).lower() for args in conn.execute.call_args_list]


def assert_no_account_inserted(conn):
    assert not any(sql.startswith("insert into users") for sql in executed_sql(conn))
    assert not any(sql.startswith("insert into memberships") for sql in executed_sql(conn))


# TC1 — Base choice: approved company and all unique rider details.
def test_tc1_valid_rider_registration(monkeypatch):
    conn, session_mock = arrange_register_mocks(
        monkeypatch,
        company={"id": "company-1", "status": "approved"},
    )

    result = app.register(make_rider())

    assert result["token"] == "mock-session-token"
    assert result["user"]["id"] == "test-rider-id"
    sql = executed_sql(conn)
    assert any(statement.startswith("insert into users") for statement in sql)
    assert any(statement.startswith("insert into memberships") for statement in sql)
    session_mock.assert_called_once()
    inserted_user = next(
        args.args[1]
        for args in conn.execute.call_args_list
        if args.args[0].lstrip().lower().startswith("insert into users")
    )
    assert inserted_user[0] == "test-rider-id"
    assert inserted_user[4] == "rider"
    assert inserted_user[5] == "mock-password-hash"
    assert inserted_user[-1] == "MRABC123"


# TC2 — C1: company code is missing.
def test_tc2_missing_company_code(monkeypatch):
    conn, session_mock = arrange_register_mocks(monkeypatch)

    with pytest.raises(HTTPException) as error:
        app.register(make_rider(company_code=None))

    assert error.value.status_code == 422
    assert error.value.detail == "Company code is required"
    assert_no_account_inserted(conn)
    session_mock.assert_not_called()


# TC3 — C1: company code is unknown.
def test_tc3_unknown_company_code(monkeypatch):
    conn, session_mock = arrange_register_mocks(monkeypatch, company=None)

    with pytest.raises(HTTPException) as error:
        app.register(make_rider(company_code="NOT-A-CODE"))

    assert error.value.status_code == 404
    assert error.value.detail == "Company code not found"
    assert_no_account_inserted(conn)
    session_mock.assert_not_called()


# TC4 — C1: company exists but is not approved.
def test_tc4_company_not_approved(monkeypatch):
    conn, session_mock = arrange_register_mocks(
        monkeypatch,
        company={"id": "company-2", "status": "pending"},
    )

    with pytest.raises(HTTPException) as error:
        app.register(make_rider(company_code=PENDING_CODE))

    assert error.value.status_code == 404
    assert error.value.detail == "Company code not found"
    assert_no_account_inserted(conn)
    session_mock.assert_not_called()


# TC5 — C2: phone number is already registered.
def test_tc5_duplicate_phone(monkeypatch):
    conn, session_mock = arrange_register_mocks(
        monkeypatch,
        company={"id": "company-1", "status": "approved"},
        existing={"phone": {"id": "existing-rider"}},
    )

    with pytest.raises(HTTPException) as error:
        app.register(make_rider())

    assert error.value.status_code == 409
    assert error.value.detail == "This phone number is already registered"
    assert_no_account_inserted(conn)
    session_mock.assert_not_called()


# TC6 — C3: National ID / Iqama is already registered.
def test_tc6_duplicate_national_id(monkeypatch):
    conn, session_mock = arrange_register_mocks(
        monkeypatch,
        company={"id": "company-1", "status": "approved"},
        existing={"national_id": {"id": "existing-rider"}},
    )

    with pytest.raises(HTTPException) as error:
        app.register(make_rider())

    assert error.value.status_code == 409
    assert error.value.detail == "This National ID / Iqama number is already registered"
    assert_no_account_inserted(conn)
    session_mock.assert_not_called()


# TC7 — C4: driving license is already registered.
def test_tc7_duplicate_driving_license(monkeypatch):
    conn, session_mock = arrange_register_mocks(
        monkeypatch,
        company={"id": "company-1", "status": "approved"},
        existing={"driving_license": {"id": "existing-rider"}},
    )

    with pytest.raises(HTTPException) as error:
        app.register(make_rider())

    assert error.value.status_code == 409
    assert error.value.detail == "This driving license number is already registered"
    assert_no_account_inserted(conn)
    session_mock.assert_not_called()


# TC8 — C5: email uniqueness is enforced by the database constraint.
def test_tc8_duplicate_email(monkeypatch):
    conn, session_mock = arrange_register_mocks(
        monkeypatch,
        company={"id": "company-1", "status": "approved"},
        duplicate_email=True,
    )

    with pytest.raises(HTTPException) as error:
        app.register(make_rider())

    assert error.value.status_code == 409
    assert error.value.detail == "An account with this email already exists"
    assert any(
        statement.startswith("insert into users")
        for statement in executed_sql(conn)
    )
    assert not any(
        statement.startswith("insert into memberships")
        for statement in executed_sql(conn)
    )
    session_mock.assert_not_called()