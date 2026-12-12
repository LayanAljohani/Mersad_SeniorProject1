"""Tenant-scoped exports of recorded facts; no invented verification or road compliance."""
import csv,io,json,math,re,threading
from collections import Counter,defaultdict
from datetime import datetime,timedelta,timezone
from pathlib import Path
from zoneinfo import ZoneInfo
from fastapi import HTTPException
import db

TYPES={'trips':'Trips','riders':'Riders','events':'Risky events','route_compliance':'Route compliance','patterns':'Rider patterns','hotspots':'Risk hotspots'}

def date(value):
    if not value:return None
    try:result=datetime.fromisoformat(value.replace('Z','+00:00'))
    except (ValueError,AttributeError):return None
    return result.astimezone(timezone.utc) if result.tzinfo else None

def collect(user,kind,period,rider_id=None,event_type=None,company_id=None):
    end=datetime.now(timezone.utc)
    if period=='this_month':
        local=end.astimezone(ZoneInfo('Asia/Riyadh'));start=local.replace(day=1,hour=0,minute=0,second=0,microsecond=0).astimezone(timezone.utc)
    else:start=end-timedelta(days=7 if period=='last7' else 30)
    if user['role']=='rider' and rider_id not in [None,'',user['id']]:raise HTTPException(403,'Report is outside your account')
    with db.connection() as conn:
        if user['role']=='manager':
            people=[dict(r) for r in conn.execute("SELECT DISTINCT u.id,u.name,u.email,u.phone,u.public_rider_id FROM users u JOIN memberships m ON m.rider_id=u.id JOIN companies c ON c.id=m.company_id WHERE c.manager_id=?",(user['id'],))]
            trips=[dict(r) for r in conn.execute('SELECT t.*,u.name rider,c.name company FROM trips t JOIN users u ON u.id=t.rider_id JOIN companies c ON c.id=t.company_id WHERE c.manager_id=?',(user['id'],))]
        else:
            people=[{k:user.get(k) for k in ['id','name','email','phone','public_rider_id']}]
            trips=[dict(r) for r in conn.execute('SELECT t.*,u.name rider,c.name company FROM trips t JOIN users u ON u.id=t.rider_id LEFT JOIN companies c ON c.id=t.company_id WHERE t.rider_id=?',(user['id'],))]
        if company_id:
            if user['role']=='manager':allowed=conn.execute('SELECT id FROM companies WHERE id=? AND manager_id=?',(company_id,user['id'])).fetchone()
            else:allowed=conn.execute('SELECT company_id FROM memberships WHERE company_id=? AND rider_id=?',(company_id,user['id'])).fetchone()
            if not allowed:raise HTTPException(404,'Company not found')
            member_ids={r[0] for r in conn.execute('SELECT rider_id FROM memberships WHERE company_id=?',(company_id,))}
            people=[p for p in people if p['id'] in member_ids];trips=[t for t in trips if t['company_id']==company_id]
        if rider_id and not any(r['id']==rider_id for r in people):raise HTTPException(404,'Rider not found')
        if rider_id:people=[r for r in people if r['id']==rider_id];trips=[r for r in trips if r['rider_id']==rider_id]
        all_scope={r['id']:r for r in trips}
        scoped=[]
        for trip in trips:
            captured=date(trip['started_at'])
            if captured is not None and start<=captured<=end:scoped.append(trip)
        ids={r['id'] for r in scoped};names={r['id']:r['name'] for r in people}
        # SQL enforces the same tenant boundary before any report filtering.
        if user['role']=='manager':raw=conn.execute('SELECT e.* FROM events e JOIN trips t ON t.id=e.trip_id JOIN companies c ON c.id=t.company_id WHERE c.manager_id=?',(user['id'],))
        else:raw=conn.execute('SELECT * FROM events WHERE rider_id=?',(user['id'],))
        events=[dict(r) for r in raw if r['trip_id'] in all_scope and (t:=date(r['captured_at'])) is not None and start<=t<=end]
        all_events=events[:]
        if event_type:
            events=[r for r in events if r['kind'].casefold()==event_type.casefold()]
            matched={r['trip_id'] for r in events};scoped=[t for t in scoped if t['id'] in matched]
            people=[p for p in people if any(e['rider_id']==p['id'] for e in events)]
        count=Counter(r['rider_id'] for r in events)
        if kind=='trips':
            columns=['Trip ID','Rider','Company','Pickup','Destination','State','Started UTC','Completed UTC','Distance km']
            rows=[[r['id'],r['rider'],r['company'] or '',r['pickup'],r['destination'],r['state'],r['started_at'] or '',r['completed_at'] or '',round(r['distance_m']/1000,3)] for r in scoped]
        elif kind=='riders':
            columns=['Rider ID','Name','Email','Phone','Recorded trips','Recorded events','Distance km']
            rows=[[p['public_rider_id'] or p['id'],p['name'],p['email'],p['phone'],sum(t['rider_id']==p['id'] for t in scoped),count[p['id']],round(sum(t['distance_m'] for t in scoped if t['rider_id']==p['id'])/1000,3)] for p in people]
        elif kind=='events':
            columns=['Event ID','Trip ID','Rider','Event','Captured UTC','Latitude','Longitude','Evidence']
            rows=[[r['id'],r['trip_id'],names.get(r['rider_id'],''),r['kind'],r['captured_at'],r['latitude'],r['longitude'],r['evidence']] for r in events]
        elif kind=='route_compliance':
            columns=['Trip ID','Rider','Planned route points','Valid location samples','Recorded deviations','Observation']
            rows=[]
            for t in scoped:
                route=json.loads(t['planned_route']);samples=conn.execute('SELECT COUNT(*) FROM samples WHERE trip_id=? AND fix_ok=1 AND horizontal_accuracy_m<=25',(t['id'],)).fetchone()[0]
                deviations=sum(r['trip_id']==t['id'] and r['kind']=='Route Deviation' for r in all_events)
                observation='Unknown: no planned route' if len(route)<2 else 'Unknown: no valid location evidence' if not samples else 'Potential deviation recorded' if deviations else 'No deviation recorded; full-route compliance not established'
                rows.append([t['id'],t['rider'],len(route),samples,deviations,observation])
        elif kind=='patterns':
            columns=['Rider','Event type','Event count','Distinct trips','Assessment'];groups=defaultdict(list)
            for e in events:groups[e['rider_id'],e['kind']].append(e)
            rows=[[names.get(rider,''),event,len(items),len({e['trip_id'] for e in items}),'Potential pattern; review required'] for (rider,event),items in groups.items() if len(items)>=3 and len({e['trip_id'] for e in items})>=2]
        else:
            columns=['Cell latitude','Cell longitude','Recorded events','Distinct riders','Assessment'];groups=defaultdict(list)
            for e in events:
                if e['latitude'] is not None and e['longitude'] is not None:groups[round(e['latitude'],3),round(e['longitude'],3)].append(e)
            rows=[[lat,lon,len(items),len({e['rider_id'] for e in items}),'Potential hotspot; review required'] for (lat,lon),items in groups.items() if len(items)>=3 and len({e['rider_id'] for e in items})>=2]
    return {'title':TYPES[kind],'columns':columns,'rows':rows,'event_counts':dict(Counter(e['kind'] for e in events)),'start':start.isoformat(),'end':end.isoformat(),'note':'Recorded evidence only. Planned trips without a start time have no period attribution. No recorded event does not establish safe driving or full-route compliance.'}

