"""Normalize accepted login phone formats without guessing ambiguous subscribers."""
import re,unicodedata

def normalize_phone(value,strict=False):
    value=(value or '').strip()
    if not value:return ''
    digits=''.join(str(unicodedata.decimal(c)) if c.isdecimal() else c for c in value)
    number=re.sub(r'[\s()\-]','',digits)
    if number.startswith('00966'):number='+'+number[2:]
    elif re.fullmatch(r'05[0-9]{8}',number):number='+966'+number[1:]
    elif re.fullmatch(r'966[0-9]{9}',number):number='+'+number
    valid=bool(re.fullmatch(r'\+[1-9][0-9]{7,14}',number))
    if number.startswith('+966'):valid=valid and bool(re.fullmatch(r'\+966[0-9]{9}',number))
    if not valid:
        if strict:raise ValueError('Enter a valid international phone number or Saudi mobile number')
        return ''
    return number
