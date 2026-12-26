import sys,os,subprocess,threading,signal,time,json,re
from pathlib import Path
# one video:   youtube.py <link> video|audio
# many videos: youtube.py --all video|audio <greatest height, 0 for any> <id> <id> …
many=sys.argv[1]=='--all'
if many:
    mode,cap,ids=sys.argv[2],int(sys.argv[3]),sys.argv[4:]
    if not ids or not all(re.fullmatch(r'[A-Za-z0-9_-]{11}',i) for i in ids):sys.exit(1)
    links=['https://www.youtube.com/watch?v='+i for i in ids]
else:
    (link,mode),cap,ids=sys.argv[1:],0,[]
    links=[link]
audio=mode=='audio'
start='import sys;sys.dont_write_bytecode=True;sys.path.insert(0,sys.argv.pop(1));import fresh;sys.path.pop(0);fresh.use();sys.dont_write_bytecode=False;import yt_dlp;yt_dlp.main()'
cmd=[sys.executable,'-I','-u','-c',start,str(Path(__file__).resolve().parent),'--ignore-config','--no-playlist','--no-overwrites','--no-simulate','--newline','--no-colors','--concurrent-fragments','4','--progress','--progress-delta','0.5','--print','after_move:@saved %(filepath)j','--output','%(album,title).115B + %(album_artist,artist,channel,uploader|YouTube).100B/%(title).145B [%(id)s] - '+mode+'.%(ext)s','-S',('res:%d'%cap if cap else 'res')+',fps,hdr,vbr,channels,abr,asr','-f','ba/b' if audio else 'bv+ba/b','--embed-metadata']
if audio:
    cmd+=['-x','--audio-format','best','--embed-thumbnail']
else:
    cmd+=['--merge-output-format','mkv']
cmd+=['--print','before_dl:@parts %(requested_formats.:.format_id)j']
if many:
    cmd+=['--ignore-errors','--print','pre_process:@item %(id)s']
    if len(ids)>25:cmd+=['--sleep-interval','3','--max-sleep-interval','7'] # YouTube turns away who asks for hundreds at once
cmd+=['--']+links
p=subprocess.Popen(cmd,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,stdin=subprocess.DEVNULL,text=True,errors='replace',start_new_session=True)
def end():
    if p.poll() is None:
        try:
            os.killpg(p.pid,signal.SIGTERM)
            time.sleep(2)
            os.killpg(p.pid,signal.SIGKILL)
        except ProcessLookupError:pass
def cancel():
    sys.stdin.read()
    end()
threading.Thread(target=cancel,daemon=True).start()
def local(line):
    path=Path(json.loads(line[7:])).resolve()
    if path.parent.parent==Path.cwd() and path.is_file() and path.stat().st_size:
        return '@local '+str(path.relative_to(Path.cwd()))

def share(done,part,parts):
    return done if parts<2 else done*0.9 if part==0 else 0.9+done*0.1
def one():
    print('@stage Reading YouTube video info…',flush=True)
    saved=False;parts=1;part=0;last=far=0.0
    for raw in p.stdout:
        line=raw.strip()
        if line.startswith('@saved '):
            found=local(line)
            if found:
                print(found,flush=True)
                saved=True
            continue
        if line.startswith('@parts '):
            try:parts=max(1,len(json.loads(line[7:]) or []))
            except (ValueError,TypeError):parts=1
            continue
        print(line,flush=True)
        pct=re.search(r'\[download\]\s+([0-9.]+)%',line)
        wait=re.search(r'Sleeping ([0-9.]+) seconds',line)
        if wait:print('@stage WAIT '+str(time.time()+float(wait[1])),flush=True)
        elif pct: # picture and sound come one after the other, and the bar fills only once
            done=min(1,float(pct[1])/100)
            if done<last-0.5:part+=1
            last=done
            far=max(far,share(done,part,parts))
            print('@stage Downloading %.1f%%'%(100*far),flush=True)
        elif line.startswith('[Merger]'):print('@stage Merging video and audio…',flush=True)
        elif line.startswith(('[ExtractAudio]','[Metadata]','[EmbedThumbnail]')):print('@stage Finishing up…',flush=True)
    return 0 if p.wait()==0 and saved else 1

def all_of_them():
    """Says which video is on, how far it is, and what became of each."""
    over,saved=set(),0          # done with, one way or the other
    now=ids[0]
    parts,part,last=1,0,0.0     # the picture comes first and is by far the larger file, then the sound
    def item(i):
        nonlocal now,parts,part,last
        now,parts,part,last=i,1,0,0.0
        print('@item '+i,flush=True)
    def finish(i):
        over.add(i)
        rest=[x for x in ids if x not in over]
        if rest:item(rest[0])
    item(now)
    for raw in p.stdout:
        line=raw.strip()
        if line.startswith('@item '):
            if line[6:] in ids and line[6:]!=now:item(line[6:])
        elif line.startswith('@parts '):
            try:parts=max(1,len(json.loads(line[7:]) or []))
            except (ValueError,TypeError):parts=1
        elif line.startswith('@saved '):
            found=local(line)
            if found and now not in over:
                saved+=1
                print(found,flush=True)
                finish(now)
        elif line.startswith('ERROR: '):
            named=re.match(r'ERROR: \[[^\]]+\] ([A-Za-z0-9_-]{11}): (.*)',line)
            i=named[1] if named and named[1] in ids else now
            why=named[2] if named else line[7:]
            if i not in over:
                print('@failed '+i+' '+why,flush=True)
                finish(i)
            stop='full' if 'No space left' in why else 'busy' if re.search(r'not a bot|HTTP Error 429|rate-limited',why) else ''
            if stop:
                print('@stop '+stop,flush=True)
                end()
                break
        else:
            pct=re.search(r'\[download\]\s+([0-9.]+)%',line)
            if pct:
                done=min(1,float(pct[1])/100)
                if done<last-0.5:part+=1
                last=done
                print('@part %.3f'%share(done,part,parts),flush=True)
    p.wait()
    return 0 if saved==len(ids) else 2 if saved else 1
sys.exit(all_of_them() if many else one())
