"""Takes the waiting out of spotDL and yt-dlp: nothing is loaded, asked for or worked out twice.
lean()    before spotdl is imported: leaves out its web server and the databases, which are never used here
spotify() one connection to Spotify for everything, and its long list of query codes kept from one time to the next
player()  what was worked out about YouTube's player is kept as well
match()   which of several equally good recordings to take: the one heard most, always the same one
Ready     looks a song up, and opens it, before anybody asked for the download
video()   the same for a link to YouTube"""
import sys,os,re,json,time,threading,types
from pathlib import Path
cache=Path.home()/'Library/Caches/local.tianxing.spotdlmac'
def tidy(files,keep):
    """Only the newest stay."""
    try:
        for old in sorted(files,key=lambda f:f.stat().st_mtime,reverse=True)[keep:]:old.unlink()
    except OSError:pass

def lean():
    class Nothing(types.ModuleType):
        def __getattr__(self,name):
            if name.startswith('__'):raise AttributeError(name)
            return type(name,(Exception,),{})
    for name in ('pymongo','redis'):sys.modules.setdefault(name,Nothing(name))
    web=types.ModuleType('spotdl.console.web');web.web=None
    sys.modules.setdefault('spotdl.console.web',web)

def spotify():
    import spotapi.song,spotapi.album,spotapi.artist,spotapi.playlist,SpotipyFree
    from spotapi import client
    from spotapi.http.request import TLSClient
    lock=threading.RLock()
    class Once(client.BaseClient):
        def _auth_rule(self,kwargs):
            with lock:return super()._auth_rule(kwargs)
        def part_hash(self,name):
            """The codes stand in some hundred scripts of Spotify's site. The name of the first one changes with any of them."""
            with lock:
                if self.js_pack is client._Undefined:self.get_session()
                script=re.sub(r'[^A-Za-z0-9.-]','',str(self.js_pack).rsplit('/',1)[-1])
                if not script:return super().part_hash(name)
                note=cache/('spotify-'+script+'.json')
                try:codes=dict(json.loads(note.read_text()))
                except (OSError,ValueError,TypeError):codes={}
                if not codes.get(name):
                    codes[name]=super().part_hash(name)
                    try:
                        cache.mkdir(exist_ok=True,parents=True)
                        new=note.with_name(note.name+'.'+str(os.getpid()));new.write_text(json.dumps(codes));new.replace(note)
                        tidy(cache.glob('spotify-*.json'),3)
                    except OSError:pass
                return codes[name]
    one=None
    def shared(client=None,language='en'):
        nonlocal one
        with lock:
            if one is None:one=Once(client=TLSClient('chrome120','',auto_retries=3))
            return one
    for part in (spotapi.song,spotapi.album,spotapi.artist,spotapi.playlist):part.BaseClient=shared
    # all that is wanted of the artist is the genre, and this way of asking never has one
    SpotipyFree.Spotify.artist=lambda self,*args,**kwargs:{'genres':['']}
    albums,ask={},SpotipyFree.Spotify.album
    def album(self,which,*args,**kwargs):
        if which not in albums:albums[which]=ask(self,which,*args,**kwargs)
        return albums[which]
    SpotipyFree.Spotify.album=album

def player():
    """yt-dlp can keep the prepared player but leaves that off, as nothing ever clears the old ones away. Here that is done."""
    try:
        from yt_dlp.extractor.youtube.jsc._builtin.ejs import EJSBaseJCP as Solver
        solve,part=Solver._real_bulk_solve,Solver._CACHE_SECTION
        Solver._ENABLE_PREPROCESSED_PLAYER_CACHE
    except (ImportError,AttributeError):return # another version: then without
    lock=threading.Lock()
    def key(request):return 'player:'+request.input.player_url
    def kept(self,requests):
        self._ENABLE_PREPROCESSED_PLAYER_CACHE=True
        found=list(solve(self,requests))
        if len(found)<len(requests) or any(r.error for r in found):raise ValueError('not solved')
        return found
    def quick(self,requests):
        requests=list(requests)
        try:
            with lock: # of several songs at once the first does the work
                known=all(self.ie.cache.load(part,key(r)) for r in requests)
                if not known:
                    found=kept(self,requests)
                    tidy((Path(self.ie.cache._get_root_dir())/part).glob('player*'),2)
            if known:found=kept(self,requests)
        except Exception: # the way it always was
            self._ENABLE_PREPROCESSED_PLAYER_CACHE=False
            try:
                for r in requests:self.ie.cache.store(part,key(r),None)
            except Exception:pass
            found=solve(self,requests)
        yield from found
    Solver._real_bulk_solve=quick

