import os,sys,subprocess,threading,signal,time,json
from pathlib import Path
url,fmt=sys.argv[1:]
root=Path.cwd().resolve()
home=Path.home()/'Turnaround Library'
if not home.is_dir() and (Path.home()/'Spotider').is_dir():home=Path.home()/'Spotider'
home=home.resolve()
def named(path):
    """A song in the standard folder by its place there, one in another folder by its whole path."""
    return str(path.relative_to(home)) if path.is_relative_to(home) else str(path)
cache=Path.home()/'Library/Caches/local.tianxing.spotdlmac'
def record(link):
    return cache/(link.split('?')[0].split('/')[-1]+'.'+fmt+'.json')
def fingerprint(path):
    st=path.stat()
    return [named(path),st.st_size,st.st_mtime_ns]
if '/track/' in url:
    try:
        info=json.loads(record(url).read_text())
        path=(home/info[0]).resolve()
        if path.is_file() and info==fingerprint(path):
            print("@local "+named(path),flush=True)
            sys.exit(3)
    except (OSError,ValueError,IndexError,TypeError):pass
args=[sys.executable,'-I','-u',str(Path(__file__).with_name('engine.py')),'download',url,'--format',fmt,'--simple-tui','--print-errors','--threads','5','--lyrics','--yt-dlp-args=--concurrent-fragments 4 --socket-timeout 8','--output','{album} + {album-artist}/{artists} - {title}.{output-ext}']
p=subprocess.Popen(args,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,stdin=subprocess.DEVNULL,text=True,errors='replace',start_new_session=True)
def stop():
    sys.stdin.read()
    if p.poll() is None:
        try:
            os.killpg(p.pid,signal.SIGTERM)
            time.sleep(2)
            os.killpg(p.pid,signal.SIGKILL)
        except ProcessLookupError: pass
threading.Thread(target=stop,daemon=True).start()
failed=skipped=any_download=False
count=0
for raw in p.stdout:
    line=raw.strip()
    if not line:continue
    if line.startswith('@file '):
        link,name=json.loads(line[6:])
        path=Path(name).resolve()
        if path.parent.parent==root and path.suffix.lower()=='.'+fmt and path.is_file() and path.stat().st_size:
            count+=1
            print("@song "+link.split('?')[0].split('/')[-1],flush=True)
            print("@local "+named(path),flush=True)
            try:
                cache.mkdir(exist_ok=True,parents=True)
                record(link).write_text(json.dumps(fingerprint(path)))
            except OSError:pass
        else:failed=True
        continue
    print(line,flush=True)
    if "Downloaded " in line: any_download=True
    if 'file already exists' in line: skipped=True
    if line=='@failed' or 'Traceback (most recent' in line:failed=True
code=p.wait()
if code or failed:sys.exit(2 if count else 1)
sys.exit(3 if skipped and not any_download else 0 if count else 1)