def csv_bytes(report):
    stream=io.StringIO();writer=csv.writer(stream);writer.writerow(report['columns'])
    for row in report['rows']:
        writer.writerow(["'"+v if isinstance(v,str) and v.lstrip().startswith(('=','+','-','@')) else '' if v is None else v for v in row])
    return ('\ufeff'+stream.getvalue()).encode('utf-8')

def xlsx_bytes(report):
    from openpyxl import Workbook
    from openpyxl.styles import Font,PatternFill,Alignment
    from openpyxl.utils import get_column_letter
    book=Workbook();sheet=book.active;sheet.title=report['title'][:31]
    for row in [report['columns'],*report['rows']]:
        sheet.append(row)
        for cell,value in zip(sheet[sheet.max_row],row):
            if isinstance(value,str):cell.data_type='s'
            cell.alignment=Alignment(vertical='top',wrap_text=True)
    for cell in sheet[1]:cell.font=Font(bold=True,color='FFFFFF');cell.fill=PatternFill('solid',fgColor='6D2BD9')
    sheet.freeze_panes='A2';sheet.auto_filter.ref=sheet.dimensions
    for i,label in enumerate(report['columns'],1):sheet.column_dimensions[get_column_letter(i)].width=min(64,max(18,len(label)+4))
    notes=book.create_sheet('Report scope');notes.append(['Generated UTC',report['end']]);notes.append(['Period start UTC',report['start']]);notes.append(['Scope',report['note']]);notes.column_dimensions['A'].width=24;notes.column_dimensions['B'].width=100
    for row in notes:
        for cell in row:cell.alignment=Alignment(wrap_text=True,vertical='top')
    output=io.BytesIO();book.save(output);return output.getvalue()

