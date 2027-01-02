import sys,os,subprocess,threading,signal,time,json,re
from pathlib import Path
home=Path.home()/'Turnaround Library'
if not home.is_dir() and (Path.home()/'Spotider').is_dir():home=Path.home()/'Spotider'
home=home.resolve()
def named(path):
    """A song in the standard folder by its place there, one in another folder by its whole path."""
    return str(path.relative_to(home)) if path.is_relative_to(home) else str(path)
# one video:   youtube.py <link> <kind>
# many videos: youtube.py --all <kind> <greatest height, 0 for any> <id> <id> …
# get ready:   youtube.py <link> -     and wait: a line of JSON with the kind and the folder starts the download, the end of the input ends it all
# kind: video, audio (the sound as YouTube has it) or audio.mp3, audio.flac … (turned into that)
many=sys.argv[1]=='--all'
if many:
    mode,cap,ids=sys.argv[2],int(sys.argv[3]),sys.argv[4:]
    if not ids or not all(re.fullmatch(r'[A-Za-z0-9_-]{11}',i) for i in ids):sys.exit(1)
    links=['https://www.youtube.com/watch?v='+i for i in ids]
else:
    (link,mode),cap,ids=sys.argv[1:],0,[]
    links=[link]
start='import sys;sys.dont_write_bytecode=True;sys.path.insert(0,sys.argv.pop(1));import fresh,quick;sys.path.pop(0);fresh.use();sys.dont_write_bytecode=False;quick.player();import yt_dlp;'
def run(what,args,stdin):
    return subprocess.Popen([sys.executable,'-I','-u','-c',start+what,str(Path(__file__).resolve().parent)]+args,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,stdin=stdin,text=True,errors='replace',start_new_session=True)
ahead=None
def leave(code):
    if ahead:
        try:os.killpg(ahead.pid,signal.SIGKILL)
        except ProcessLookupError:pass
        ahead.wait()
    sys.exit(code)
if mode=='-':
    ahead=run('yt_dlp.main(quick.video(sys.argv[1]))',[link],subprocess.PIPE)
    line=sys.stdin.readline()
    if not line:leave(0) # nobody wants it
    try:
        go=json.loads(line);mode=go['format'];os.chdir(go['folder'])
    except (ValueError,KeyError,TypeError,OSError):leave(1)
mode,_,want=mode.partition('.')
audio=mode=='audio'
turned={'mp3':['mp3','--audio-quality','0'],'flac':['flac','--postprocessor-args','ExtractAudio:-sample_fmt s16'],'m4a':['m4a','--audio-quality','192K'],
        'opus':['opus','--audio-quality','192K'],'ogg':['vorbis','--audio-quality','192K'],'wav':['wav']}
if mode not in ('video','audio') or want and (not audio or want not in turned):leave(1)
if want and not many: # that very file may be here
    i=re.search(r'(?:v=|youtu\.be/|shorts/|live/|embed/)([A-Za-z0-9_-]{11})(?![A-Za-z0-9_-])',link)
    for path in Path.cwd().glob('*/*.'+want) if i else ():
        if path.name.endswith('['+i[1]+'] - audio.'+want) and not path.name.startswith('.') and path.stat().st_size:
            print('@local '+named(path.resolve()),flush=True)
            leave(3)
cmd=['--ignore-config','--no-playlist','--no-overwrites','--no-simulate','--newline','--no-colors','--concurrent-fragments','4','--progress','--progress-delta','0.5','--print','after_move:@saved %(filepath)j','--output','%(album,title).115B + %(album_artist,artist,channel,uploader|YouTube).100B/'+('.' if want else '')+'%(title).145B [%(id)s] - '+mode+'.%(ext)s','-S',('res:%d'%cap if cap else 'res')+',fps,hdr,vbr,channels,abr,asr','-f',{'m4a':'ba[ext=m4a]/','opus':'ba[acodec=opus]/'}.get(want,'')+'ba/b' if audio else 'bv+ba/b','--embed-metadata']
if audio:
    cmd+=['-x','--audio-format']+(turned[want] if want else ['best'])
    if want!='wav':cmd+=['--embed-thumbnail'] # a WAV file has no place for a picture
else:
    cmd+=['--merge-output-format','mkv']
cmd+=['--print','before_dl:@parts %(requested_formats.:.format_id)j']
if many:
    cmd+=['--ignore-errors','--print','pre_process:@item %(id)s']
    if len(ids)>25:cmd+=['--sleep-interval','3','--max-sleep-interval','7'] # YouTube turns away who asks for hundreds at once
cmd+=['--']+links
if ahead and ahead.poll() is None:
    p=ahead
    try:p.stdin.write(json.dumps(dict(folder=os.getcwd(),args=cmd))+'\n');p.stdin.close()
    except OSError:pass # it has ended; its exit code tells
else:p=run('yt_dlp.main()',cmd,subprocess.DEVNULL)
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
    if want and path.name.startswith('.') and path.suffix=='.'+want and path.is_file() and path.stat().st_size:
        # worked on under a hidden name, so that an earlier download of the same video is neither used up nor replaced
        final=path.with_name(path.name[1:])
        if final.exists():path.unlink()
        else:path.rename(final)
        path=final
    if path.parent.parent==Path.cwd() and path.is_file() and path.stat().st_size:
        return '@local '+named(path)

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
            part,last=0,0.0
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
