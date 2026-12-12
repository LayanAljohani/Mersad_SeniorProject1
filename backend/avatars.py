"""Bounded self-selected profile images; never exported in company/fleet data."""
import base64,binascii,io,warnings
from PIL import Image,ImageOps
MAX_BYTES=200*1024
MAX_BASE64=((MAX_BYTES+2)//3)*4

def normalize_avatar(value):
    if value is None or value=='':return None
    try:
        raw=base64.b64decode(value,validate=True)
        if len(raw)>MAX_BYTES:raise ValueError('Profile photo must be at most200KiB')
        if not (raw.startswith(b'\xff\xd8\xff') or raw.startswith(b'\x89PNG\r\n\x1a\n')):raise ValueError('Choose a JPEG or PNG profile photo')
        with warnings.catch_warnings():
            warnings.simplefilter('error',Image.DecompressionBombWarning)
            with Image.open(io.BytesIO(raw)) as probe:
                if probe.format not in {'JPEG','PNG'} or min(probe.size)<1 or max(probe.size)>4096 or probe.width*probe.height>4_194_304:raise ValueError('Profile photo dimensions are too large')
                probe.verify()
            with Image.open(io.BytesIO(raw)) as source:
                image=ImageOps.exif_transpose(source)
                image.thumbnail((512,512),Image.Resampling.LANCZOS)
                rgba=image.convert('RGBA');clean=Image.new('RGB',rgba.size,'white');clean.paste(rgba,mask=rgba.getchannel('A'))
                output=io.BytesIO();clean.save(output,format='JPEG',quality=85,optimize=True)
                result=output.getvalue()
                if len(result)>MAX_BYTES:raise ValueError('Profile photo cannot be reduced below200KiB')
                return base64.b64encode(result).decode('ascii')
    except (ValueError,binascii.Error,UnicodeEncodeError,Image.DecompressionBombError,Image.DecompressionBombWarning,OSError,SyntaxError) as error:
        raise ValueError('Choose a valid JPEG/PNG photo up to200KiB and4096px per edge') from error
