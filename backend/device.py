"""USB adapter. Sensor ownership and persistence live in the application service."""
import copy,json,os,threading,time
from datetime import datetime,timezone
import serial

class DeviceBridge:
    def __init__(self,on_status):
        self.on_status=on_status;self.stop=threading.Event();self.lock=threading.Lock()
        self.latest={'status':None,'reception':None,'rf':None,'settings':{},'module':[]}
        self.last_status=0;self.message='Waiting for ESP32 USB device';self.worker=None
    def start(self):
        self.stop.clear()
        if os.environ.get('MERSAD_SERIAL_DISABLED')!='1':
            self.worker=threading.Thread(target=self.consume,daemon=True);self.worker.start()
    def close(self):
        self.stop.set()
        if self.worker:self.worker.join(timeout=3)
    def snapshot(self):
        with self.lock:
            age=round((time.monotonic()-self.last_status)*1000) if self.last_status else None
            return {**copy.deepcopy(self.latest),'fresh':age is not None and age<=3500,'age_ms':age,'message':self.message,'source':'usb'}
    def consume(self):
        while not self.stop.is_set():
            try:
                port=serial.Serial(port=None,baudrate=115200,timeout=.5)
                port.dtr=False;port.rts=False
                port.port=os.environ.get('MERSAD_SERIAL_PORT','/dev/cu.usbserial-0001');port.open()
                with port:
                    with self.lock:self.message='USB open; waiting for ESP32 telemetry'
                    while not self.stop.is_set():
                        raw=port.readline(16384)
                        if not raw:continue
                        try:r=json.loads(raw.decode('utf-8'))
                        except (ValueError,UnicodeDecodeError):continue
                        if not isinstance(r,dict):continue
                        event=r.get('event');now=datetime.now(timezone.utc)
                        with self.lock:
                            if event=='boot':
                                self.latest.update(status=None,reception=None,rf=None,settings={},module=[]);self.last_status=0
                            elif event=='status':
                                self.latest['status']=r;self.latest['received_at']=now.isoformat();self.last_status=time.monotonic();self.message='Receiving ESP32 telemetry'
                            elif event=='gps_reception':self.latest['reception']=r
                            elif event=='gps_rf':self.latest['rf']=r
                            elif event=='gps_config':self.latest['settings'][r.get('name','unknown')]=r.get('value')
                            elif event=='gps_module_info' and 'text' in r:self.latest['module']=list(dict.fromkeys([*self.latest['module'],r['text']]))[-20:]
                        if event=='status':
                            try:self.on_status(r,now)
                            except Exception:
                                import logging
                                logging.exception('Could not persist device sample')
            except (serial.SerialException,OSError):
                with self.lock:self.message='ESP32 USB disconnected or busy'
                self.stop.wait(2)
