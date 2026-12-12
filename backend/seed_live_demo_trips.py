#!/usr/bin/env python3
"""Add PLANNED trips for a LIVE demo (rider presses Start/End in the app).

These are NOT dataset-simulated: the app sends the phone's real position; the server asks OSRM
(needs internet) for the route from the phone location to the destination created here.
Destinations are placed ~1.2 km (north) and ~2.0 km (east) from the coordinates you give.
Idempotent (fixed ids per rider+rounded coordinates). Existing records are not touched.

Usage:  python seed_live_demo_trips.py --lat 21.5433 --lon 39.1728 [--email demo.rider1@mersad.local] [--database PATH]
"""
import os,sys,argparse,uuid,math
os.environ.setdefault('MERSAD_SERIAL_DISABLED','1')
from pathlib import Path
sys.path.insert(0,str(Path(__file__).parent))
ap=argparse.ArgumentParser();ap.add_argument('--lat',type=float,required=True);ap.add_argument('--lon',type=float,required=True)
ap.add_argument('--email',default='demo.rider1@mersad.local');ap.add_argument('--database')
a=ap.parse_args()
if not(-90<=a.lat<=90 and -180<=a.lon<=180):sys.exit('Invalid coordinates')
if a.database:os.environ['MERSAD_DATABASE']=a.database
import db
NS=uuid.UUID('6d657273-6164-4465-6d6f-000000000002')
db.initialize()
with db.connection() as c:
    c.execute('BEGIN IMMEDIATE')
    u=c.execute("SELECT id FROM users WHERE email=? AND role='rider'",(a.email,)).fetchone()
    if not u:sys.exit('Rider not found: '+a.email+' (run seed_demo_data.py first)')
    co=c.execute('SELECT company_id FROM memberships WHERE rider_id=?',(u['id'],)).fetchone()
    if not co:sys.exit('Rider has no company membership')
    for name,north,east in [('Live Demo A (~1.2 km north)',1200,0),('Live Demo B (~2 km east)',0,2000)]:
        lat=a.lat+north/111320;lon=a.lon+east/(111320*math.cos(math.radians(a.lat)))
        tid=uuid.uuid5(NS,f'{a.email}:{name}:{round(a.lat,4)}:{round(a.lon,4)}').hex
        if c.execute('SELECT 1 FROM trips WHERE id=?',(tid,)).fetchone():print('exists  ',name);continue
        c.execute('INSERT INTO trips(id,rider_id,company_id,pickup,destination,state,planned_route,speed_limit_kph,capture_transport,destination_latitude,destination_longitude) VALUES(?,?,?,?,?,?,?,?,?,?,?)',
            (tid,u['id'],co['company_id'],'[LIVE DEMO] Current location',name,'planned','[]',60,'phone',round(lat,6),round(lon,6)))
        print('created ',name,round(lat,5),round(lon,5))