def match():
    from concurrent.futures import ThreadPoolExecutor
    from yt_dlp import YoutubeDL
    from spotdl.providers.audio.base import AudioProvider,get_best_matches
    heard={}
    def views(provider,url):
        if url not in heard:
            try: # this way in needs no solving. It is good for reading about a video, not for downloading it
                if 'youtube.com/' not in url:raise ValueError
                with YoutubeDL(dict(quiet=True,no_warnings=True,ignoreconfig=True,socket_timeout=8,extractor_args={'youtube':{'player_client':['visionos']}})) as y:
                    heard[url]=y.extract_info(url,download=False,process=False)['view_count'] or 0
            except Exception:
                try:heard[url]=provider.get_views(url) or 0
                except Exception:heard[url]=0 # cannot be opened, so it is the last to take
        return heard[url]
    def best(self,results):
        good={}
        for result,score in get_best_matches(results,8):good.setdefault(result.url,(result,score)) # one video can be found twice
        good=list(good.values())
        if len(good)==1 or good[0][1]>80 and good[0][0].isrc_search:return good[0]
        with ThreadPoolExecutor(6) as pool:count=list(pool.map(lambda g:g[0].views or views(self,g[0].url),good))
        low,high=min(count),max(count)
        def worth(i):
            score=good[i][1]
            return min(score+((count[i]-low)/(high-low)*15 if high>low else 0),100),score,count[i],good[i][0].url
        i=max(range(len(good)),key=worth)
        return good[i][0],worth(i)[0]
    AudioProvider.get_best_result=best

class Ready:
    """A song looked up ahead of time. What did not work out is simply done again when it is needed."""
    def __init__(self,url,settings):
        from spotdl.types.song import Song
        from spotdl.download.downloader import Downloader
        from spotdl.providers.audio.base import AudioProvider
        from spotdl.utils.spotify import SpotifyClient
        from concurrent.futures import Future
        names=('client','song','match','open');self.step=step={n:Future() for n in names}
        first,look,search,fetch=SpotifyClient.init,Song.from_url,Downloader.search,AudioProvider.get_download_metadata
        def work():
            try:
                spotify_settings,downloader_settings=settings()
                step['client'].set_result(first(**spotify_settings))
                song=look(url);step['song'].set_result(song)
                finder=Downloader(downloader_settings)
                link=search(finder,song);step['match'].set_result((song.url,link))
                info=finder.audio_providers[0].audio_handler.extract_info(link,download=False,process=False)
                step['open'].set_result((link,info,time.time()))
            except BaseException as x:
                for f in step.values():
                    if not f.done():f.set_exception(x if isinstance(x,Exception) else RuntimeError(repr(x)))
        def done(name):
            try:return step[name].result()
            except Exception:return None
        def init(**kwargs):return done('client') or first(**kwargs)
        def from_url(url):
            song=done('song')
            return song if song and song.url.split('?')[0]==url.split('?')[0] else look(url)
        def find(self,song):
            found=done('match')
            return found[1] if found and found[0]==song.url else search(self,song)
        def get(self,url,download=False):
            found=done('open') if download else None
            if found and found[0]==url and time.time()-found[2]<3000: # its addresses hold for some hours
                try:
                    data=self.audio_handler.process_ie_result(found[1],download=True)
                    if data:return data
                except Exception:pass
            return fetch(self,url,download)
        SpotifyClient.init=staticmethod(init);Song.from_url=staticmethod(from_url)
        Downloader.search=find;AudioProvider.get_download_metadata=get
        threading.Thread(target=work,daemon=True).start()

def video(link):
    """Reads about the video, then waits for a line of JSON with the folder and all that yt-dlp is to be told."""
    from concurrent.futures import Future
    from yt_dlp import YoutubeDL
    from yt_dlp.utils import DownloadError
    class Quiet:
        def debug(self,text):pass
        info=warning=error=debug
    ready,look=Future(),YoutubeDL.extract_info
    def work():
        try:
            with YoutubeDL(dict(logger=Quiet(),ignoreconfig=True,noplaylist=True)) as y:info=look(y,link,download=False,process=False)
            # what is on the air changes all the time
            good=info and info.get('_type','video')=='video' and info.get('live_status') in (None,'not_live','was_live')
            ready.set_result((info,time.time()) if good else None)
        except BaseException:ready.set_result(None)
    threading.Thread(target=work,daemon=True).start()
    line=sys.stdin.readline()
    if not line:os._exit(0)
    go=json.loads(line);os.chdir(go['folder'])
    nothing=os.open(os.devnull,os.O_RDONLY);os.dup2(nothing,0);os.close(nothing)
    def known(self,url,download=True,*args,**kwargs):
        found=ready.result() if url==link else None
        if found and time.time()-found[1]<3000: # its addresses hold for some hours
            try:
                data=self.process_ie_result(found[0],download)
                if not self._download_retcode:return data
            except DownloadError:pass
            self._download_retcode=0 # once more, from the start
        return look(self,url,download,*args,**kwargs)
    YoutubeDL.extract_info=known
    return go['args']
