"""What is behind a YouTube channel or a Spotify playlist: one line of JSON for each video or song, as soon as it is known.
Ends when its input is closed."""
import json,os,re,sys,threading
from pathlib import Path
sys.dont_write_bytecode=True # nothing may be written into the app
sys.path.insert(0,str(Path(__file__).resolve().parent));import fresh,quick;sys.path.pop(0);fresh.use();quick.lean()
sys.dont_write_bytecode=False
kind,url=sys.argv[1:]
def leave():
    sys.stdin.read()
    os._exit(0)
threading.Thread(target=leave,daemon=True).start()
voice=os.fdopen(os.dup(1),'w',encoding='utf-8')
os.dup2(2,1) # nothing but the rows goes to the app
lock=threading.Lock()
def say(**row):
    with lock:
        voice.write(json.dumps(row)+'\n');voice.flush()

def channel():
    import yt_dlp
    shut={'subscriber_only':'Members only','premium_only':'Members only','needs_auth':'Not available','private':'Private'}
    seen,troubles=set(),[]
    def entries(found):
        for e in found.get('entries') or []:
            if e and e.get('_type')=='playlist':yield from entries(e)
            elif e:yield e
    def read(address,group):
        try:
            with yt_dlp.YoutubeDL(dict(extract_flat='in_playlist',lazy_playlist=True,quiet=True,no_warnings=True,ignoreconfig=True,socket_timeout=15)) as y:
                found=y.extract_info(address,process=False)
                name=found.get('channel') or found.get('uploader') or re.sub(r' - (Videos|Shorts|Live)$','',found.get('title') or '')
                if name:say(name=name)
                for e in entries(found):
                    i=e.get('id') or ''
                    title=e.get('title') or ''
                    if not re.fullmatch(r'[A-Za-z0-9_-]{11}',i) or title in ('[Private video]','[Deleted video]'):continue
                    with lock:
                        if i in seen:continue
                        seen.add(i)
                    live=e.get('live_status')
                    say(id=i,title=title or i,seconds=e.get('duration'),group=group,
                        blocked='Not out yet' if live=='is_upcoming' else 'Live now' if live=='is_live' else shut.get(e.get('availability')))
        except Exception as x:
            if not re.search(r'does not have an? \w+ tab',str(x)):troubles.append(str(x))
    names=dict(videos='Videos',streams='Live',shorts='Shorts')
    tab=url.rsplit('/',1)[1]
    if tab in names:read(url,names[tab])
    else:
        work=[threading.Thread(target=read,args=(url+'/'+t,n)) for t,n in names.items()]
        for w in work:w.start()
        for w in work:w.join()
        if not seen:read(url,'Videos') # channels of a label or a "topic" have no such tabs
    if troubles and not seen:raise RuntimeError(troubles[0])

def playlist():
    quick.spotify()
    from spotdl.utils.config import get_config,SPOTIFY_OPTIONS
    from spotdl.utils.spotify import SpotifyClient
    from spotdl.types.playlist import Playlist
    known=dict(SPOTIFY_OPTIONS)
    try:known.update({k:v for k,v in get_config().items() if k in known})
    except Exception:pass # never set up: its own defaults do
    SpotifyClient.init(**known)
    about,songs=Playlist.get_metadata(url)
    say(name=about['name'],cover=about.get('cover_url') or None)
    for s in songs:
        song=dict(s.json,list_name=about['name'],list_url=url,list_length=len(songs))
        say(id=s.song_id,title=s.name,artist=', '.join(s.artists),seconds=s.duration,song=song)

try:
    playlist() if kind=='playlist' else channel()
    say(done=True)
except BaseException as x:
    print(repr(x),file=sys.stderr)
    text=str(x)
    if '404' in text or 'not accessible' in text or 'does not exist' in text or 'Invalid playlist' in text or 'Wrong playlist' in text:say(error='Nothing was found at this link. It may be private or gone.')
    else:say(error='Couldn’t read this link. Check your connection and try again.')
voice.flush()
os._exit(0)
