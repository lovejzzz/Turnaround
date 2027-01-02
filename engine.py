"""SpotDL 4.6 CLI with native progress and file events.
engine.py <link or list> <format>
engine.py <link of a song> -     looks the song up and waits: a line of JSON with the format and the folder starts the download"""
import json,os,sys
from pathlib import Path
sys.dont_write_bytecode=True # nothing may be written into the app
sys.path.insert(0,str(Path(__file__).resolve().parent));import fresh,quick;sys.path.pop(0);fresh.use();quick.lean()
sys.dont_write_bytecode=False
from spotdl.download.progress_handler import SongTracker
from spotdl.console import console_entry_point,entry_point as console
from spotdl.download.downloader import Downloader
update=SongTracker.update
hook=SongTracker.yt_dlp_progress_hook
download=Downloader.async_search_and_download
def report(msg):
    print('@stage '+msg,flush=True)
def stage(self,message=''):
    label={'Searching for song':'Finding a match…','Getting audio meta':'Connecting to the source…','Converting':'Converting…','Embedding metadata':'Adding cover and tags…'}.get(message)
    if label: report(label)
    return update(self,message)
def progress(self,data):
    size=data.get('total_bytes') or data.get('total_bytes_estimate')
    if data.get('status')=='downloading' and size:
        pct=min(100,int(100*(data.get('downloaded_bytes') or 0)/size))
        if pct!=getattr(self,'last_pct',None):
            self.last_pct=pct
            report('Downloading '+str(pct)+'%')
    return hook(self,data)
async def result(self,*args,**kwargs):
    song,path=await download(self,*args,**kwargs)
    if path: print('@file '+json.dumps([song.url,str(path)]),flush=True)
    else: print('@failed',flush=True)
    return song,path
SongTracker.update=stage
SongTracker.yt_dlp_progress_hook=progress
Downloader.async_search_and_download=result
# Show the wait reported by yt-dlp without changing its timing.
import re,time
from yt_dlp.downloader.common import FileDownloader
display=FileDownloader.to_screen
def show(self,msg,*args,**kwargs):
    match=re.search(r'Sleeping ([0-9.]+) seconds',str(msg))
    if match:report('WAIT '+str(time.time()+float(match[1])))
    return display(self,msg,*args,**kwargs)
FileDownloader.to_screen=show
link,fmt=sys.argv[1:]
def command(fmt):
    # MP3 as good as it gets and OGG like the ones from YouTube links; M4A and Opus are left just as they come, FLAC and WAV have no such thing
    rate={'mp3':'0','ogg':'192k'}.get(fmt,'disable')
    return ['spotdl','download',link,'--format',fmt,'--bitrate',rate,'--simple-tui','--print-errors','--threads','5','--lyrics','--yt-dlp-args=--concurrent-fragments 4 --socket-timeout 8','--output','{album} + {album-artist}/{artists} - {title}.{output-ext}']
quick.spotify();quick.player();quick.match()
console.check_ytmusic_connection=lambda:True # a search of its own, only to be able to warn
if fmt=='-':
    def settings():
        console.generate_initial_config()
        return console.create_settings(console.parse_arguments())[:2]
    sys.argv=command('mp3')
    quick.Ready(link,settings)
    line=sys.stdin.readline()
    if not line:os._exit(0)
    go=json.loads(line);fmt=go['format'];os.chdir(go['folder'])
sys.argv=command(fmt)
console_entry_point()
