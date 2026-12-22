import os,sys,subprocess,threading,signal,time,json
from pathlib import Path
url,fmt=sys.argv[1:]
root=Path.cwd().resolve()
cache=Path.home()/'Library/Caches/local.tianxing.spotdlmac'
def record(link):
    return cache/(link.split('?')[0].split('/')[-1]+'.'+fmt+'.json')
def fingerprint(path):
    st=path.stat()
    return [str(path.relative_to(root)),st.st_size,st.st_mtime_ns]
if '/track/' in url:
    try:
        info=json.loads(record(url).read_text())
        path=(root/info[0]).resolve()
        if path.parent.parent==root and path.is_file() and info==fingerprint(path):
            print("@local "+str(path.relative_to(root)),flush=True)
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
            print("@local "+str(path.relative_to(root)),flush=True)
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
