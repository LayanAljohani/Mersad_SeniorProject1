#!/usr/bin/env python3
"""Local operator company review, deliberately outside the product interface."""
import argparse,json,uuid
from datetime import datetime,timezone
import db

def approve_company(company_id,note):
    if not 10<=len(note.strip())<=1000:raise ValueError('Record a review note of10–1000 characters')
    with db.connection() as conn:
        conn.execute('BEGIN IMMEDIATE')
        row=conn.execute('SELECT id,name,status FROM companies WHERE id=?',(company_id,)).fetchone()
        if not row:raise ValueError('Company not found')
        if row['status']=='approved':return dict(row)
        at=datetime.now(timezone.utc).isoformat()
        conn.execute("UPDATE companies SET status='approved',approved_at=? WHERE id=?",(at,company_id))
        conn.execute('INSERT INTO company_reviews VALUES(?,?,?,?)',(uuid.uuid4().hex,company_id,at,note.strip()))
        return {'id':company_id,'name':row['name'],'status':'approved','approved_at':at}

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__);commands=p.add_subparsers(dest='action',required=True)
    commands.add_parser('list');approve=commands.add_parser('approve');approve.add_argument('company_id');approve.add_argument('--note',required=True)
    args=p.parse_args();db.initialize()
    if args.action=='approve':result=approve_company(args.company_id,args.note)
    else:
        with db.connection() as conn:result=[dict(r) for r in conn.execute('SELECT id,name,status,approved_at FROM companies ORDER BY rowid DESC')]
    print(json.dumps(result,ensure_ascii=False,indent=2))
