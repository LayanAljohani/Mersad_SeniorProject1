from datetime import datetime
from typing import Literal
from pydantic import BaseModel, Field, ConfigDict, field_validator, model_validator
import math
import re
from phones import normalize_phone

class Input(BaseModel):
    model_config=ConfigDict(extra='forbid')

class IdentityMetadata(Input):
    national_id:str|None=Field(default=None,max_length=10)
    driving_license:str|None=Field(default=None,max_length=30)
    commercial_registration:str|None=Field(default=None,max_length=10)
    @field_validator('national_id','driving_license','commercial_registration')
    @classmethod
    def identity_valid(cls,v,info):
        if v is None or not v.strip():return None
        v=v.strip()
        if info.field_name=='national_id' and not re.fullmatch(r'[12][0-9]{9}',v):raise ValueError('National ID or Iqama must contain ten digits beginning with 1 or 2')
        if info.field_name=='commercial_registration' and not re.fullmatch(r'[0-9]{10}',v):raise ValueError('Commercial registration must contain ten digits')
        if any(ord(c)<32 for c in v):raise ValueError('Invalid identity details')
        return v

class Register(IdentityMetadata):
    name:str=Field(min_length=2,max_length=100)
    email:str=Field(min_length=5,max_length=254)
    phone:str=Field(default='',max_length=40)
    password:str=Field(min_length=8,max_length=128)
    role:Literal['manager','rider']
    company_name:str|None=Field(default=None,min_length=2,max_length=100)
    company_code:str|None=Field(default=None,min_length=2,max_length=40)
    @field_validator('phone')
    @classmethod
    def valid_phone(cls,v):return normalize_phone(v,strict=True)
    @model_validator(mode='after')
    def role_metadata(self):
        if self.role!='rider' and (self.national_id or self.driving_license):raise ValueError('Rider identity fields require a rider account')
        if self.role!='manager' and (self.commercial_registration or self.company_name):raise ValueError('Company registration fields require a manager account')
        return self
    @field_validator('email')
    @classmethod
    def valid_email(cls,v):
        if '@' not in v or '.' not in v.rsplit('@',1)[-1]:raise ValueError('Enter a valid email')
        return v.strip().lower()

class Login(Input):
    email:str|None=Field(default=None,min_length=1,max_length=254)
    identifier:str|None=Field(default=None,min_length=1,max_length=254)
    password:str=Field(min_length=1,max_length=128)
    role:Literal['manager','rider']

class Profile(IdentityMetadata):
    avatar_base64:str|None=Field(default=None,max_length=273068)
    @field_validator('avatar_base64')
    @classmethod
    def valid_avatar(cls,v):
        from avatars import normalize_avatar
        return normalize_avatar(v)

    email:str|None=Field(default=None,min_length=5,max_length=254)
    @field_validator('email')
    @classmethod
    def valid_profile_email(cls,v):
        if v is None:raise ValueError('Email is required')
        return Register.valid_email(v)
    name:str=Field(min_length=2,max_length=100)
    phone:str=Field(default='',max_length=40)

    @field_validator('phone')
    @classmethod
    def valid_phone(cls,v):return normalize_phone(v,strict=True)

class CompanyCode(Input):
    code:str=Field(min_length=2,max_length=40)

class TripCreate(Input):
    pickup:str=Field(min_length=1,max_length=200)
    destination:str=Field(min_length=1,max_length=200)
    company_id:str|None=None
    destination_latitude:float|None=Field(default=None,ge=-90,le=90,allow_inf_nan=False)
    destination_longitude:float|None=Field(default=None,ge=-180,le=180,allow_inf_nan=False)
    planned_route:list[tuple[float,float]]=Field(default_factory=list,max_length=2000)
    speed_limit_kph:float|None=Field(default=None,ge=1,le=200,allow_inf_nan=False)
    capture_transport:Literal['usb','ble','phone']='ble'
    @field_validator('planned_route')
    @classmethod
    def route_valid(cls,v):
        if any(not math.isfinite(lat) or not math.isfinite(lon) or not -90<=lat<=90 or not -180<=lon<=180 for lat,lon in v):raise ValueError('Invalid route coordinates')
        return v

    @model_validator(mode='after')
    def validate_destination(self):
        if (self.destination_latitude is None) != (self.destination_longitude is None):
            raise ValueError('Both destination coordinates are required')
        return self

class RouteRequest(Input):
    start_latitude:float=Field(ge=-90,le=90,allow_inf_nan=False)
    start_longitude:float=Field(ge=-180,le=180,allow_inf_nan=False)

class CaptureTransport(Input):
    capture_transport:Literal['usb','ble','phone']

class TripStart(Input):
    started_at:datetime|None=None

class TripFinish(Input):
    completed_at:datetime|None=None

