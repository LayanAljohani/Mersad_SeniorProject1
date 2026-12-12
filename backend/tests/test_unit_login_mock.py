"""Isolated unit tests for app.login() using mocks."""

from unittest.mock import MagicMock

import pytest
from fastapi import HTTPException

import app
from models import Login


EMAIL = "rider1@mersad.test"
PHONE = "0501234567"
RIDER_ID = "MRABC123"
PASSWORD = "Password123"

# Use the application's actual password hashing function.
SALT = "0123456789abcdef0123456789abcdef"

RIDER_ROW = {
    "id": "rider-001",
    "name": "Rider One",
    "email": EMAIL,
    "phone": PHONE,
    "phone_normalized": app.normalize_phone(PHONE),
    "public_rider_id": RIDER_ID,
    "role": "rider",
    "password_hash": app.password_hash(PASSWORD, SALT),
}


def cursor_with(rows=None):
    cursor = MagicMock()
    cursor.fetchall.return_value = rows or []
    return cursor


def arrange_login_mocks(monkeypatch):
    """Arrange mocked database connection and session dependency."""

    conn = MagicMock(name="mock_db_connection")

    def execute_side_effect(sql, params=()):
        normalized_sql = " ".join(sql.split()).lower()

        if "where email=? and role=?" in normalized_sql:
            found = params == (EMAIL, "rider")
            return cursor_with([RIDER_ROW] if found else [])

        if "where public_rider_id=? and role='rider'" in normalized_sql:
            found = params == (RIDER_ID,)
            return cursor_with([RIDER_ROW] if found else [])

        if "where phone_normalized=? and role=?" in normalized_sql:
            found = params == (app.normalize_phone(PHONE), "rider")
            return cursor_with([RIDER_ROW] if found else [])

        return cursor_with()

    conn.execute.side_effect = execute_side_effect

    connection_context = MagicMock(name="mock_connection_context")
    connection_context.__enter__.return_value = conn
    connection_context.__exit__.return_value = False

    monkeypatch.setattr(
        app.db, "connection", lambda: connection_context
    )

    # Session creation is outside the login decision logic.
    session_mock = MagicMock(name="mock_session")
    monkeypatch.setattr(app, "session", session_mock)

    return conn, session_mock


def make_login(identifier, password=PASSWORD):
    return Login(
        identifier=identifier,
        password=password,
        role="rider"
    )


# TC1: Valid login using email
def test_tc1_login_with_email(monkeypatch):
    conn, session_mock = arrange_login_mocks(monkeypatch)

    result = app.login(make_login(EMAIL))

    session_mock.assert_called_once_with(conn, RIDER_ROW)
    assert result is session_mock.return_value


# TC2: Valid login using phone number
def test_tc2_login_with_phone(monkeypatch):
    conn, session_mock = arrange_login_mocks(monkeypatch)

    result = app.login(make_login(PHONE))

    session_mock.assert_called_once_with(conn, RIDER_ROW)
    assert result is session_mock.return_value


# TC3: Valid login using public rider ID
def test_tc3_login_with_rider_id(monkeypatch):
    conn, session_mock = arrange_login_mocks(monkeypatch)

    result = app.login(make_login(RIDER_ID))

    session_mock.assert_called_once_with(conn, RIDER_ROW)
    assert result is session_mock.return_value


# TC4: Unknown account
def test_tc4_unknown_account(monkeypatch):
    conn, session_mock = arrange_login_mocks(monkeypatch)

    with pytest.raises(HTTPException) as error:
        app.login(make_login("unknown@mersad.test"))

    assert error.value.status_code == 401
    assert error.value.detail == "Email or password is incorrect"
    session_mock.assert_not_called()


# TC5: Incorrect password
def test_tc5_wrong_password(monkeypatch):
    conn, session_mock = arrange_login_mocks(monkeypatch)

    with pytest.raises(HTTPException) as error:
        app.login(make_login(EMAIL, "WrongPassword123"))

    assert error.value.status_code == 401
    assert error.value.detail == "Email or password is incorrect"
    session_mock.assert_not_called()

