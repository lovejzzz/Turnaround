"""Keeps yt-dlp new: YouTube changes often, and the copy that came with the app grows old.
use()  puts the newer of the two copies, the one that came along and the one fetched later, in front.
Run by itself it asks PyPI for a newer one and prints "updated <version>", "current <version>" or "failed"."""
import sys,re,json
from pathlib import Path
place=Path.home()/'Library/Application Support/Turnaround/packages'
def number(text):return tuple(int(n) for n in re.findall(r'\d+',text))
def fetched():
    """Finished copies, newest first. The folder gets its name only once it has passed its test."""
    try:return sorted((d for d in place.iterdir() if re.fullmatch(r'\d+(\.\d+)+',d.name)),key=lambda d:number(d.name),reverse=True)
    except OSError:return []
def came():
    from importlib.metadata import version
    try:return version('yt-dlp')
    except Exception:return '0'
def newest():
    for d in fetched()[:1]:
        if number(d.name)>number(came()):return d
def use():
    d=newest()
    if d:sys.path.insert(0,str(d))

def get(url,limit):
    from urllib.request import urlopen,Request
    import ssl,certifi
    with urlopen(Request(url,headers={'User-Agent':'Turnaround'}),timeout=20,context=ssl.create_default_context(cafile=certifi.where())) as r:
        data=r.read(limit+1)
    if len(data)>limit:raise ValueError('too large')
    return data
def wheel(name,version=''):
    """The version and the checked bytes of a package that is pure Python."""
    from hashlib import sha256
    about=json.loads(get('https://pypi.org/pypi/'+name+('/'+version if version else '')+'/json',20_000_000))
    file=next(f for f in about['urls'] if f['filename'].endswith('-none-any.whl') and not f.get('yanked'))
    if not file['url'].startswith('https://files.pythonhosted.org/'):raise ValueError('strange address')
    data=get(file['url'],30_000_000)
    if sha256(data).hexdigest()!=file['digests']['sha256']:raise ValueError('damaged')
    return about['info'],data
def refresh():
    import io,zipfile,tempfile,subprocess,shutil,compileall
    now=newest();now=now.name if now else came()
    latest=json.loads(get('https://pypi.org/pypi/yt-dlp/json',20_000_000))['info']['version']
    if number(latest)<=number(now):return 'current '+now
    info,data=wheel('yt-dlp',latest)
    parts=[data]
    for need in info.get('requires_dist') or []: # its helper for YouTube must be exactly the one it asks for
        pin=re.match(r'yt-dlp-ejs==([0-9.]+)',need)
        if pin:parts.append(wheel('yt-dlp-ejs',pin[1])[1]);break
    place.mkdir(parents=True,exist_ok=True)
    trial=Path(tempfile.mkdtemp(prefix='new-',dir=place))
    try:
        for part in parts:
            with zipfile.ZipFile(io.BytesIO(part)) as z:z.extractall(trial)
        compileall.compile_dir(str(trial),quiet=2)
        test='import sys;sys.path.insert(0,sys.argv[1]);import yt_dlp,yt_dlp.version,yt_dlp_ejs;yt_dlp.YoutubeDL(dict(quiet=True,ignoreconfig=True)).close();assert yt_dlp.__file__.startswith(sys.argv[1]);print(yt_dlp.version.__version__)'
        found=subprocess.run([sys.executable,'-I','-c',test,str(trial)],capture_output=True,text=True,timeout=60)
        if found.returncode or number(found.stdout)!=number(latest):raise ValueError(found.stderr[-300:])
        name='.'.join(map(str,number(latest)))
        if not (place/name).exists():trial.rename(place/name)
        for old in fetched()[2:]:shutil.rmtree(old,ignore_errors=True) # one older copy stays: a download may be using it
        return 'updated '+latest
    finally:shutil.rmtree(trial,ignore_errors=True)
if __name__=='__main__':
    try:print(refresh(),flush=True)
    except Exception as x:
        print(repr(x),file=sys.stderr);print('failed',flush=True)