class GPSReading(Input):
    captured_at:datetime
    time_accuracy_ms:float|None=Field(default=None,ge=0,allow_inf_nan=False)
    time_source:Literal['gps_utc','receipt_age','phone']|None=None
    fix_ok:bool=False
    latitude:float|None=Field(default=None,ge=-90,le=90,allow_inf_nan=False)
    longitude:float|None=Field(default=None,ge=-180,le=180,allow_inf_nan=False)
    horizontal_accuracy_m:float|None=Field(default=None,ge=0,allow_inf_nan=False)
    speed_mps:float|None=Field(default=None,ge=0,le=150,allow_inf_nan=False)
    speed_accuracy_mps:float|None=Field(default=None,ge=0,allow_inf_nan=False)
    @model_validator(mode='after')
    def validate_reading(self):
        if self.captured_at.tzinfo is None:raise ValueError('GPS timestamp must include timezone')
        if self.fix_ok and (self.latitude is None or self.longitude is None):raise ValueError('Valid GPS fix needs both coordinates')
        return self

class MotionWindow(Input):
    start_ms:int=Field(ge=0,le=4294967295)
    end_ms:int=Field(ge=0,le=4294967295)
    sample_count:int=Field(ge=0,le=2000)
    peak_mps2:float=Field(ge=0,le=10000,allow_inf_nan=False)
    gyro_peak_radps:float=Field(ge=0,le=10000,allow_inf_nan=False)
    over_threshold_ms:int=Field(ge=0,le=2000)
    rms_mps2:float=Field(ge=0,le=10000,allow_inf_nan=False)
    # Optional fields from directional experimental firmware; old clients are valid.
    forward_peak_mps2:float|None=Field(default=None,ge=0,le=10000,allow_inf_nan=False)
    braking_peak_mps2:float|None=Field(default=None,ge=0,le=10000,allow_inf_nan=False)
    forward_duration_ms:int|None=Field(default=None,ge=0,le=2000)
    braking_duration_ms:int|None=Field(default=None,ge=0,le=2000)
    forward_axis_verified:bool=False
    @model_validator(mode='after')
    def consistent_window(self):
        duration=(self.end_ms-self.start_ms)&0xffffffff
        if not 1<=duration<=2000:raise ValueError('Motion window duration must be 1–2000 milliseconds, including clock wrap')
        if self.over_threshold_ms>duration:raise ValueError('Threshold duration exceeds motion window')
        if self.forward_duration_ms is not None and self.forward_duration_ms>duration:raise ValueError('Forward duration exceeds motion window')
        if self.braking_duration_ms is not None and self.braking_duration_ms>duration:raise ValueError('Braking duration exceeds motion window')
        if self.rms_mps2>self.peak_mps2+0.001:raise ValueError('RMS cannot exceed peak acceleration')
        return self

class Sample(Input):
    captured_at:datetime
    device_ms:int=Field(ge=0)
    source:Literal['usb','ble','phone']='usb'
    boot_id:str=Field(default='legacy',min_length=1,max_length=80)
    external_gps:GPSReading|None=None
    phone_gps:GPSReading|None=None
    fix_ok:bool=False
    latitude:float|None=Field(default=None,ge=-90,le=90,allow_inf_nan=False)
    longitude:float|None=Field(default=None,ge=-180,le=180,allow_inf_nan=False)
    speed_mps:float|None=Field(default=None,ge=0,le=150,allow_inf_nan=False)
    horizontal_accuracy_m:float|None=Field(default=None,ge=0,allow_inf_nan=False)
    accel:tuple[float,float,float]|None=None
    gyro:tuple[float,float,float]|None=None
    linear_accel:tuple[float,float,float]|None=None
    position_source:Literal['external_gps','phone_gps']|None=None
    position_captured_at:datetime|None=None
    speed_accuracy_mps:float|None=Field(default=None,ge=0,allow_inf_nan=False)
    sensor_age_ms:int|None=Field(default=None,ge=0,le=60000)
    clock_uncertainty_ms:float|None=Field(default=None,ge=0,le=120000,allow_inf_nan=False)
    motion_window:MotionWindow|None=None
    @field_validator('accel','gyro','linear_accel')
    @classmethod
    def finite_vector(cls,v):
        if v is not None and any(not math.isfinite(n) or abs(n)>10000 for n in v):raise ValueError('Invalid sensor vector')
        return v
    @model_validator(mode='after')
    def valid_fix(self):
        if self.captured_at.tzinfo is None:raise ValueError('Timestamp must include timezone')
        if self.fix_ok and (self.latitude is None or self.longitude is None):raise ValueError('Valid fix needs both coordinates')
        if self.position_captured_at is not None and self.position_captured_at.tzinfo is None:raise ValueError('Position timestamp must include timezone')
        if not self.fix_ok:self.latitude=self.longitude=self.speed_mps=None
        return self

class Preferences(Input):
    high_risk_alerts:bool|None=None
    daily_summary_email:bool|None=None
    language:Literal['English','العربية']|None=None

class PasswordChange(Input):
    current_password:str=Field(min_length=1,max_length=128)
    new_password:str=Field(min_length=8,max_length=128)

class CompanyProfile(Input):
    name:str=Field(min_length=2,max_length=100)

class BiometricEnroll(Input):
    current_password:str=Field(min_length=1,max_length=128)
    device_id:str=Field(min_length=8,max_length=128,pattern=r'^[A-Za-z0-9._-]+$')

class BiometricLogin(Input):
    identifier:str|None=Field(default=None,max_length=254)
    credential:str=Field(min_length=32,max_length=256)
    role:Literal['rider']='rider'

class BiometricRevoke(Input):
    credential_id:str|None=Field(default=None,min_length=32,max_length=32,pattern=r'^[0-9a-f]+$')