_pdf_lock=threading.RLock()

def pdf_bytes(report):
    with _pdf_lock:return _pdf_bytes(report)

def _pdf_bytes(report):
    from reportlab.lib import colors
    from reportlab.lib.pagesizes import A4,landscape
    from reportlab.lib.styles import ParagraphStyle
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfbase.ttfonts import TTFont
    from reportlab.platypus import SimpleDocTemplate,Paragraph,Spacer,LongTable,TableStyle
    from xml.sax.saxutils import escape
    import arabic_reshaper
    from bidi.algorithm import get_display
    font='MersadReport'
    if font not in pdfmetrics.getRegisteredFontNames():pdfmetrics.registerFont(TTFont(font,str(Path(__file__).parent/'fonts/NotoSansArabic.ttf')))
    def text(value):
        s='' if value is None else str(value)
        if re.search(r'[\u0600-\u06ff]',s):s=get_display(arabic_reshaper.reshape(s))
        return escape(s)
    body=ParagraphStyle('body',fontName=font,fontSize=8.5,leading=12,textColor=colors.HexColor('#1B1236'),wordWrap='CJK')
    head=ParagraphStyle('head',parent=body,textColor=colors.white)
    title=ParagraphStyle('title',parent=body,fontSize=18,leading=25,textColor=colors.HexColor('#6D2BD9'))
    output=io.BytesIO();document=SimpleDocTemplate(output,pagesize=landscape(A4),leftMargin=28,rightMargin=28,topMargin=25,bottomMargin=30,title='MERSAD - '+report['title'],author='MERSAD')
    content=[Paragraph(text('MERSAD - '+report['title']),title),Paragraph(text('Generated '+report['end']+' | '+str(len(report['rows']))+' records'),body),Paragraph(text('Period start '+report['start']),body),Spacer(1,12)]
    data=[[Paragraph(text(c),head) for c in report['columns']]]+[[Paragraph(text(c),body) for c in row] for row in report['rows']]
    if not report['rows']:content.append(Paragraph('No recorded data matches these filters.',body));content.append(Spacer(1,12))
    else:
        table=LongTable(data,colWidths=[document.width/len(report['columns'])]*len(report['columns']),repeatRows=1,hAlign='LEFT')
        table.setStyle(TableStyle([('BACKGROUND',(0,0),(-1,0),colors.HexColor('#6D2BD9')),('ROWBACKGROUNDS',(0,1),(-1,-1),[colors.white,colors.HexColor('#F7F4FD')]),('GRID',(0,0),(-1,-1),.4,colors.HexColor('#E7E1F5')),('VALIGN',(0,0),(-1,-1),'TOP'),('LEFTPADDING',(0,0),(-1,-1),7),('RIGHTPADDING',(0,0),(-1,-1),7),('TOPPADDING',(0,0),(-1,-1),6),('BOTTOMPADDING',(0,0),(-1,-1),6)]));content.extend([table,Spacer(1,12)])
    content.append(Paragraph(text(report['note']),body))
    def footer(canvas,doc):canvas.setFont(font,8);canvas.setFillColor(colors.HexColor('#6B6485'));canvas.drawRightString(doc.pagesize[0]-28,16,'MERSAD | '+str(doc.page))
    document.build(content,onFirstPage=footer,onLaterPages=footer);return output.getvalue()
